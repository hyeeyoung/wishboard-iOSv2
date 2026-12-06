//
//  MixpanelTracker.swift
//  ApplicationLibrary
//
//  믹스패널 적재 래퍼.
//
//  파이어베이스용 `AnalyticsManager` 와 따로 둡니다. 이름 규칙이 서로 다르기 때문입니다.
//  (믹스패널: 이벤트 `Pascal_Snake_Case`, 프로퍼티 `snake_case`)
//
//  토큰이 비어 있으면 초기화하지 않고, 이후 호출도 전부 무시합니다.
//

import Foundation
import Mixpanel

// MARK: - 토큰

public enum MixpanelToken {

    /// dev 와 prod 를 서로 다른 믹스패널 프로젝트로 적재합니다. 데이터가 섞이지 않게 하기 위함입니다.
    public static var current: String {
        #if DEBUG
        return dev
        #else
        return prod
        #endif
    }

    /// 지금 빌드가 어느 프로젝트로 보내는지. 로그에서 구분하려고 둡니다.
    public static var projectName: String {
        #if DEBUG
        return "Wishboard (Dev)"
        #else
        return "Wishboard (Prod)"
        #endif
    }

    /// Wishboard (Dev) 프로젝트 토큰
    private static let dev = "a129869f803cb658233275d03ad393c2"
    /// Wishboard (Prod) 프로젝트 토큰
    private static let prod = "81b82b139ac4885cda4bd93fff465971"
}

// MARK: - 이벤트

/// 링크 파싱이 채우지 못한 항목
public enum ItemParsingMissingField: String {
    case productName = "missing_product_name"
    case productImage = "missing_product_image"
    case productPrice = "missing_product_price"
}

public enum MixpanelEvent {

    /// 쇼핑몰 링크에서 상품 정보를 다 가져오지 못함.
    ///
    /// 상품명·이미지·가격 중 **하나라도** 비어 있으면 적재합니다. 셋 다 실패한 경우만이 아닙니다.
    case itemParsingFailed(missing: [ItemParsingMissingField], link: String)

    var name: String {
        switch self {
        case .itemParsingFailed: return "Item_Parsing_Failed"
        }
    }

    var properties: Properties? {
        switch self {
        case .itemParsingFailed(let missing, let link):
            return [
                "failure_reason": missing.map { $0.rawValue },
                "site_url": link,
                "site_domain": MixpanelEvent.host(of: link)
            ]
        }
    }

    /// 주소에서 호스트만 뽑습니다. (`https://s.zigzag.kr/abc` → `s.zigzag.kr`)
    ///
    /// 같은 믹스패널 프로젝트에 안드로이드와 함께 쌓이므로, 안드로이드가 보내는 형태에 맞춥니다.
    /// 모양이 다르면 도메인별 집계가 둘로 갈립니다.
    static func host(of link: String) -> String {
        URL(string: link)?.host ?? ""
    }
}

// MARK: - Tracker

public final class MixpanelTracker {

    public static let shared = MixpanelTracker()
    private init() {}

    /// 토큰이 있을 때만 켜집니다. 꺼져 있으면 이후 호출이 전부 무시됩니다.
    private var isEnabled = false

    /// 앱·익스텐션 시작 시 1회 호출합니다.
    ///
    /// 링크 공유 익스텐션은 앱과 다른 프로세스라, 거기서도 따로 불러야 합니다.
    public func initialize() {
        guard !isEnabled else { return }

        let token = MixpanelToken.current
        guard !token.isEmpty else {
            debugLog("토큰이 비어 있어 적재하지 않습니다.")
            return
        }

        Mixpanel.initialize(token: token, trackAutomaticEvents: true)
        isEnabled = true

        // SDK 자체의 상세 로그(큐 적재·전송·응답)가 필요하면 아래 줄의 주석을 푸세요. 꽤 시끄럽습니다.
        // Mixpanel.mainInstance().loggingEnabled = true

        debugLog("""
            초기화 완료
              프로젝트  : \(MixpanelToken.projectName)
              토큰     : \(MixpanelTracker.masked(token))
              distinctId: \(Mixpanel.mainInstance().distinctId)
            """)
    }

    /// 로그인·회원가입 성공 시. 서버 유저 ID 로 사용자를 식별합니다.
    ///
    /// 슈퍼 프로퍼티로도 심어 두면 이후 모든 이벤트에 `user_id` 가 자동으로 붙습니다.
    public func identify(userId: Int) {
        guard isEnabled else { return }

        let instance = Mixpanel.mainInstance()

        // 이 프로세스가 **다른 계정**으로 식별돼 있으면 먼저 비웁니다.
        //
        // 링크 공유 익스텐션은 앱과 다른 프로세스라 자체 저장소를 쓰고, 로그아웃 때의 reset 이 닿지 않습니다.
        // 그대로 두면 계정을 바꿔도 `registerSuperPropertiesOnce` 가 기존 값을 덮지 않아
        // 이전 사용자의 `user_id` 가 그대로 붙습니다.
        //
        // 숫자일 때만 봅니다. 한 번도 식별한 적 없으면 distinctId 가 UUID 라,
        // 여기서 reset 하면 로그인 전 이벤트와 로그인 후 사용자가 이어지지 않습니다.
        let newDistinctId = String(userId)
        let currentDistinctId = instance.distinctId
        let switchedAccount = currentDistinctId != newDistinctId && Int(currentDistinctId) != nil
        if switchedAccount {
            instance.reset()
        }

        instance.identify(distinctId: newDistinctId)
        instance.registerSuperPropertiesOnce(["user_id": userId])

        debugLog("""
            사용자 식별
              user_id   : \(userId)
              distinctId: \(currentDistinctId) → \(instance.distinctId)
              계정 전환  : \(switchedAccount ? "예 (이전 식별 정보를 비웠습니다)" : "아니오")
            """)
    }

    /// 로그아웃·탈퇴 시. 식별 정보와 슈퍼 프로퍼티를 비웁니다.
    public func reset() {
        guard isEnabled else { return }
        let before = Mixpanel.mainInstance().distinctId
        Mixpanel.mainInstance().reset()
        debugLog("식별 정보 초기화 (distinctId: \(before) → \(Mixpanel.mainInstance().distinctId))")
    }

    public func track(_ event: MixpanelEvent) {
        guard isEnabled else { return }

        Mixpanel.mainInstance().track(event: event.name, properties: event.properties)

        #if DEBUG
        logPayload(of: event)
        // 기본 전송 주기가 60초라 바로 대시보드에 안 뜹니다. 디버그에서는 바로 보내 확인을 쉽게 합니다.
        Mixpanel.mainInstance().flush()
        #endif
    }
}

// MARK: - 디버그 로그

extension MixpanelTracker {

    /// 디버그 빌드에서만 찍습니다. 릴리즈에서는 아무 일도 하지 않습니다.
    func debugLog(_ message: String) {
        #if DEBUG
        print("[Mixpanel] \(message)")
        #endif
    }

    /// 토큰은 앞뒤 네 자리만 남깁니다. 어느 프로젝트인지 구분하는 용도라 전체를 찍을 이유가 없습니다.
    static func masked(_ token: String) -> String {
        guard token.count > 8 else { return String(repeating: "*", count: token.count) }
        return "\(token.prefix(4))…\(token.suffix(4))"
    }

    #if DEBUG
    /// 실제로 서버에 나가는 모양 그대로 찍습니다.
    ///
    /// 슈퍼 프로퍼티(`user_id`)는 전송 시점에 SDK 가 합쳐 주므로, 로그에서도 합쳐야 실제와 같아집니다.
    /// 키를 정렬해 안드로이드가 공유한 예시와 같은 순서로 보이게 합니다.
    func logPayload(of event: MixpanelEvent) {
        var properties = Mixpanel.mainInstance().currentSuperProperties()
        for (key, value) in event.properties ?? [:] {
            properties[key] = value
        }
        let payload: [String: Any] = ["event": event.name, "properties": properties]

        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload,
                                                     options: [.prettyPrinted, .sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            // JSON 으로 못 만드는 값이 섞였을 때를 위한 대비책
            debugLog("이벤트 전송 \(payload)")
            return
        }
        debugLog("이벤트 전송\n\(json)")
    }
    #endif
}
