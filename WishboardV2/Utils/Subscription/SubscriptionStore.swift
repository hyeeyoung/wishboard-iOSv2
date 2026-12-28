//
//  SubscriptionStore.swift
//  WishboardV2
//
//  Created by gomin on 12/24/26.
//

import Foundation
import StoreKit
import Combine
import WBNetwork
import UIKit
import Core

/// 구독 상품 ID. iOS · Android 가 같은 ID 를 씁니다.
///
/// App Store Connect 에 등록된 ID 와 한 글자라도 다르면 상품이 내려오지 않습니다.
enum SubscriptionProduct {
    /// 월간 1,900원
    static let monthly = "wishboard.membership.plus.monthly"
    /// 연간 19,000원
    static let yearly = "wishboard.membership.plus.yearly"
    static let all: [String] = [monthly, yearly]
}

// MARK: - 무엇을 무엇으로 판단하는가

// 판단의 근거는 **그 질문이 누구에 관한 것이냐** 로 갈립니다.
//
//   - **위시보드 계정**에 관한 질문  -> 우리 서버가 1순위. StoreKit 은 보조.
//       구독 중인가, 체험을 써 봤는가, 지금 체험 중인가, 언제 만료인가
//   - **Apple 계정**에 관한 질문     -> StoreKit 이 맞음.
//       가격과 통화(해외 스토어프론트), 거래 서명 검증
//
// StoreKit 의 `Transaction.currentEntitlements` 는 **기기에 로그인된 Apple 계정** 기준이라,
// 위시보드 계정을 갈아타도 그대로 남습니다. 그것만 보고 구독 여부를 정하면
// 같은 Apple 계정에서 다른 위시보드 계정으로 로그인한 사람이 Plus 를 그냥 씁니다.
// 반대로 Apple 계정을 바꾸면 돈 낸 사람에게 광고가 붙습니다.
//
// 서버는 위시보드 계정 ↔ 결제한 Apple 계정 매핑까지 들고 갈 예정입니다.

// MARK: - 정해지지 않은 정책

// TODO: 아래 네 가지는 정해지는 대로 이 파일부터 고치면 됩니다.
//
// 구독 정책은 위시보드 계정 기준으로 가기로 했지만, 애플이 쥐고 있어서 서버로는
// 바꿀 수 없는 부분이 있습니다.
//
// (체험 이력 / 진행 중 / 적격 여부는 서버의 `membership.freeTrialStatus` 로 해결됐습니다.
//  `ServerFreeTrialStatus` 를 보세요.)
//
// 1. 둘이 어긋날 때
//    위시보드 계정은 체험 대상인데 그 기기의 Apple 계정이 이미 체험을 써 봤다면,
//    애플은 체험을 주지 않고 바로 결제합니다. 마이페이지는 "무료 체험하기"라고
//    적혀 있는데 결제가 바로 되는 상황입니다. 결제 화면 문구는 애플 기준을 따라
//    체험 없는 쪽으로 떨어지지만(`isEligibleForTrial`), 그 전에 따로 안내할지는 미정입니다.
//
// 2. 구매 복원
//    복원은 Apple 계정에 묶인 거래를 불러옵니다. 다른 위시보드 계정으로 로그인한
//    기기에서 복원했을 때 그 구독을 누구 것으로 볼지 정해야 합니다.
//
// 3. 구독 해지
//    해지는 App Store 설정에서 일어나서 서버가 바로 알 수 없습니다.
//    서버가 애플 알림(App Store Server Notifications)을 받을지 정해야 합니다.
//
// 4. 환불
//    애플이 환불하면 기기에서는 권한이 빠지지만, 서버 상태를 언제 어떻게 맞출지
//    정해지지 않았습니다.

/// 구독 요금제.
enum SubscriptionPlan: CaseIterable {
    case yearly
    case monthly

    var productID: String {
        switch self {
        case .yearly: return SubscriptionProduct.yearly
        case .monthly: return SubscriptionProduct.monthly
        }
    }

    /// 카드 제목
    var title: String {
        switch self {
        case .yearly: return "연간"
        case .monthly: return "월간"
        }
    }

    /// 가격 뒤에 붙는 기간
    var priceSuffix: String {
        switch self {
        case .yearly: return "/년"
        case .monthly: return "/월"
        }
    }

    /// 자동 결제 주기를 풀어 쓴 말. 플로팅 영역 문구에 들어갑니다.
    var renewalPhrase: String {
        switch self {
        case .yearly: return "1년마다"
        case .monthly: return "월마다"
        }
    }

    /// 체험 없이 바로 결제될 때 쓰는 주기 표현. "매년 19,000원이 자동 결제돼요" 의 앞부분입니다.
    var chargeCyclePhrase: String {
        switch self {
        case .yearly: return "매년"
        case .monthly: return "매월"
        }
    }
}

/// Wish Board Plus 구독을 다루는 StoreKit 2 레이어.
///
/// 화면이 보는 값은 모두 여기서 나옵니다. 가격은 App Store 가 내려주는 그대로 쓰기 때문에
/// 해외 스토어프론트를 쓰는 사용자에게도 그 나라 통화와 금액으로 보입니다.
/// (한국 계정이 아니면 ₩19,000 이 아니라 그쪽 가격이 뜹니다. 하드코딩하면 안 되는 이유입니다.)
@MainActor
final class SubscriptionStore: ObservableObject {

    static let shared = SubscriptionStore()

    /// 불러온 상품. 비어 있으면 가격 자리에 "-" 가 보입니다.
    @Published private(set) var products: [SubscriptionPlan: Product] = [:]

    /// 지금 구독 중인지. 앱을 켠 직후에는 마지막으로 저장해 둔 값으로 시작합니다.
    ///
    /// 서버와 StoreKit 을 합친 결과입니다. 직접 쓰지 말고 `recomputeSubscribed()` 를 거칩니다.
    @Published private(set) var isSubscribed: Bool = UserManager.isPlusSubscriber

    /// 서버 `/user` 가 알려 준 구독 여부. **아직 못 물어봤으면 nil** 입니다.
    ///
    /// nil 과 false 는 다릅니다. nil 은 "모른다", false 는 "서버가 구독 아니라고 했다" 입니다.
    private var serverIsPlus: Bool?

    /// StoreKit 권한으로 본 구독 여부. 서버 답이 없을 때만 씁니다.
    private var storeKitSubscribed: Bool = UserManager.isPlusSubscriber

    /// 이 구독을 어느 스토어에서 결제했는지.
    enum PurchasedStore {
        case apple
        case google
        /// 서버가 우리가 모르는 값을 준 경우입니다.
        case other
    }

    /// 서버가 알려 준 결제 스토어. 구독한 적이 없거나 아직 못 물어봤으면 nil 입니다.
    ///
    /// 해지는 **결제한 스토어에서만** 됩니다. 안드로이드에서 결제한 구독을 아이폰에서
    /// 해지할 수는 없어서, 애플 구독 관리 화면으로 보내면 빈 화면만 보게 됩니다.
    private(set) var purchasedStore: PurchasedStore?

    /// 이 기기에서 결제를 승인할 수 있는지.
    ///
    /// 스크린 타임의 '콘텐츠 및 개인정보 보호 제한' 에서 인앱 구입을 꺼 두면 `false` 입니다.
    /// 애플 문서는 `false` 면 인앱 결제를 권하지 말라고 합니다.
    var canMakePayments: Bool { AppStore.canMakePayments }

    /// 서버가 내려준 결제 식별 토큰. 결제할 때 이 값을 그대로 넘겨야 합니다.
    ///
    /// 앱이 만들어 낸 값을 넘기면 서버가 못 알아봅니다. 그러면 A 구독이 만료된 뒤
    /// B 계정으로 새로 결제해도 애플이 B 에 연결해 주지 않습니다.
    private var serverAppAccountToken: UUID?

    /// 지금 결제하면 무료 체험이 붙는지.
    ///
    /// App Store 기준이라 "이 **기기의 Apple 계정**으로 결제하면 실제로 어떻게 되는가" 를 말합니다.
    /// 결제 화면 문구는 실제 결제 결과를 따라야 하므로 이 값을 봅니다.
    ///
    /// 반대로 "이 **위시보드 계정**이 체험을 써 봤는가" 는 서버만 알 수 있습니다.
    /// 마이페이지 메뉴 문구처럼 계정 이력을 묻는 자리에는 쓰면 안 됩니다.
    @Published private(set) var isEligibleForTrial: Bool = true

    /// 마이페이지가 보는 구독 상태. 앱을 켠 직후에는 마지막으로 저장해 둔 값으로 시작합니다.
    @Published private(set) var membership: MembershipState = .stored

    /// 지금 구독이 무료 체험으로 시작한 건인지. App Store 거래 기준입니다.
    private var startedWithTrialOffer = false

    /// 서버가 알려 준 무료 체험 정보.
    ///
    /// `membership.freeTrialStatus` 에서 옵니다. 서버가 모르는 값을 주면 **그대로 둡니다.**
    /// 틀린 체험 문구를 띄우느니 직전 값을 유지하는 편이 낫습니다.
    private var serverTrialInfo: ServerTrialInfo?

    /// 지금 구독의 결제 주기. 서버가 알려 줍니다.
    ///
    /// 구독 중이 아니면 nil 입니다. 구독 중이어도 서버가 모르는 상품이면 nil 일 수 있어서,
    /// 있는 값으로만 써야 합니다. Apple 에서 월간 → 연간으로 바꾸면 **다음 갱신일부터**
    /// 연간으로 바뀝니다.
    @Published private(set) var currentPeriod: SubscriptionPlan?

    /// 지금 구독이 끝나는 시각. 서버가 알려 줍니다.
    ///
    /// 자동 갱신이 켜져 있으면 **다음 결제일**이고, 꺼져 있으면 **권한이 사라지는 날**입니다.
    /// 구독 중이 아니면 nil 입니다.
    ///
    /// StoreKit 의 만료일 대신 이 값을 쓰는 이유는, 서버가 다른 Apple 계정이나
    /// 안드로이드에서 결제한 구독의 만료일도 알고 있기 때문입니다.
    @Published private(set) var currentExpiresAt: Date?

    /// 자동 갱신이 켜져 있는지. **서버가 알려 준 값**입니다.
    ///
    /// 양쪽 스토어 중 하나라도 켜져 있으면 true 이고, FREE 면 false 입니다.
    /// 해지했지만 아직 기간이 남은 상태는 `plan` 이 PLUS 이면서 이 값이 false 입니다.
    ///
    /// StoreKit 의 `willAutoRenew` 는 **이 기기의 Apple 계정**만 알아서, 안드로이드나
    /// 다른 Apple 계정에서 결제한 구독이면 아무 답도 주지 못합니다. 그래서 이 값이 1순위입니다.
    /// 서버가 주지 않았으면 nil 입니다.
    private var serverAutoRenew: Bool?

    #if DEBUG
    /// 지금 켜져 있는 디버그 상태 프리셋. nil 이면 평소처럼 서버를 따릅니다.
    private(set) var debugPreset: DebugMembershipPreset? = SubscriptionStore.storedDebugPreset

    /// 프리셋이 자기 자신을 반영하는 중인지.
    ///
    /// 프리셋이 켜져 있으면 `applyServerMembership` 은 서버 응답을 버리는데,
    /// 프리셋도 같은 함수를 거쳐 들어오기 때문에 그때만 통과시킬 표시가 필요합니다.
    private var isApplyingDebugPreset = false
    #endif

    /// 다음 결제일. 서버가 알려 줍니다. 자동 갱신이 꺼져 있으면 nil 입니다.
    private var serverNextPaymentAt: Date?

    /// 다음 결제 금액과 통화. 서버가 모르면 nil 입니다.
    ///
    /// App Store 가격과 달리 **다른 스토어에서 결제한 구독의 금액도** 알고 있습니다.
    private var serverNextPaymentPrice: Decimal?
    private var serverNextPaymentCurrency: String?

    /// 서버가 주는 시각 문자열을 날짜로 바꿉니다.
    ///
    /// `"2027-01-07 12:00:00"` 형태이고 **한국 시간** 기준입니다. ISO8601 이 아니라
    /// 형식을 직접 지정해야 합니다.
    private static func parseServerDate(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: text)
    }

    /// 화면에 띄울 `2027.01.12` 형태로 바꿉니다.
    static func displayDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: date)
    }

    /// 서버 기준 무료 체험 정보.
    /// 서버가 내려주는 무료 체험 상태. 계정당 한 번이고 iOS·Android 를 합쳐서 봅니다.
    enum ServerFreeTrialStatus: String {
        /// 체험을 쓴 적이 없음. **스토어도 체험 대상이라고 할 때만** 체험 문구를 보여 줍니다.
        case notUsed = "NOT_USED"
        /// 지금 체험 중. 이때 `plan` 은 PLUS 입니다.
        case inProgress = "IN_PROGRESS"
        /// 체험을 썼고 끝남. FREE 가 되어도 이 값은 유지됩니다.
        ///
        /// 체험 뒤 첫 결제가 실패한 유예 기간도 여기에 들어갑니다.
        case used = "USED"

        /// 이 상태가 뜻하는 체험 정보.
        ///
        /// 체험 중인 사람도 체험을 '다시' 받을 수는 없으므로 `hasUsedFreeTrial` 은 참입니다.
        var trialInfo: ServerTrialInfo {
            ServerTrialInfo(hasUsedFreeTrial: self != .notUsed,
                            isInFreeTrial: self == .inProgress)
        }
    }

    struct ServerTrialInfo {
        /// 이 위시보드 계정이 무료 체험을 이미 써 봤는지.
        let hasUsedFreeTrial: Bool
        /// 지금이 무료 체험 기간인지.
        let isInFreeTrial: Bool
    }

    /// 지금 이 사용자가 무료 체험으로 시작할 수 있는지.
    ///
    /// 규칙은 **스토어 체험 가능 && 위시보드 계정 체험 미사용** 입니다.
    /// 결제 화면 문구를 고르는 데 씁니다.
    ///
    /// 뒷항(`hasUsedFreeTrial`)은 서버의 `membership.freeTrialStatus` 에서 옵니다.
    /// 그래서 같은 위시보드 계정이면 Apple 계정을 새로 만들어도 체험 문구가 뜨지 않습니다.
    ///
    /// TODO: 문구를 막는 것과 실제 체험을 막는 건 다른 문제입니다. 실제로 막으려면
    /// 서버가 `allowIntroductoryOffer: false` 로 서명한 JWS 를 내려 주고,
    /// 결제할 때 `Product.PurchaseOption.introductoryOfferEligibility(compactJWS:)`
    /// 로 넘겨야 합니다.
    func canStartFreeTrial(for plan: SubscriptionPlan) -> Bool {
        // 이 요금제에 체험 혜택이 안 달려 있으면 거기서 끝입니다.
        //
        // 월간·연간 **둘 다 체험이 달려 있습니다.** 어느 쪽인지로 가르지 않고,
        // App Store 에서 받은 상품에 실제로 혜택이 붙어 있는지만 봅니다.
        guard trialDays(for: plan) != nil else { return false }

        let usedOnWishboard = serverTrialInfo?.hasUsedFreeTrial ?? false
        return isEligibleForTrial && !usedOnWishboard
    }

    /// 서버 `/user` 응답의 `membership.plan` 을 반영합니다.
    ///
    /// **`plan` 이 "PLUS" 여야 구독 중입니다.** 구독한 적이 없어 `membership` 이 통째로
    /// 안 내려오면 `plan` 에 nil 을 넘기면 됩니다. 그것도 "서버가 구독 아니라고 답했다" 로
    /// 기록돼서, "아직 안 물어봤다" 와 구분됩니다.
    ///
    /// 조회에 **실패했을 때는 부르지 마세요.** 부르면 구독자를 미구독으로 떨어뜨립니다.
    ///
    /// 응답 구조체를 통째로 받습니다. 필드를 하나씩 받는 오버로드를 따로 두면
    /// 서버가 필드를 늘릴 때 한쪽만 고쳐 놓게 되므로, 입구를 하나로 둡니다.
    /// 구매 검증(`/membership/verify`) 의 응답도 같은 구조라 그대로 넘기면 됩니다.
    func applyServerMembership(from membership: UserInfoResponse.Membership?) {
        #if DEBUG
        // 디버그 상태 프리셋이 켜져 있으면 서버 응답으로 덮어쓰지 않습니다.
        if debugPreset != nil, !isApplyingDebugPreset { return }
        #endif

        let plan = membership?.plan
        let store = membership?.store
        let appAccountToken = membership?.appAccountToken
        let period = membership?.period
        let freeTrialStatus = membership?.freeTrialStatus
        let expiresAt = membership?.expiresAt
        let autoRenew = membership?.autoRenew
        let nextPaymentAt = membership?.nextPaymentAt
        let nextPaymentPrice = membership?.nextPaymentPrice
        let nextPaymentCurrency = membership?.nextPaymentCurrency

        // 등급이 늘어날 수 있습니다. 서버 설명대로 **모르는 값은 FREE 가 아니라 유료**로 봅니다.
        // 새 등급이 생겼을 때 돈 낸 사람을 미구독으로 떨어뜨리지 않기 위해서입니다.
        // 값 자체가 없으면(구독한 적이 없어 membership 이 통째로 안 내려온 경우) 미구독입니다.
        if let plan = plan?.uppercased(), !plan.isEmpty {
            serverIsPlus = plan != "FREE"
        } else {
            serverIsPlus = false
        }

        currentExpiresAt = Self.parseServerDate(expiresAt)

        switch period?.uppercased() {
        case "MONTHLY": currentPeriod = .monthly
        case "YEARLY": currentPeriod = .yearly
        default: currentPeriod = nil
        }

        // 모르는 값이 오면 반영하지 않습니다. 틀린 체험 문구를 띄우느니 그대로 두는 편이 낫습니다.
        if let status = freeTrialStatus.flatMap({ ServerFreeTrialStatus(rawValue: $0.uppercased()) }) {
            serverTrialInfo = status.trialInfo
        }

        // FREE 면 null 이 옵니다. 그때는 해지할 것도 없어 비워 둡니다.
        switch store?.uppercased() {
        case "APPLE": purchasedStore = .apple
        case "GOOGLE": purchasedStore = .google
        case .some(let raw) where !raw.isEmpty: purchasedStore = .other
        default: purchasedStore = nil
        }

        if let appAccountToken, let uuid = UUID(uuidString: appAccountToken) {
            serverAppAccountToken = uuid
        }

        // 자동 갱신이 꺼져 있으면 다음 결제 관련 값은 전부 내려오지 않습니다.
        // 서버가 준 그대로 반영합니다. nil 이면 nil 로 둬야 '모른다' 가 유지됩니다.
        serverAutoRenew = autoRenew
        serverNextPaymentAt = Self.parseServerDate(nextPaymentAt)
        serverNextPaymentPrice = nextPaymentPrice
        serverNextPaymentCurrency = nextPaymentCurrency

        recomputeSubscribed()
    }

    /// 서버와 StoreKit 을 합쳐 구독 여부를 정합니다.
    private func recomputeSubscribed() {
        // 서버가 1순위입니다. 아직 답을 못 받았을 때만(앱 첫 실행·오프라인) StoreKit 을 씁니다.
        let subscribed = serverIsPlus ?? storeKitSubscribed

        isSubscribed = subscribed
        UserManager.isPlusSubscriber = subscribed
        updateMembership()
    }

    /// 서버에서 받은 체험 정보를 반영합니다.
    func applyServerTrialInfo(_ info: ServerTrialInfo) {
        #if DEBUG
        if debugPreset != nil, !isApplyingDebugPreset { return }
        #endif

        serverTrialInfo = info
        updateMembership()
    }

    /// 상품을 불러오는 중인지. 버튼을 잠깐 막는 데 씁니다.
    @Published private(set) var isLoadingProducts: Bool = false

    private var updatesTask: _Concurrency.Task<Void, Never>?

    private init() {}

    // MARK: - 시작

    /// 앱이 켜질 때 한 번 부릅니다.
    ///
    /// 자동 갱신·환불·구입 요청 승인은 앱이 꺼져 있는 동안에도 일어나기 때문에,
    /// `Transaction.updates` 를 계속 듣고 있어야 상태가 어긋나지 않습니다.
    func start() {
        guard updatesTask == nil else { return }

        updatesTask = _Concurrency.Task { [weak self] in
            for await verification in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = verification {
                    // 자동 갱신·구입 요청 승인도 서버가 알아야 합니다. 여기서도 200 일 때만 끝냅니다.
                    if case .verified = await self.verifyWithServer(transactionID: transaction.id) {
                        await transaction.finish()
                    }
                }
                await self.refreshStatus()
            }
        }

        _Concurrency.Task {
            await loadProducts()
            await resendUnfinishedTransactions()
            await refreshStatus()
        }

        #if DEBUG
        // 앱을 껐다 켜도 고른 상태가 유지되도록 저장해 둔 프리셋을 다시 입힙니다.
        if let preset = debugPreset {
            applyDebugPreset(preset)
        }
        #endif
    }

    // MARK: - 상품

    /// App Store 에서 구독 상품을 받아옵니다.
    ///
    /// 빈 배열이 돌아오면 상품 ID 오타, 유료 계약 미체결, 번들 ID 불일치 중 하나입니다.
    func loadProducts() async {
        // 두 요금제를 다 받아 올 때까지는 다시 시도합니다.
        //
        // 예전에는 하나라도 받으면 더 부르지 않았는데, 그러면 App Store 가 한쪽만
        // 내려준 날에 그 상태로 굳어 버립니다. '약 17% 할인' 처럼 두 상품이 다 있어야
        // 나오는 값은 그 뒤로 영영 안 나옵니다.
        guard products.count < SubscriptionPlan.allCases.count else { return }
        guard !isLoadingProducts else { return }

        isLoadingProducts = true
        defer { isLoadingProducts = false }

        do {
            let fetched = try await Product.products(for: SubscriptionProduct.all)
            var mapped: [SubscriptionPlan: Product] = [:]
            for plan in SubscriptionPlan.allCases {
                mapped[plan] = fetched.first { $0.id == plan.productID }
            }
            products = mapped

            #if DEBUG
            let missing = SubscriptionPlan.allCases
                .filter { mapped[$0] == nil }
                .map(\.productID)
            if !missing.isEmpty {
                print("⚠️ App Store 에서 못 받은 상품: \(missing.joined(separator: ", "))")
            }
            #endif

            await refreshTrialEligibility()
        } catch {
            // 네트워크가 끊겼을 때입니다. 화면은 가격 없이 그려지고, 다시 들어오면 재시도합니다.
            // 이미 받아 둔 게 있으면 지우지 않습니다. 지우면 보이던 가격까지 '-' 로 돌아갑니다.
            #if DEBUG
            print("⚠️ 상품 조회 실패: \(error)")
            #endif
        }
    }

    /// 스토어 기준 무료 체험 자격을 다시 확인합니다.
    ///
    /// 결제 화면에서 체험 안내 문구를 띄울지 정하는 데만 씁니다.
    /// 마이페이지 메뉴 문구는 서버 응답을 따라야 해서 이 값을 보지 않습니다.
    ///
    /// `loadProducts()` 는 두 상품을 다 받으면 더 돌지 않아, 그 안에만 두면
    /// 한 번 정해진 뒤로는 다시 계산할 길이 없습니다. 그래서 따로 빼 둡니다.
    func refreshTrialEligibility() async {
        guard let yearly = products[.yearly] else { return }
        isEligibleForTrial = await yearly.subscription?.isEligibleForIntroOffer ?? false
    }

    func product(for plan: SubscriptionPlan) -> Product? {
        products[plan]
    }

    // MARK: - 구독 상태

    /// 지금 유효한 구독이 있는지 다시 확인합니다.
    func refreshStatus() async {
        var subscribed = false
        var inTrial = false
        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification else { continue }
            guard SubscriptionProduct.all.contains(transaction.productID) else { continue }
            // 환불된 거래는 권한에서 빠지지만, 혹시 남아 있어도 걸러 냅니다.
            // TODO: 서버 상태를 언제 맞출지는 미정입니다. 파일 맨 위 5번.
            if transaction.revocationDate == nil {
                subscribed = true

                // 무료 체험으로 시작한 구독이면 아직 체험 중입니다.
                // 체험이 끝나고 결제가 되면 이 값이 없는 새 거래로 바뀝니다.
                //
                // 도입 혜택(introductory)에는 선결제·분할 할인도 있어서,
                // 혜택 종류가 아니라 결제 방식이 무료 체험인지를 봐야 합니다.
                if transaction.offer?.paymentMode == .freeTrial {
                    inTrial = true
                }
            }
        }

        storeKitSubscribed = subscribed
        startedWithTrialOffer = inTrial
        recomputeSubscribed()
    }

    /// 구독 여부와 체험 정보를 합쳐 마이페이지가 쓸 하나의 상태로 만듭니다.
    ///
    /// 체험 관련 판단은 **서버 응답을 따라야 합니다.** App Store 가 알려 주는
    /// `isEligibleForIntroOffer` 는 위시보드 계정이 아니라 기기에 로그인된 Apple 계정
    /// 기준이라, 계정을 바꾸면 값이 달라져 여기 쓰면 안 됩니다.
    private func updateMembership() {
        let state: MembershipState

        if isSubscribed {
            // 서버의 `freeTrialStatus` 가 1순위입니다. 아직 `/user` 를 못 불렀을 때만
            // 지금 거래가 체험 혜택으로 시작했는지로 대신 봅니다.
            let inTrial = serverTrialInfo?.isInFreeTrial ?? startedWithTrialOffer
            state = inTrial ? .freeTrial : .subscribed
        } else {
            // 서버가 체험 이력을 알려 주기 전에는 '아직 안 써 봤다'로 둡니다.
            // 그래야 처음 들어온 사람에게 체험 문구가 뜹니다.
            let hasUsedTrial = serverTrialInfo?.hasUsedFreeTrial ?? false
            state = .none(trialAvailable: !hasUsedTrial)
        }

        membership = state
        state.store()
    }

    // MARK: - 구매

    enum PurchaseOutcome {
        /// 결제 완료. 이용 기록 동의 시트를 띄울 차례입니다.
        case success
        /// 결제 시트를 닫음
        case cancelled
        /// 구입 요청(Ask to Buy) 승인 대기 등. 승인되면 `Transaction.updates` 로 들어옵니다.
        ///
        /// 자녀 계정이 보호자 승인을 받아야 하는 경우입니다. 우리가 구독에 가족 공유를
        /// 켰는지와는 상관없이, 구매자 쪽 Apple 계정 설정으로 생깁니다.
        case pending
        /// 결제는 됐지만 서버가 아직 확인하지 못했습니다. 다음 실행 때 다시 보냅니다.
        case verifyPending
        /// 결제는 됐지만 서버가 받아 주지 않았습니다. 다시 보내도 같습니다.
        ///
        /// `message` 는 서버가 내려준 문구입니다. 409 일 때만 사용자에게 보여 줍니다.
        case verifyRejected(isConflict: Bool, message: String?)
    }

    /// 구매 복원 결과.
    enum RestoreOutcome {
        /// 구독을 이 계정에 붙였습니다.
        case restored
        /// 이 Apple 계정에 복원할 구독이 없습니다.
        case empty
        /// 서버가 받아 주지 않았습니다. 다른 계정에서 이용 중인 구독인 경우입니다.
        case rejected(message: String?)
    }

    /// `/verify` 한 번의 결과.
    ///
    /// **`verified` 일 때만 `transaction.finish()` 를 부릅니다.** 끝내 버리면 그 거래는
    /// `Transaction.unfinished` 에서도 사라져서 다시 보낼 방법이 없어집니다.
    /// 청구는 됐는데 혜택이 없는 상태로 굳는다는 뜻이라, 성공이 확실할 때만 끝냅니다.
    private enum VerifyOutcome {
        case verified
        /// 지금은 실패했지만 다시 보내면 되는 경우. 거래를 남겨 둡니다.
        case retryable
        /// 다시 보내도 소용없는 경우. `isConflict` 는 409(다른 계정의 구독)입니다.
        case rejected(isConflict: Bool, message: String?)
    }

    enum StoreError: LocalizedError {
        case productUnavailable
        case notVerified
        /// 구독 상태를 받아 오지 못했습니다.
        ///
        /// 누구인지 모르는 채로 결제하면 체험을 잘못 줄 수 있어서 **결제하지 않습니다.**
        case membershipUnavailable
        /// 무료 체험을 막는 서명을 받지 못했습니다.
        ///
        /// 서명 없이 결제하면 체험을 이미 쓴 계정에도 Apple 이 체험을 줄 수 있어서,
        /// 받지 못하면 **구매를 진행하지 않습니다.**
        case trialSignatureUnavailable

        var errorDescription: String? {
            switch self {
            case .productUnavailable:
                return "상품 정보를 불러오지 못했어요.\n잠시 후 다시 시도해 주세요."
            case .membershipUnavailable:
                return "결제를 준비하지 못했어요.\n잠시 후 다시 시도해 주세요."
            case .trialSignatureUnavailable:
                return "결제를 준비하지 못했어요.\n잠시 후 다시 시도해 주세요."
            case .notVerified:
                return "결제를 확인하지 못했어요.\n잠시 후 다시 시도해 주세요."
            }
        }
    }

    func purchase(_ plan: SubscriptionPlan) async throws -> PurchaseOutcome {
        guard let product = products[plan] else { throw StoreError.productUnavailable }

        // 결제 직전에 서버 상태를 다시 받아 옵니다.
        //
        // 앱을 켤 때 받아 둔 값은 오래됐을 수 있고, 그때 조회가 실패했으면 아예 없습니다.
        // 이 값으로 두 가지가 갈립니다.
        //
        // - `appAccountToken`: 이 거래를 위시보드 계정에 묶는 값
        // - `freeTrialStatus`: 무료 체험을 막아야 하는지
        //
        // 특히 체험은 **틀리면 되돌릴 수 없습니다.** 한 번 나간 체험은 거둘 수 없어서,
        // 모르는 채로 결제하느니 막고 다시 시도하게 합니다. 결제 시트 자체도 네트워크를
        // 쓰기 때문에, 여기서 실패하는 상황이면 결제도 어차피 어렵습니다.
        guard await refreshServerMembership() else {
            throw StoreError.membershipUnavailable
        }

        // 서버가 내려준 값을 그대로 넘깁니다. 앱이 만든 값은 서버가 못 알아봅니다.
        var options: Set<Product.PurchaseOption> = []
        if let token = serverAppAccountToken {
            options.insert(.appAccountToken(token))
        }

        if needsTrialBlockingSignature(for: plan) {
            // 받지 못하면 결제하지 않습니다. 서명 없이 결제하면 체험을 이미 쓴 계정에도
            // Apple 이 체험을 줘 버립니다. 막으려고 부르는 것이라 건너뛰면 의미가 없습니다.
            guard let signature = await trialBlockingSignature(for: product) else {
                throw StoreError.trialSignatureUnavailable
            }
            options.insert(.introductoryOfferEligibility(compactJWS: signature))
        }

        let result = try await product.purchase(options: options)

        switch result {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                throw StoreError.notVerified
            }
            switch await verifyWithServer(transactionID: transaction.id) {
            case .verified:
                // 서버가 구독을 계정에 붙였습니다. 이제 거래를 끝내도 됩니다.
                // 응답에 딸려 온 membership 은 이미 반영됐습니다.
                await transaction.finish()
                await refreshStatus()
                return .success

            case .retryable:
                // 결제는 됐고 서버가 아직 모를 뿐입니다. 거래를 남겨 두면 다음 실행 때
                // 다시 보냅니다. 그 사이 화면이 미구독으로 보이지 않게 StoreKit 을 씁니다.
                serverIsPlus = nil
                await refreshStatus()
                return .verifyPending

            case .rejected(let isConflict, let message):
                // 이 구독이 우리 계정 것이 아닐 수 있습니다(409). StoreKit 으로 떨어뜨리면
                // 남의 구독을 우리 것처럼 보여 주게 되므로 서버가 알려 준 값을 그대로 둡니다.
                await refreshStatus()
                return .verifyRejected(isConflict: isConflict, message: message)
            }

        case .userCancelled:
            return .cancelled

        case .pending:
            return .pending

        @unknown default:
            return .cancelled
        }
    }

    /// 구매 복원. App Store 와 거래 내역을 다시 맞춥니다.
    ///
    /// TODO: 복원한 구독을 어느 위시보드 계정 것으로 볼지 미정입니다. 파일 맨 위 3번.
    ///
    /// - Returns: 복원된 구독이 있으면 true.
    func restore() async throws -> RestoreOutcome {
        try await AppStore.sync()

        // 스펙상 복원 때도 `/verify` 를 불러야 서버가 이 계정에 구독을 붙입니다.
        //
        // 여기서 `serverIsPlus` 를 비우지 않는 이유는, 다른 스토어에서 결제한 사람이
        // 복원을 눌렀을 때 StoreKit 에는 아무것도 없어서 PLUS 가 지워지기 때문입니다.
        var sawConflict = false
        var conflictMessage: String?

        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification else { continue }
            guard SubscriptionProduct.all.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }

            switch await verifyWithServer(transactionID: transaction.id) {
            case .verified:
                await transaction.finish()
            case .retryable:
                // 서버가 잠깐 답을 못 줬습니다. 거래를 남겨 두면 다음 실행 때 다시 보냅니다.
                break
            case .rejected(let isConflict, let message):
                if isConflict {
                    sawConflict = true
                    conflictMessage = message
                }
            }
        }

        await refreshStatus()

        // 다른 계정이 쓰고 있는 구독이면 복원됐다고 말하면 안 됩니다.
        if sawConflict { return .rejected(message: conflictMessage) }
        return isSubscribed ? .restored : .empty
    }

    /// 자동 갱신이 켜져 있는지.
    ///
    /// 해지를 눌러도 이미 결제한 기간이 끝날 때까지는 구독 권한이 그대로 남습니다.
    /// 그래서 "해지했는지" 는 권한 유무가 아니라 이 값으로 판단해야 합니다.
    /// 판단할 근거가 없으면 nil 입니다.
    func willAutoRenew() async -> Bool? {
        for plan in SubscriptionPlan.allCases {
            guard let subscription = products[plan]?.subscription,
                  let statuses = try? await subscription.status else { continue }

            for status in statuses {
                guard status.state == .subscribed || status.state == .inGracePeriod,
                      case .verified(let renewalInfo) = status.renewalInfo else { continue }
                return renewalInfo.willAutoRenew
            }
        }
        return nil
    }

    // MARK: - 탈퇴 전 안내 (#221)

    /// 탈퇴하기 전에 먼저 알려 줘야 하는 구독 상태.
    ///
    /// 탈퇴해도 **스토어 구독은 그대로 남습니다.** 위시보드 계정과 스토어 구독은 서로
    /// 다른 것이라, 계정을 지워도 애플·구글은 계속 돈을 받아 갑니다. 그래서 탈퇴 전에
    /// 한 번 세워 둡니다.
    enum WithdrawWarning: Equatable {
        /// 자동 갱신이 켜져 있어 탈퇴 후에도 결제가 이어집니다.
        case autoRenewing(storeName: String, nextChargeDate: String?, price: String?)
        /// 무료 체험 중입니다. 체험이 끝나면 첫 결제가 나갑니다.
        case freeTrial(storeName: String, firstChargeDate: String?, price: String?)
        /// 이미 해지해 더 결제되지 않습니다. 남은 기간만 잃습니다.
        case cancelled(usableUntil: String?)
    }

    /// 탈퇴 버튼을 눌렀을 때 세워야 할 안내. 없으면 nil 이고 그대로 탈퇴합니다.
    func withdrawWarning() async -> WithdrawWarning? {
        // 계정을 지우기 직전이라 오래된 값으로 안내하면 안 됩니다. 한 번 새로 받아 옵니다.
        // 실패해도 이미 받아 둔 값은 지워지지 않아 그대로 이어서 판단합니다.
        _ = await refreshServerMembership()

        guard isSubscribed else { return nil }

        // **자동 갱신은 서버가 1순위입니다.** StoreKit 은 이 기기의 Apple 계정만 알아서,
        // 안드로이드나 다른 Apple 계정에서 결제한 구독이면 답을 주지 못합니다.
        // 서버가 값을 주지 않았을 때만 StoreKit 으로 내려갑니다.
        //
        // `??` 로 쓸 수 없습니다. 오른쪽이 `@autoclosure` 라 `await` 를 담지 못해
        // "'async' call in an autoclosure that does not support concurrency" 가 납니다.
        let autoRenew: Bool?
        if let serverValue = serverAutoRenew {
            autoRenew = serverValue
        } else {
            autoRenew = await willAutoRenew()
        }

        // 해지한 사람에게는 '언제까지 쓸 수 있는지'를, 그 밖에는 '다음에 언제 빠지는지'를
        // 보여 줍니다. 자동 갱신이 꺼져 있으면 서버가 다음 결제일을 주지 않습니다.
        let usableUntil = currentExpiresAt.map(Self.displayDate)
        let chargeDate = (serverNextPaymentAt ?? currentExpiresAt).map(Self.displayDate)

        // 이미 해지한 사람에게 "결제가 계속돼요" 라고 하면 안 됩니다. 그래서 먼저 봅니다.
        // 체험 중에 해지한 경우도 여기로 옵니다. 더 나갈 돈이 없는 건 같습니다.
        if autoRenew == false {
            return .cancelled(usableUntil: usableUntil)
        }

        // 체험 중이면 아직 한 번도 결제된 적이 없어서, 본인이 '구독 중'인 줄 모릅니다.
        // 그래서 따로 떼어 안내합니다.
        if serverTrialInfo?.isInFreeTrial == true {
            return .freeTrial(storeName: storeDisplayName,
                              firstChargeDate: chargeDate,
                              price: currentPriceText)
        }

        // 여기까지 왔는데 `autoRenew` 가 nil 이면 서버도 StoreKit 도 모르는 구독입니다.
        // 그래도 서버는 구독 중이라고 하므로 **결제가 이어진다고 보고** 경고합니다.
        // 경고를 빠뜨려 돈이 계속 빠지는 쪽이, 이미 해지한 사람이 경고를 한 번 더
        // 보는 쪽보다 나쁩니다.
        return .autoRenewing(storeName: storeDisplayName,
                             nextChargeDate: chargeDate,
                             price: currentPriceText)
    }

    /// 결제한 스토어 이름. 해지하러 갈 곳을 가리킵니다.
    ///
    /// 서버 답이 없으면 이 기기에서 결제한 것으로 보고 App Store 라고 합니다.
    private var storeDisplayName: String {
        switch purchasedStore {
        case .some(.google): return "Google Play"
        case .none, .some(.apple), .some(.other): return "App Store"
        }
    }

    /// `월 ₩1,900` 처럼 주기를 앞에 붙인 가격.
    ///
    /// 금액은 **서버가 알려 준 다음 결제 금액이 1순위**입니다. 다른 스토어에서 결제한
    /// 구독의 금액도 알고 있고, 할인이 걸려 있으면 실제로 빠질 금액이 옵니다.
    /// 서버가 금액을 모르면 App Store 에서 받은 값으로 내려갑니다.
    ///
    /// 주기를 모르면(서버가 모르는 상품) nil 입니다. 가격 줄을 빼고 보여 줍니다.
    private var currentPriceText: String? {
        guard let plan = currentPeriod,
              let price = serverNextPaymentPriceText ?? priceText(for: plan) else { return nil }
        switch plan {
        case .monthly: return "월 \(price)"
        case .yearly: return "연 \(price)"
        }
    }

    /// 서버가 알려 준 다음 결제 금액을 그 통화 형식으로 적습니다. 모르면 nil 입니다.
    private var serverNextPaymentPriceText: String? {
        guard let price = serverNextPaymentPrice,
              let code = serverNextPaymentCurrency, !code.isEmpty else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        // 통화 코드를 먼저 바꾸면 locale 을 넣을 때 되돌아갑니다. 순서를 지켜야 합니다.
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.currencyCode = code
        return formatter.string(from: NSDecimalNumber(decimal: price))
    }

    /// 애플이 제공하는 구독 관리 시트. 해지는 여기서 이뤄집니다.
    ///
    /// TODO: 여기서 해지해도 서버는 바로 알 수 없습니다. 파일 맨 위 4번.
    func openManageSubscriptions() async {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else { return }

        try? await AppStore.showManageSubscriptions(in: scene)
        // 시트에서 해지하고 돌아와도 알림은 따로 없어서, 닫힌 뒤에 직접 다시 확인합니다.
        await refreshStatus()
    }

    /// 서버의 구독 상태를 다시 받아 옵니다. 실패하면 false 입니다.
    ///
    /// 실패해도 **이미 받아 둔 값은 지우지 않습니다.** 지우면 구독자가 잠깐
    /// 미구독으로 보입니다. 부르는 쪽에서 false 를 보고 판단하면 됩니다.
    private func refreshServerMembership() async -> Bool {
        do {
            let data = try await GetUserInfoUseCase().execute()
            applyServerMembership(from: data.membership)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 무료 체험 차단 서명

    /// 이 구매에 체험 차단 서명이 필요한지.
    ///
    /// 네 경우 중 **한 경우에만** 필요합니다 — Apple 은 체험을 줄 참인데 위시보드
    /// 계정은 이미 썼을 때입니다.
    ///
    /// | 앱마켓(Apple 계정) | 서버(위시보드 계정) | 서명 |
    /// |---|---|---|
    /// | 자격 없음 | 이력 없음 | 필요 없음 — Apple 이 어차피 안 줌 |
    /// | 자격 없음 | 이력 있음 | 필요 없음 — Apple 이 어차피 안 줌 |
    /// | 자격 있음 | 이력 없음 | 필요 없음 — 줘도 되는 사람 |
    /// | **자격 있음** | **이력 있음** | **필요** |
    ///
    /// 값이 싼 검사부터 둡니다. 대부분의 새 사용자는 '자격 있음 + 이력 없음' 이라
    /// 서명 API 를 아예 부르지 않게 됩니다.
    private func needsTrialBlockingSignature(for plan: SubscriptionPlan) -> Bool {
        // 체험이 안 달린 상품이면 막을 것도 없습니다. (지금은 월간·연간 모두 달려 있습니다)
        guard trialDays(for: plan) != nil else { return false }
        // Apple 이 이미 '안 준다'고 한 사람에게 또 막아 달라고 할 이유가 없습니다.
        guard isEligibleForTrial else { return false }
        return serverTrialInfo?.hasUsedFreeTrial == true
    }

    /// 체험을 막는 서명을 서버에서 받아 옵니다. 받지 못하면 nil 입니다.
    ///
    /// 이 값은 **한 번의 구매에만** 씁니다. 저장하지 않고 구매할 때마다 새로 받습니다.
    private func trialBlockingSignature(for product: Product) async -> String? {
        do {
            // 앱 자체의 구매 기록입니다. 인앱 결제를 한 적이 없어도 값이 있습니다.
            // `/verify` 에 보내는 거래 번호와는 다른 값입니다.
            let appTransactionID = try await AppTransaction.shared.payloadValue.appTransactionID

            let response = try await GetAppleTrialSignatureUseCase()
                .execute(productId: product.id, appTransactionId: appTransactionID)

            // 서버가 '체험을 쓴 적 없는 계정' 이라고 보면 nil 을 줍니다. 그런데 여기까지
            // 왔다는 건 앱이 '이력 있음' 으로 알고 있다는 뜻이라, 양쪽 판단이 어긋난
            // 경우입니다. 서버가 1순위이므로 그대로 두고 Apple 에게 맡깁니다.
            return response.signature
        } catch {
            return nil
        }
    }

    private func verifyWithServer(transactionID: UInt64) async -> VerifyOutcome {
        do {
            // 거래 번호는 **문자열**로 보냅니다. 64비트라 숫자로 보내면 자리가 깎일 수 있습니다.
            let membership = try await VerifyMembershipUseCase()
                .execute(request: .apple(transactionId: String(transactionID)))

            // 200 의 data 가 곧 membership 입니다. `/user` 를 한 번 더 부를 필요가 없습니다.
            applyServerMembership(from: membership)
            return .verified
        } catch {
            // 응답 자체가 없으면(네트워크 끊김) 상태 코드가 없어 0 으로 떨어지고,
            // 아래 default 를 타서 '다시 보내면 되는 경우' 가 됩니다.
            switch error.httpStatusCode ?? 0 {
            case 400, 401:
                // 확인할 수 없는 구매, 값 누락, 토큰 문제. 다시 보내도 같습니다.
                // 이쪽 문구는 사용자에게 보여 줄 말이 아니라 그대로 넘기지 않습니다.
                return .rejected(isConflict: false, message: nil)
            case 409:
                // 두 가지가 같은 409 로 옵니다.
                //   가. 다른 계정에서 이용 중인 구독
                //   나. 다른 요청이 같은 데이터를 수정 중 — 잠시 후 다시 보내면 되는 경우
                // 상태 코드만으로는 둘을 못 가릅니다. 스펙대로 즉시 재시도는 하지 않습니다.
                // 나. 였다면 거래를 끝내지 않았으니 다음 실행 때 다시 올라갑니다.
                //
                // 둘을 코드로는 못 가르지만 서버가 각각 다른 문구를 주므로,
                // 그대로 띄우면 사용자에게는 맞는 말이 보입니다.
                return .rejected(isConflict: true, message: error.apiError?.message)
            default:
                // 네트워크 끊김, 500·502·503, 그 밖의 응답. 잠시 후 다시 보내면 됩니다.
                return .retryable
            }
        }
    }

    /// 앱을 켤 때, 서버에 아직 못 알린 거래를 다시 보냅니다.
    ///
    /// `finish()` 를 안 부른 거래는 여기에 남아 있습니다. 결제 직후 통신이 끊겼거나
    /// 서버가 잠깐 죽었던 경우가 여기로 들어옵니다.
    private func resendUnfinishedTransactions() async {
        for await verification in Transaction.unfinished {
            guard case .verified(let transaction) = verification else { continue }
            guard SubscriptionProduct.all.contains(transaction.productID) else { continue }
            if case .verified = await verifyWithServer(transactionID: transaction.id) {
                await transaction.finish()
            }
        }
    }

    // MARK: - 화면에 쓰는 문구

    /// 스토어가 내려준 가격 문자열. 통화 기호와 자리 구분이 그 나라 형식으로 들어 있습니다.
    func priceText(for plan: SubscriptionPlan) -> String? {
        products[plan]?.displayPrice
    }

    /// 연간을 12개월로 나눈 금액. "월 1,584원" 의 앞부분입니다.
    ///
    /// 직접 숫자를 만들지 않고 상품의 형식을 그대로 빌려 써야, 해외 스토어에서도
    /// 통화 기호와 소수점 자리가 어긋나지 않습니다.
    func monthlyEquivalentText() -> String? {
        guard let yearly = products[.yearly] else { return nil }
        let perMonth = yearly.price / 12
        return perMonth.formatted(yearly.priceFormatStyle)
    }

    /// 상품을 아직 못 받았을 때 '약 N% 할인' 에 쓰는 기본값.
    ///
    /// 국내 가격(연 19,000원 / 월 1,900원) 기준입니다. 딱지는 항상 떠야 해서 두는 값이고,
    /// 상품이 들어오면 그 스토어프론트의 실제 가격으로 계산한 값으로 바뀝니다.
    static let defaultYearlyDiscountPercent = 17

    /// 연간이 월간 12개월보다 몇 % 싼지. 두 상품이 다 있어야 계산됩니다.
    func yearlyDiscountPercent() -> Int? {
        guard let yearly = products[.yearly],
              let monthly = products[.monthly] else { return nil }

        let twelveMonths = monthly.price * 12
        guard twelveMonths > 0, yearly.price < twelveMonths else { return nil }

        let ratio = (twelveMonths - yearly.price) / twelveMonths * 100
        return Int(NSDecimalNumber(decimal: ratio).doubleValue.rounded())
    }

    /// 무료 체험 일수. 상품에 체험 혜택이 없으면 nil 입니다.
    func trialDays(for plan: SubscriptionPlan) -> Int? {
        guard let offer = products[plan]?.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }

        let value = offer.period.value
        switch offer.period.unit {
        case .day: return value
        case .week: return value * 7
        case .month: return value * 30
        case .year: return value * 365
        @unknown default: return nil
        }
    }

    /// 체험이 끝나는 날. "12월 26일" 형태입니다.
    func trialEndDateText(for plan: SubscriptionPlan) -> String? {
        guard let days = trialDays(for: plan),
              let endDate = Calendar.current.date(byAdding: .day, value: days, to: Date()) else { return nil }

        let formatter = DateFormatter()
        // 기기 언어가 영어여도 앱 문구는 한국어라 표기를 고정합니다.
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일"
        return formatter.string(from: endDate)
    }
}

// MARK: - 구독 상태

extension SubscriptionStore {

    /// 마이페이지의 딱지와 메뉴 문구를 정하는 상태.
    enum MembershipState: Equatable {

        /// 구독 전. `trialAvailable` 이 true 면 아직 무료 체험을 받을 수 있습니다.
        ///
        /// 서버가 위시보드 계정 기준으로 알려 줘야 하는 값입니다.
        /// App Store 의 `isEligibleForIntroOffer` 는 기기에 로그인된 Apple 계정 기준이라
        /// 쓰지 않습니다.
        case none(trialAvailable: Bool)

        /// 무료 체험 중
        case freeTrial

        /// 유료 구독 중
        case subscribed

        /// 구독 중이거나 체험 중인지.
        var hasPlus: Bool {
            switch self {
            case .none: return false
            case .freeTrial, .subscribed: return true
            }
        }

        /// Plus 를 써 본 적이 있는지. 지금 쓰는 중이거나, 무료 체험을 이미 써 버린 경우입니다.
        ///
        /// 결제·체험을 한 번도 하지 않은 사람에게는 물을 일이 없는 것들을 거를 때 씁니다.
        var hasUsedPlus: Bool {
            self != .none(trialAvailable: true)
        }

        /// 프로필 옆 딱지 문구. 구독 전에는 딱지가 없습니다.
        var badgeText: String? {
            switch self {
            case .none: return nil
            case .freeTrial: return "Plus 체험 중"
            case .subscribed: return "Plus"
            }
        }

        /// 마이페이지 메뉴 문구.
        var menuTitle: String {
            switch self {
            case .none(trialAvailable: true): return "Wish Board Plus 무료 체험하기"
            case .none(trialAvailable: false): return "Wish Board Plus 사용해 보기"
            case .freeTrial, .subscribed: return "Wish Board Plus 혜택"
            }
        }

        // MARK: 저장

        private static let freeTrialKey = "freeTrial"
        private static let subscribedKey = "subscribed"
        private static let trialUsedKey = "noneTrialUsed"

        /// 마지막으로 저장해 둔 값. App Store 응답을 기다리는 동안 씁니다.
        static var stored: MembershipState {
            switch UserManager.plusMembership {
            case freeTrialKey: return .freeTrial
            case subscribedKey: return .subscribed
            case trialUsedKey: return .none(trialAvailable: false)
            default: return .none(trialAvailable: true)
            }
        }

        func store() {
            switch self {
            case .freeTrial: UserManager.plusMembership = Self.freeTrialKey
            case .subscribed: UserManager.plusMembership = Self.subscribedKey
            case .none(trialAvailable: false): UserManager.plusMembership = Self.trialUsedKey
            case .none(trialAvailable: true): UserManager.plusMembership = ""
            }
        }
    }
}

#if DEBUG
// MARK: - 디버그 전용 구독 상태 스위치
//
// 시뮬레이터에서는 결제를 끝까지 할 수 없습니다. 로컬 StoreKit 으로 만든 거래는
// App Store 가 서명한 것이 아니라, 서버의 `/membership/verify` 가 400 으로 돌려보냅니다.
// 그러면 `serverIsPlus` 가 false 로 남아 앱은 계속 미구독으로 보입니다.
//
// 구독 **상태별 화면**만 보고 싶을 때 쓰라고 둔 장치입니다. 서버가 내려줄 법한 응답을
// 그대로 만들어 평소와 같은 `applyServerMembership(from:)` 에 흘려보냅니다. 값을 따로
// 꽂지 않고 같은 길을 태우기 때문에, 파싱·파생 계산이 전부 실제 코드 그대로 돌아갑니다.
//
// `#if DEBUG` 안에 있어 릴리즈 빌드에는 들어가지 않습니다.
extension SubscriptionStore {

    enum DebugMembershipPreset: String, CaseIterable {
        /// 체험도 결제도 해 본 적 없는 사람.
        case noneTrialAvailable
        /// 체험은 써 봤고 지금은 구독하지 않은 사람.
        case noneTrialUsed
        /// 무료 체험 중.
        case freeTrial
        /// 월간 구독 중.
        case subscribedMonthly
        /// 연간 구독 중.
        case subscribedYearly
        /// 안드로이드에서 결제한 구독. iOS 에서는 해지할 수 없습니다.
        case subscribedGoogle
        /// 해지했지만 아직 이용 기간이 남은 상태.
        case cancelledActive
        /// 해지했고 기간도 끝난 상태.
        case cancelledExpired

        var title: String {
            switch self {
            case .noneTrialAvailable: return "미구독 · 체험 전"
            case .noneTrialUsed:      return "미구독 · 체험 써 봄"
            case .freeTrial:          return "무료 체험 중"
            case .subscribedMonthly:  return "구독 중 · 월간"
            case .subscribedYearly:   return "구독 중 · 연간"
            case .subscribedGoogle:   return "구독 중 · 안드로이드 결제"
            case .cancelledActive:    return "해지 · 기간 남음"
            case .cancelledExpired:   return "해지 · 기간 끝남"
            }
        }

        /// 스토어가 "지금 결제하면 체험이 붙는다" 고 답할지.
        ///
        /// 서버의 체험 이력과는 다른 값입니다. 체험을 안 써 본 사람에게만 참입니다.
        var storeTrialEligible: Bool { self == .noneTrialAvailable }

        /// 서버 `/user` 의 `membership` 과 같은 모양으로 만든 가짜 응답.
        fileprivate var membershipJSON: [String: Any] {
            var json: [String: Any] = ["appAccountToken": Self.fixedAppAccountToken]

            switch self {
            case .noneTrialAvailable:
                json["plan"] = "FREE"
                json["freeTrialStatus"] = "NOT_USED"
                json["autoRenew"] = false

            case .noneTrialUsed, .cancelledExpired:
                json["plan"] = "FREE"
                json["freeTrialStatus"] = "USED"
                json["autoRenew"] = false

            case .freeTrial:
                json["plan"] = "PLUS"
                json["freeTrialStatus"] = "IN_PROGRESS"
                json["period"] = "MONTHLY"
                json["store"] = "APPLE"
                json["expiresAt"] = Self.serverDate(daysFromNow: 5)
                json["autoRenew"] = true
                json["nextPaymentAt"] = Self.serverDate(daysFromNow: 5)
                json["nextPaymentPrice"] = 1900
                json["nextPaymentCurrency"] = "KRW"

            case .subscribedMonthly:
                json["plan"] = "PLUS"
                json["freeTrialStatus"] = "USED"
                json["period"] = "MONTHLY"
                json["store"] = "APPLE"
                json["expiresAt"] = Self.serverDate(daysFromNow: 20)
                json["autoRenew"] = true
                json["nextPaymentAt"] = Self.serverDate(daysFromNow: 20)
                json["nextPaymentPrice"] = 1900
                json["nextPaymentCurrency"] = "KRW"

            case .subscribedYearly:
                json["plan"] = "PLUS"
                json["freeTrialStatus"] = "USED"
                json["period"] = "YEARLY"
                json["store"] = "APPLE"
                json["expiresAt"] = Self.serverDate(daysFromNow: 200)
                json["autoRenew"] = true
                json["nextPaymentAt"] = Self.serverDate(daysFromNow: 200)
                json["nextPaymentPrice"] = 19000
                json["nextPaymentCurrency"] = "KRW"

            case .subscribedGoogle:
                json["plan"] = "PLUS"
                json["freeTrialStatus"] = "USED"
                json["period"] = "MONTHLY"
                json["store"] = "GOOGLE"
                json["expiresAt"] = Self.serverDate(daysFromNow: 15)
                json["autoRenew"] = true
                json["nextPaymentAt"] = Self.serverDate(daysFromNow: 15)
                json["nextPaymentPrice"] = 1900
                json["nextPaymentCurrency"] = "KRW"

            case .cancelledActive:
                // 해지했지만 기간이 남은 상태는 PLUS 이면서 autoRenew 가 false 입니다.
                // 이때 다음 결제 관련 값은 서버가 아예 내려주지 않습니다.
                json["plan"] = "PLUS"
                json["freeTrialStatus"] = "USED"
                json["period"] = "MONTHLY"
                json["store"] = "APPLE"
                json["expiresAt"] = Self.serverDate(daysFromNow: 10)
                json["autoRenew"] = false
            }

            return json
        }

        /// 결제를 계정에 묶는 토큰. 프리셋끼리 오갈 때 값이 바뀌지 않도록 고정해 둡니다.
        private static let fixedAppAccountToken = "00000000-0000-4000-8000-000000000001"

        /// 서버가 주는 `"2027-01-07 12:00:00"` (한국 시간) 모양으로 만듭니다.
        private static func serverDate(daysFromNow days: Int) -> String {
            let date = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return formatter.string(from: date)
        }

        /// 가짜 JSON 을 실제 응답 타입으로 디코딩합니다.
        ///
        /// 값을 직접 꽂지 않고 서버가 보낸 것처럼 디코딩해서 넘기는 이유는, 날짜 문자열
        /// 파싱이나 모르는 값 처리까지 실제 경로를 그대로 지나가게 하기 위해서입니다.
        fileprivate func decodedMembership() -> UserInfoResponse.Membership? {
            guard let data = try? JSONSerialization.data(withJSONObject: membershipJSON) else {
                return nil
            }
            return try? JSONDecoder().decode(UserInfoResponse.Membership.self, from: data)
        }
    }

    private static let debugPresetKey = "debug.subscription.membershipPreset"

    fileprivate static var storedDebugPreset: DebugMembershipPreset? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: debugPresetKey) else { return nil }
            return DebugMembershipPreset(rawValue: raw)
        }
        set {
            if let newValue = newValue {
                UserDefaults.standard.set(newValue.rawValue, forKey: debugPresetKey)
            } else {
                UserDefaults.standard.removeObject(forKey: debugPresetKey)
            }
        }
    }

    /// 디버그 화면에 보여 줄 지금 상태 요약.
    ///
    /// `serverAutoRenew` 같은 값이 `private` 이라 화면에서 직접 읽을 수 없어 여기서 만듭니다.
    var debugStateSummary: String {
        let periodText: String
        switch currentPeriod {
        case .monthly: periodText = "월간"
        case .yearly: periodText = "연간"
        case nil: periodText = "-"
        }

        let storeText: String
        switch purchasedStore {
        case .apple: storeText = "APPLE"
        case .google: storeText = "GOOGLE"
        case .other: storeText = "알 수 없음"
        case nil: storeText = "-"
        }

        let rows: [(String, String)] = [
            ("프리셋", debugPreset?.title ?? "끔 (서버 값을 따르는 중)"),
            ("구독 여부", isSubscribed ? "구독 중" : "미구독"),
            ("딱지", membership.badgeText ?? "없음"),
            ("주기", periodText),
            ("만료일", currentExpiresAt.map { Self.displayDate($0) } ?? "-"),
            ("자동 갱신", serverAutoRenew.map { $0 ? "켬" : "끔" } ?? "모름"),
            ("결제 스토어", storeText),
            ("스토어 체험 자격", isEligibleForTrial ? "있음" : "없음"),
        ]
        return rows.map { "\($0.0)  \($0.1)" }.joined(separator: "\n")
    }

    /// 프리셋이 켜져 있을 때, 그 상태의 서버 응답. 꺼져 있으면 nil 입니다.
    ///
    /// `/user` 를 **직접** 부르는 화면이 쓰라고 둡니다. 결제 내역 화면이 그렇습니다.
    /// 그런 화면은 `SubscriptionStore` 를 거치지 않아 프리셋 가드가 걸리지 않고,
    /// 진짜 서버 응답을 그대로 받아 프리셋과 어긋나 버립니다.
    var debugMembershipOverride: UserInfoResponse.Membership? {
        debugPreset?.decodedMembership()
    }

    /// 구독 상태를 골라 둡니다. `nil` 을 주면 평소대로 서버를 따릅니다.
    func applyDebugPreset(_ preset: DebugMembershipPreset?) {
        Self.storedDebugPreset = preset
        debugPreset = preset

        guard let preset = preset else {
            // 꽂아 둔 값을 모두 비우고 서버에 다시 물어봅니다.
            serverIsPlus = nil
            serverTrialInfo = nil
            currentExpiresAt = nil
            currentPeriod = nil
            purchasedStore = nil
            serverAutoRenew = nil
            serverNextPaymentAt = nil
            serverNextPaymentPrice = nil
            serverNextPaymentCurrency = nil
            recomputeSubscribed()

            // 서버 값과 스토어 체험 자격을 모두 원래대로 돌려놓습니다.
            // `isEligibleForTrial` 은 프리셋이 덮어썼기 때문에 여기서 다시 계산해야 합니다.
            _Concurrency.Task {
                await self.refreshTrialEligibility()
                _ = await self.refreshServerMembership()
                await self.refreshStatus()
            }
            return
        }

        isApplyingDebugPreset = true
        defer { isApplyingDebugPreset = false }

        isEligibleForTrial = preset.storeTrialEligible
        applyServerMembership(from: preset.decodedMembership())
    }
}
#endif
