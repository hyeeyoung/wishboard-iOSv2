//
//  SubscriptionTestServer.swift
//  WishboardV2
//
//  마이페이지 디버그 '구독 결제 테스트' 화면 전용 호출.
//
//  실제 구매 흐름은 `VerifyMembershipUseCase` 로 옮겼습니다. 여기 남은 것은
//  테스트 화면이 상태 코드와 응답 본문을 날것 그대로 보여 주기 위한 것이라
//  일부러 URLSession 을 직접 씁니다. **운영 코드에서 쓰지 마세요.**
//  토큰 갱신과 공통 에러 처리를 타지 않습니다.
//

import Foundation
import Core

enum SubscriptionTestServer {

    // MARK: - 엔드포인트

    /// 구매 확인. 전체 경로는 /v2/user/membership/verify 이고 /v2 는 baseURL 에 들어 있습니다.
    static let verifyPath = "/user/membership/verify"

    /// 구독 상태는 별도 API 가 아니라 기존 유저 조회 응답의 membership 필드로 내려옵니다.
    static let statusPath = "/user"

    static var baseURL: String { NetworkMacro.BaseURL }

    // MARK: - 모델

    /// 서버가 돌려주는 구독 등급. 모르는 값이 오면 유료로 봅니다(스펙 지침).
    struct Membership {
        let plan: String
        let expiresAt: String?
        /// 무료 체험 상태. `NOT_USED` / `IN_PROGRESS` / `USED`.
        let freeTrialStatus: String?
        /// 결제 주기. `MONTHLY` / `YEARLY`. FREE 면 null 입니다.
        let period: String?
        /// "APPLE" / "GOOGLE". FREE 면 null 입니다.
        let store: String?
        /// 결제를 위시보드 계정에 묶는 값. 결제할 때 이걸 그대로 넘겨야 합니다.
        let appAccountToken: String?

        var isPaid: Bool { plan.uppercased() != "FREE" }

        var summary: String {
            let trial = "체험 " + (freeTrialStatus ?? "-")
            guard isPaid else { return "FREE · " + trial }

            var parts = [plan]
            if let period { parts.append(period) }
            parts.append("만료 " + (expiresAt ?? "-"))
            parts.append(trial)
            return parts.joined(separator: " · ")
        }
    }

    struct Response {
        let method: String
        let url: String
        let requestBody: String?
        let statusCode: Int
        let body: String
        /// 응답에서 찾아낸 구독 정보. verify 는 data, 유저 조회는 data.membership 에 있습니다.
        let membership: Membership?
        /// 서버가 내려준 message 필드.
        let serverMessage: String?

        var isSuccess: Bool { (200..<300).contains(statusCode) }

        var logText: String {
            var lines: [String] = []
            lines.append("\(method) \(url)")
            if let requestBody = requestBody {
                lines.append("[요청 바디]")
                lines.append(requestBody)
            }
            lines.append("[응답 \(statusCode)]")
            lines.append(body.isEmpty ? "(본문 없음)" : body)
            return lines.joined(separator: "\n")
        }

        /// 스펙에 적힌 실패 코드를 사람이 읽을 수 있게 풀어 줍니다.
        var failureHint: String? {
            guard !isSuccess else { return nil }
            switch statusCode {
            case 400:
                return "400 — 확인할 수 없는 구매이거나 값이 빠졌습니다. .storekit 로컬 결제로는 항상 400 이 납니다."
            case 401:
                return "401 — 로그인 토큰 문제입니다."
            case 409:
                return "409 — 이 구독이 다른 위시보드 계정에 연결돼 있습니다. (구독 1개 = 계정 1개)"
            case 503:
                return "503 — 서버가 스토어에 잠시 연결하지 못했습니다. 잠시 후 다시 보내면 됩니다."
            default:
                return nil
            }
        }
    }

    enum ServerError: LocalizedError {
        case invalidURL(String)
        case noAccessToken

        var errorDescription: String? {
            switch self {
            case .invalidURL(let url): return "URL 이 올바르지 않습니다: \(url)"
            case .noAccessToken: return "로그인 토큰이 없습니다. 로그인 후 다시 시도해 주세요."
            }
        }
    }

    // MARK: - 호출

    /// 구매 확인. iOS 는 store 와 transactionId 만 보냅니다. JWS·영수증은 보내지 않습니다.
    static func verify(transactionId: UInt64) async throws -> Response {
        let payload: [String: Any] = [
            "store": "APPLE",
            "transactionId": String(transactionId)
        ]
        return try await send(method: "POST", path: verifyPath, body: payload)
    }

    /// 유저 조회. 응답 data.membership 이 현재 구독 상태입니다.
    static func status() async throws -> Response {
        try await send(method: "GET", path: statusPath, body: nil)
    }

    static func send(method: String, path: String, body: [String: Any]?) async throws -> Response {
        let urlString = baseURL + normalizedPath(path)
        guard let url = URL(string: urlString) else {
            throw ServerError.invalidURL(urlString)
        }
        guard let accessToken = UserManager.accessToken, !accessToken.isEmpty else {
            throw ServerError.noAccessToken
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        // Device-Info 가 빠지면 서버가 400 을 돌려줍니다. 다른 API 와 같은 헤더를 씁니다.
        NetworkMacro.DeviceInfoHeader.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        var requestBodyText: String?
        if let body = body {
            let bodyData = try JSONSerialization.data(withJSONObject: body, options: [.prettyPrinted, .sortedKeys])
            request.httpBody = bodyData
            requestBodyText = prettyPrinted(bodyData)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        return Response(method: method,
                        url: urlString,
                        requestBody: requestBodyText,
                        statusCode: statusCode,
                        body: prettyPrinted(data),
                        membership: parseMembership(from: json),
                        serverMessage: json?["message"] as? String)
    }

    // MARK: - 응답 해석

    /// verify 는 data 에, 유저 조회는 data.membership 에 구독 정보가 들어 있습니다.
    static func parseMembership(from json: [String: Any]?) -> Membership? {
        guard let data = json?["data"] as? [String: Any] else { return nil }
        let source = (data["membership"] as? [String: Any]) ?? data
        guard let plan = source["plan"] as? String else { return nil }
        return Membership(plan: plan,
                          expiresAt: source["expiresAt"] as? String,
                          freeTrialStatus: source["freeTrialStatus"] as? String,
                          period: source["period"] as? String,
                          store: source["store"] as? String,
                          appAccountToken: source["appAccountToken"] as? String)
    }

    /// 경로 앞의 슬래시를 맞추고, 실수로 적은 /v2 · /v3 접두사를 걷어냅니다.
    ///
    /// baseURL 이 이미 .../v2 로 끝나기 때문에 그대로 두면 /v2/v2/... 가 됩니다.
    static func normalizedPath(_ path: String) -> String {
        var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.hasPrefix("/") { trimmed = "/" + trimmed }
        for prefix in ["/v2", "/v3"] where trimmed == prefix || trimmed.hasPrefix(prefix + "/") {
            trimmed = String(trimmed.dropFirst(prefix.count))
        }
        return trimmed.isEmpty ? "/" : trimmed
    }

    private static func prettyPrinted(_ data: Data) -> String {
        guard !data.isEmpty else { return "" }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: pretty, encoding: .utf8) else {
            return String(data: data, encoding: .utf8) ?? "(응답을 문자열로 바꾸지 못했습니다)"
        }
        return text
    }
}
