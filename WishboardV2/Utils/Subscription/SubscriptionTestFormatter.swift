//
//  SubscriptionTestFormatter.swift
//  WishboardV2
//
//  StoreKit 객체를 로그로 읽을 수 있는 문자열로 바꿉니다.
//

import Foundation
import StoreKit

enum SubscriptionTestFormatter {

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "ko_KR")
        return formatter
    }()

    static func string(_ date: Date?) -> String {
        guard let date = date else { return "-" }
        return dateFormatter.string(from: date)
    }

    // MARK: - Product

    static func describe(_ product: Product) -> String {
        var lines: [String] = []
        lines.append("id              : \(product.id)")
        lines.append("displayName     : \(product.displayName)")
        lines.append("description     : \(product.description)")
        lines.append("displayPrice    : \(product.displayPrice)")
        lines.append("price           : \(product.price)")
        lines.append("type            : \(product.type.rawValue)")

        if let subscription = product.subscription {
            lines.append("group           : \(subscription.subscriptionGroupID)")
            lines.append("period          : \(describe(subscription.subscriptionPeriod))")

            if let intro = subscription.introductoryOffer {
                lines.append("introOffer      : \(describe(intro))")
            } else {
                lines.append("introOffer      : 없음")
            }

            if subscription.promotionalOffers.isEmpty {
                lines.append("promoOffers     : 없음")
            } else {
                let ids = subscription.promotionalOffers.map { $0.id ?? "-" }.joined(separator: ", ")
                lines.append("promoOffers     : \(ids)")
            }
        } else {
            lines.append("subscription    : 구독 상품이 아님")
        }
        return lines.joined(separator: "\n")
    }

    static func describe(_ period: Product.SubscriptionPeriod) -> String {
        let unit: String
        switch period.unit {
        case .day: unit = "일"
        case .week: unit = "주"
        case .month: unit = "개월"
        case .year: unit = "년"
        @unknown default: unit = "?"
        }
        return "\(period.value)\(unit)"
    }

    static func describe(_ offer: Product.SubscriptionOffer) -> String {
        let type: String
        switch offer.paymentMode {
        case .freeTrial: type = "무료 체험"
        case .payAsYouGo: type = "기간별 할인"
        case .payUpFront: type = "선결제 할인"
        default: type = offer.paymentMode.rawValue
        }
        return "\(type) / \(offer.displayPrice) / \(describe(offer.period)) x \(offer.periodCount)"
    }

    /// VerificationResult 가 기기 검증을 통과했는지.
    static func isVerified<T>(_ result: VerificationResult<T>) -> Bool {
        if case .verified = result { return true }
        return false
    }

    // MARK: - Transaction

    static func describe(_ transaction: Transaction, isVerified: Bool? = nil) -> String {
        var lines: [String] = []
        if let isVerified = isVerified {
            lines.append("기기 검증        : \(isVerified ? "통과" : "실패(unverified)")")
        }
        lines.append("transactionId   : \(transaction.id)")
        lines.append("originalId      : \(transaction.originalID)")
        lines.append("productId       : \(transaction.productID)")
        lines.append("환경             : \(describe(transaction.environment))")
        lines.append("구매일           : \(string(transaction.purchaseDate))")
        lines.append("최초 구매일       : \(string(transaction.originalPurchaseDate))")
        lines.append("만료일           : \(string(transaction.expirationDate))")
        lines.append("취소/환불일       : \(string(transaction.revocationDate))")

        if let reason = transaction.revocationReason {
            lines.append("환불 사유         : \(reason == .developerIssue ? "개발자 이슈" : "기타")")
        }
        lines.append("소유 형태         : \(transaction.ownershipType == .purchased ? "본인 구매" : "가족 공유")")
        lines.append("appAccountToken : \(transaction.appAccountToken?.uuidString ?? "없음")")
        lines.append("webOrderLineItem: \(transaction.webOrderLineItemID ?? "-")")
        lines.append("subscriptionGroup: \(transaction.subscriptionGroupID ?? "-")")

        lines.append("거래 사유         : \(transaction.reason == .purchase ? "구매" : "자동 갱신")")
        if let currency = transaction.currency {
            lines.append("통화             : \(currency.identifier)")
        }
        if let price = transaction.price {
            lines.append("금액             : \(price)")
        }
        return lines.joined(separator: "\n")
    }

    static func describe(_ environment: AppStore.Environment) -> String {
        switch environment {
        case .production: return "Production (실결제)"
        case .sandbox: return "Sandbox (테스트)"
        case .xcode: return "Xcode (.storekit 로컬)"
        default: return environment.rawValue
        }
    }

    // MARK: - Subscription Status

    static func describe(_ status: Product.SubscriptionInfo.Status) -> String {
        var lines: [String] = []
        lines.append("상태             : \(describe(status.state))")

        // 검증 통과 여부와 상관없이 내용은 보여 줍니다. 테스트 화면이라 값 확인이 먼저입니다.
        let info = status.renewalInfo.unsafePayloadValue
        lines.append("자동 갱신 예정    : \(info.willAutoRenew ? "예" : "아니오 (해지됨)")")
        lines.append("갱신 예정 상품    : \(info.autoRenewPreference ?? "없음")")
        lines.append("현재 상품         : \(info.currentProductID)")
        lines.append("결제 재시도 중    : \(info.isInBillingRetry ? "예" : "아니오")")
        lines.append("유예 기간 만료    : \(string(info.gracePeriodExpirationDate))")
        lines.append("갱신 정보 서명일  : \(string(info.signedDate))")
        if let reason = info.expirationReason {
            lines.append("만료 사유         : \(describe(reason))")
        }
        lines.append("가격 인상 동의    : \(describe(info.priceIncreaseStatus))")

        lines.append("--- 최신 거래 ---")
        lines.append(describe(status.transaction.unsafePayloadValue,
                              isVerified: isVerified(status.transaction)))
        return lines.joined(separator: "\n")
    }

    static func describe(_ state: Product.SubscriptionInfo.RenewalState) -> String {
        switch state {
        case .subscribed: return "구독 중"
        case .expired: return "만료됨"
        case .inBillingRetryPeriod: return "결제 재시도 중"
        case .inGracePeriod: return "유예 기간(Billing Grace Period)"
        case .revoked: return "환불/취소됨"
        default: return "알 수 없음(\(state.rawValue))"
        }
    }

    static func describe(_ reason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason) -> String {
        switch reason {
        case .autoRenewDisabled: return "유저가 자동 갱신 해제"
        case .billingError: return "결제 실패"
        case .didNotConsentToPriceIncrease: return "가격 인상 미동의"
        case .productUnavailable: return "상품 판매 중단"
        default: return "기타(\(reason.rawValue))"
        }
    }

    static func describe(_ status: Product.SubscriptionInfo.RenewalInfo.PriceIncreaseStatus) -> String {
        switch status {
        case .pending: return "동의 대기"
        case .agreed: return "동의함"
        case .noIncreasePending: return "인상 예정 없음"
        default: return "기타"
        }
    }

    // MARK: - AppTransaction

    static func describe(_ appTransaction: AppTransaction) -> String {
        var lines: [String] = []
        lines.append("bundleId        : \(appTransaction.bundleID)")
        lines.append("앱 버전          : \(appTransaction.appVersion)")
        lines.append("최초 구매 버전    : \(appTransaction.originalAppVersion)")
        lines.append("최초 구매일       : \(string(appTransaction.originalPurchaseDate))")
        lines.append("환경             : \(describe(appTransaction.environment))")
        lines.append("서명일           : \(string(appTransaction.signedDate))")
        return lines.joined(separator: "\n")
    }

    // MARK: - JWS

    /// JWS 는 아주 길어서 로그에는 앞뒤만 보여 줍니다. 전체는 '복사' 버튼으로 가져갑니다.
    static func shorten(_ jws: String, head: Int = 40, tail: Int = 20) -> String {
        guard jws.count > head + tail + 10 else { return jws }
        let start = jws.prefix(head)
        let end = jws.suffix(tail)
        return "\(start)…(\(jws.count)자)…\(end)"
    }

    /// JWS 헤더/페이로드를 Base64URL 디코드해서 보여 줍니다. 서명 검증은 하지 않습니다.
    static func decodeJWSPayload(_ jws: String) -> String {
        let parts = jws.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return "JWS 형식이 아닙니다." }

        func decode(_ part: Substring) -> String {
            var base64 = part
                .replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            while base64.count % 4 != 0 { base64.append("=") }
            guard let data = Data(base64Encoded: base64) else { return "(디코드 실패)" }
            guard let object = try? JSONSerialization.jsonObject(with: data),
                  let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
                  let text = String(data: pretty, encoding: .utf8) else {
                return String(data: data, encoding: .utf8) ?? "(문자열 변환 실패)"
            }
            return text
        }

        return """
        [header]
        \(decode(parts[0]))

        [payload]
        \(decode(parts[1]))

        [signature]
        \(parts[2].prefix(30))… (\(parts[2].count)자)
        """
    }
}
