//
//  SubscriptionTestServer.swift
//  WishboardV2
//
//  구독 토큰을 서버로 보내고 상태를 조회하는 테스트용 클라이언트입니다.
//
//  서버 API 스펙이 확정되기 전이라 엔드포인트를 화면에서 직접 고칠 수 있게 해 두었습니다.
//  스펙이 정해지면 Moya 타겟 + UseCase 로 옮기고 이 파일은 지우면 됩니다.
//

import Foundation
import Core

enum SubscriptionTestServer {

    // MARK: - 설정값 (화면에서 수정 / 기기에 저장)

    private enum Key {
        static let verifyPath = "subscriptionTest.verifyPath"
        static let statusPath = "subscriptionTest.statusPath"
        static let apiVersion = "subscriptionTest.apiVersion"
    }

    /// 서버가 전달해 준 검증 엔드포인트.
    /// 전체 경로는 /v2/user/membership/verify 이고, /v2 는 baseURL 에 이미 들어 있습니다.
    static var verifyPath: String {
        get { UserDefaults.standard.string(forKey: Key.verifyPath) ?? "/user/membership/verify" }
        set { UserDefaults.standard.set(newValue, forKey: Key.verifyPath) }
    }

    /// 상태 조회 경로는 아직 못 받아서 같은 규칙으로 추측한 값입니다. 화면에서 고칠 수 있습니다.
    static var statusPath: String {
        get { UserDefaults.standard.string(forKey: Key.statusPath) ?? "/user/membership" }
        set { UserDefaults.standard.set(newValue, forKey: Key.statusPath) }
    }

    /// 2 또는 3. 서버가 어느 버전에 구독 API 를 열었는지에 맞춥니다.
    static var apiVersion: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: Key.apiVersion)
            return stored == 0 ? 2 : stored
        }
        set { UserDefaults.standard.set(newValue, forKey: Key.apiVersion) }
    }

    static var baseURL: String {
        apiVersion == 3 ? NetworkMacro.BaseURLV3 : NetworkMacro.BaseURL
    }

    // MARK: - 결과

    struct Response {
        let method: String
        let url: String
        let requestBody: String?
        let statusCode: Int
        let body: String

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

    /// 결제로 받은 JWS 를 서버에 넘겨 검증·저장을 요청합니다.
    static func verify(jws: String,
                       transactionId: UInt64,
                       originalTransactionId: UInt64,
                       productId: String,
                       environment: String) async throws -> Response {
        var payload: [String: Any] = [
            "signedTransactionInfo": jws,
            "transactionId": String(transactionId),
            "originalTransactionId": String(originalTransactionId),
            "productId": productId,
            "environment": environment,
            "platform": "iOS"
        ]
        if let token = SubscriptionTestStore.appAccountToken() {
            payload["appAccountToken"] = token.uuidString
        }
        if let userId = UserManager.userId {
            payload["userId"] = userId
        }
        return try await send(method: "POST", path: verifyPath, body: payload)
    }

    /// 서버가 보고 있는 내 구독 상태를 조회합니다.
    static func status() async throws -> Response {
        try await send(method: "GET", path: statusPath, body: nil)
    }

    /// 임의의 경로를 직접 때려 보고 싶을 때 씁니다.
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
        NetworkMacro.DefaultHeader.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        var requestBodyText: String?
        if let body = body {
            let data = try JSONSerialization.data(withJSONObject: body, options: [.prettyPrinted, .sortedKeys])
            request.httpBody = data
            // 로그에는 JWS 전문 대신 길이만 남겨 읽을 수 있게 합니다.
            requestBodyText = maskedBody(body)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1

        return Response(method: method,
                        url: urlString,
                        requestBody: requestBodyText,
                        statusCode: statusCode,
                        body: prettyPrinted(data))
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

    // MARK: - 로그 가공

    private static func maskedBody(_ body: [String: Any]) -> String {
        var masked = body
        if let jws = body["signedTransactionInfo"] as? String {
            masked["signedTransactionInfo"] = SubscriptionTestFormatter.shorten(jws)
        }
        guard let data = try? JSONSerialization.data(withJSONObject: masked, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "\(masked)"
        }
        return text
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
