//
//  PaymentFormat.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 결제 내역 한 건의 상태. 서버의 `status` 값입니다.
enum PaymentStatus: String {
    case paid = "PAID"
    case refunded = "REFUNDED"
    case trialInProgress = "TRIAL_IN_PROGRESS"
    case trialEnded = "TRIAL_ENDED"

    /// 목록 오른쪽에 붙는 글씨. **체험이 끝난 건은 아무것도 붙이지 않습니다.**
    var listLabel: String? {
        switch self {
        case .paid: return "결제 완료"
        case .refunded: return "환불 완료"
        case .trialInProgress: return "체험 중"
        case .trialEnded: return nil
        }
    }

    /// 상세 맨 위의 딱지 글씨.
    var badgeLabel: String {
        switch self {
        case .paid: return "결제 완료"
        case .refunded: return "환불 완료"
        case .trialInProgress: return "체험 중"
        case .trialEnded: return "체험 종료"
        }
    }

    /// 환불 건만 분홍이고 나머지는 회색입니다. (이슈 #228 에서 디자인이 바뀐 부분)
    var isRefunded: Bool { self == .refunded }

    /// 무료 체험으로 생긴 건인지. 금액이 0원입니다.
    var isTrial: Bool { self == .trialInProgress || self == .trialEnded }
}

/// 결제 내역 화면에서 쓰는 날짜·금액 형식.
///
/// 서버가 주는 시각은 `"2026-12-12 14:32:00"` 꼴이고 **한국 시간** 기준입니다.
/// ISO8601 이 아니라 형식을 직접 지정해야 합니다.
enum PaymentFormat {

    private static let seoul = TimeZone(identifier: "Asia/Seoul")

    private static func formatter(_ format: String, locale: String = "en_US_POSIX") -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: locale)
        f.timeZone = seoul
        f.dateFormat = format
        return f
    }

    static func parse(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        return formatter("yyyy-MM-dd HH:mm:ss").date(from: text)
    }

    /// 월 구분 머리글. `2026년 12월`
    static func monthTitle(_ date: Date) -> String {
        formatter("yyyy년 M월", locale: "ko_KR").string(from: date)
    }

    /// 같은 달 안에서 쓰는 짧은 날짜. `12.12`
    static func shortDate(_ date: Date) -> String {
        formatter("MM.dd").string(from: date)
    }

    /// `2026.12.12`
    static func date(_ date: Date) -> String {
        formatter("yyyy.MM.dd").string(from: date)
    }

    /// 문장 안에 넣는 날짜. `2026. 12. 30.`
    ///
    /// 표나 카드에 쓰는 `date(_:)` 와 모양이 다릅니다. 문장 속에서는 마침표 뒤를
    /// 띄워야 읽히기 때문입니다.
    static func sentenceDate(_ date: Date) -> String {
        formatter("yyyy. M. d.").string(from: date)
    }

    /// `2026.12.12 14:32`
    static func dateTime(_ date: Date) -> String {
        formatter("yyyy.MM.dd HH:mm").string(from: date)
    }

    /// 월 묶음을 가르는 열쇠. 연·월이 같으면 같은 묶음입니다.
    static func monthKey(_ date: Date) -> String {
        formatter("yyyy-MM").string(from: date)
    }

    /// 금액. 원화는 `1,900원`, 그 밖의 통화는 그 통화 형식으로 적습니다.
    ///
    /// 금액을 모르면(서버가 null) nil 입니다. 무료 체험은 0 이 내려와 `0원` 이 됩니다.
    ///
    /// **소수가 붙으면 올려서 적습니다.** 반올림하면 실제로 빠져나가는 돈보다 적은
    /// 금액이 보일 수 있습니다. 덜 적어 두고 더 받아 가면 속이는 것이 됩니다.
    static func price(_ amount: Decimal?, currency: String?) -> String? {
        guard let amount = amount else { return nil }
        let number = NSDecimalNumber(decimal: amount)
        let code = (currency ?? "KRW").uppercased()

        let f = NumberFormatter()
        f.locale = Locale(identifier: "ko_KR")

        // 원화는 `₩1,900` 이 아니라 `1,900원` 으로 적습니다. 목업이 그렇습니다.
        // 올림입니다. 반올림이 아닙니다. 위 설명 참고.
        f.roundingMode = .ceiling

        if code == "KRW" {
            f.numberStyle = .decimal
            f.maximumFractionDigits = 0
            guard let text = f.string(from: number) else { return nil }
            return text + "원"
        }

        f.numberStyle = .currency
        // 통화 코드를 먼저 바꾸면 locale 을 넣을 때 되돌아갑니다. 순서를 지켜야 합니다.
        f.currencyCode = code
        return f.string(from: number)
    }

    /// 금액. 서버가 **문자열**로 주는 값(폴더 총 가격 등)에 씁니다.
    ///
    /// 원화는 `"783000"`, 달러는 `"12.50"` 처럼 와서 소수점이 섞일 수 있습니다.
    /// 그래서 `Int` 가 아니라 `Decimal` 로 읽습니다. 숫자로 읽을 수 없으면 nil 입니다.
    static func price(amountText: String?, currency: String?) -> String? {
        guard let amountText, !amountText.isEmpty,
              // 서버가 주는 소수점은 늘 '.' 입니다. 기기 설정을 타지 않도록 로케일을 고정합니다.
              let amount = Decimal(string: amountText, locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        return price(amount, currency: currency)
    }

    /// 스토어 이름. 서버가 모르면 App Store 로 봅니다.
    static func storeName(_ store: String?) -> String {
        switch store?.uppercased() {
        case "GOOGLE": return "Google Play"
        default: return "App Store"
        }
    }

    /// 결제 주기. `월간` / `연간`. 서버가 모르는 상품이면 nil 입니다.
    static func periodName(_ period: String?) -> String? {
        switch period?.uppercased() {
        case "MONTHLY": return "월간"
        case "YEARLY": return "연간"
        default: return nil
        }
    }

    /// 목록 행의 제목. `Plus 월간 구독` / `Plus 월간 무료 체험`
    ///
    /// 주기를 모르면 주기를 빼고 적습니다.
    static func listTitle(period: String?, status: PaymentStatus?) -> String {
        let tail = (status?.isTrial ?? false) ? "무료 체험" : "구독"
        guard let periodName = periodName(period) else { return "Plus \(tail)" }
        return "Plus \(periodName) \(tail)"
    }

    /// 상세 화면의 상품 이름. 체험 건도 `구독` 으로 적습니다. (목업 기준)
    static func productTitle(period: String?) -> String {
        guard let periodName = periodName(period) else { return "Wish Board Plus 구독" }
        return "Wish Board Plus \(periodName) 구독"
    }
}
