//
//  SubscriptionTestStore.swift
//  WishboardV2
//
//  구독 결제 테스트 화면에서 쓰는 StoreKit 2 래퍼입니다.
//  실제 구독 기능이 들어갈 때는 이 파일을 참고해서 정식 레이어로 옮기면 됩니다.
//

import Foundation
import StoreKit
import UIKit
import Core

/// 테스트 대상 구독 상품 ID. iOS · Android 가 같은 ID 를 씁니다.
///
/// App Store Connect 에 등록된 ID 와 한 글자라도 다르면 상품이 내려오지 않습니다.
enum SubscriptionProduct {
    /// 월간 1,900원
    static let monthly = "wishboard.membership.plus.monthly"
    /// 연간 19,000원
    static let yearly = "wishboard.membership.plus.yearly"
    static let all: [String] = [monthly, yearly]
}

/// StoreKit 2 호출을 한곳에 모아 둔 테스트용 스토어.
final class SubscriptionTestStore {

    static let shared = SubscriptionTestStore()

    /// 거래 하나와 그 원문 토큰을 함께 들고 다니는 묶음.
    struct Entitlement {
        let transaction: Transaction
        let jws: String
        let isVerified: Bool

        init(_ verification: VerificationResult<Transaction>) {
            self.transaction = verification.unsafePayloadValue
            self.jws = verification.jwsRepresentation
            self.isVerified = SubscriptionTestFormatter.isVerified(verification)
        }
    }

    /// 마지막으로 불러온 상품. 구매는 이 객체가 있어야 가능합니다.
    private(set) var products: [Product] = []

    private init() {}

    // MARK: - 상품 조회

    /// App Store 에서 구독 상품 정보를 받아옵니다.
    ///
    /// 빈 배열이 돌아오면 상품 ID 오타, 계약 미체결, 번들 ID 불일치 중 하나입니다.
    func loadProducts() async throws -> [Product] {
        let fetched = try await Product.products(for: SubscriptionProduct.all)
        self.products = fetched
        return fetched
    }

    func product(for id: String) -> Product? {
        products.first { $0.id == id }
    }

    /// 상품이 0개로 나올 때 원인을 좁히기 위한 정보.
    ///
    /// 번들 ID 가 App Store Connect 의 앱과 다르면 상품은 절대 내려오지 않습니다.
    /// 스토어프론트가 비어 있으면 스토어 계정에 로그인되지 않은 상태입니다.
    struct Diagnostics {
        let bundleId: String
        let appVersion: String
        let canMakePayments: Bool
        let storefront: String
        /// 앱 영수증에 적힌 번들 ID 와 환경. 위의 번들 ID 와 다르면 설치 경로가 꼬인 것입니다.
        let appReceipt: String
        /// 상품 ID 하나씩 따로 조회한 결과. 어떤 ID 가 없는지 알 수 있습니다.
        let perProduct: [(id: String, found: Bool, error: String?)]
    }

    func diagnostics() async -> Diagnostics {
        var perProduct: [(id: String, found: Bool, error: String?)] = []
        for id in SubscriptionProduct.all {
            do {
                let found = try await Product.products(for: [id])
                perProduct.append((id, !found.isEmpty, nil))
            } catch {
                perProduct.append((id, false, error.localizedDescription))
            }
        }

        let storefront = await Storefront.current
        return Diagnostics(
            bundleId: Bundle.main.bundleIdentifier ?? "(없음)",
            appVersion: "\(Bundle.appVersion) (\(Bundle.appBuildVersion))",
            canMakePayments: AppStore.canMakePayments,
            storefront: storefront.map { "\($0.countryCode) (\($0.id))" } ?? "(없음 — 스토어 미로그인)",
            appReceipt: await appReceiptSummary(),
            perProduct: perProduct
        )
    }

    /// 앱이 어떤 경로로 설치됐는지. TestFlight 면 Sandbox 로 나옵니다.
    ///
    /// 여기의 번들 ID 가 위의 번들 ID 와 다르거나 조회가 실패하면,
    /// 이 앱이 App Store Connect 의 그 앱으로 설치된 것이 아닙니다.
    private func appReceiptSummary() async -> String {
        do {
            let value = try await AppTransaction.shared.payloadValue
            return "\(value.bundleID) · \(SubscriptionTestFormatter.describe(value.environment))"
        } catch {
            return "조회 실패 — \(error.localizedDescription)"
        }
    }

    // MARK: - 구매

    enum PurchaseOutcome {
        /// 결제 성공. JWS 원문과 거래 정보가 함께 옵니다.
        case success(jws: String, transaction: Transaction, isVerified: Bool)
        /// 유저가 결제 시트를 닫음
        case cancelled
        /// 구입 요청(Ask to Buy) 승인 대기 등. 나중에 `Transaction.updates` 로 들어옵니다.
        case pending
        case unknown
    }

    /// 구독을 구매합니다.
    ///
    /// `appAccountToken` 은 애플 거래와 우리 서비스 유저를 잇는 값입니다.
    /// 서버는 JWS 안의 이 값을 읽어 어떤 유저의 결제인지 알 수 있습니다.
    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        var options: Set<Product.PurchaseOption> = []
        if let token = Self.appAccountToken() {
            options.insert(.appAccountToken(token))
        }

        let result = try await product.purchase(options: options)

        switch result {
        case .success(let verification):
            // 기기 검증이 실패해도 JWS 자체는 서버로 보내 볼 수 있게 그대로 넘겨 줍니다.
            return .success(jws: verification.jwsRepresentation,
                            transaction: verification.unsafePayloadValue,
                            isVerified: SubscriptionTestFormatter.isVerified(verification))
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .unknown
        }
    }

    /// 우리 유저 ID 로부터 항상 같은 UUID 를 만듭니다.
    ///
    /// 앞 8바이트는 고정 문자열 "wishboa" + 0x00, 뒤 8바이트는 유저 ID 를 빅엔디언으로 담습니다.
    /// 서버도 같은 규칙으로 계산하면 JWS 의 appAccountToken 과 대조할 수 있습니다.
    static func appAccountToken() -> UUID? {
        guard let userId = UserManager.userId, userId >= 0 else { return nil }
        var bytes = [UInt8]("wishboa".utf8)
        bytes.append(0x00)
        let value = UInt64(userId)
        for shift in stride(from: 56, through: 0, by: -8) {
            bytes.append(UInt8((value >> UInt64(shift)) & 0xFF))
        }
        guard bytes.count == 16 else { return nil }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3],
                           bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: - 권한 / 거래 내역

    /// 지금 유효한 구독 권한. 서버 없이 앱만으로 "구독 중인가" 를 판단하는 값입니다.
    func currentEntitlements() async -> [Entitlement] {
        var result: [Entitlement] = []
        for await verification in Transaction.currentEntitlements {
            result.append(Entitlement(verification))
        }
        return result
    }

    /// 만료·환불된 것까지 포함한 전체 거래 내역.
    func allTransactions() async -> [Transaction] {
        var result: [Transaction] = []
        for await verification in Transaction.all {
            result.append(verification.unsafePayloadValue)
        }
        return result
    }

    /// 해당 상품의 가장 최근 거래. 만료된 구독도 잡힙니다.
    func latestTransaction(for productId: String) async -> Entitlement? {
        guard let verification = await Transaction.latest(for: productId) else { return nil }
        return Entitlement(verification)
    }

    /// 거래를 완료 처리합니다.
    ///
    /// 호출하지 않으면 앱을 켤 때마다 `Transaction.updates` 로 같은 거래가 계속 돌아옵니다.
    /// 서버 저장이 끝난 뒤에 불러야 합니다.
    func finish(_ transaction: Transaction) async {
        await transaction.finish()
    }

    // MARK: - 구독 상태

    /// 구독 그룹 단위의 상태. 자동 갱신 여부, 유예 기간 등이 여기 들어 있습니다.
    func subscriptionStatuses(for product: Product) async throws -> [Product.SubscriptionInfo.Status] {
        guard let subscription = product.subscription else { return [] }
        return try await subscription.status
    }

    /// 첫 구독 할인(무료 체험 등) 대상인지.
    func isEligibleForIntroOffer(_ product: Product) async -> Bool? {
        guard let subscription = product.subscription else { return nil }
        return await subscription.isEligibleForIntroOffer
    }

    // MARK: - 복원 / 관리 / 환불

    /// App Store 와 거래 내역을 다시 맞춥니다. 암호 입력을 요구할 수 있습니다.
    func sync() async throws {
        try await AppStore.sync()
    }

    /// 애플이 제공하는 구독 관리 시트. 해지는 여기서 이뤄집니다.
    @MainActor
    func showManageSubscriptions(in scene: UIWindowScene) async throws {
        try await AppStore.showManageSubscriptions(in: scene)
    }

    /// 환불 요청 시트.
    @MainActor
    func requestRefund(for transaction: Transaction, in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus {
        try await transaction.beginRefundRequest(in: scene)
    }

    // MARK: - 앱 영수증

    /// 앱 자체의 구매 정보(AppTransaction). 구독과는 별개로 서버가 참고할 수 있습니다.
    func appTransaction() async throws -> (appTransaction: AppTransaction, jws: String) {
        let result = try await AppTransaction.shared
        let value = try result.payloadValue
        return (value, result.jwsRepresentation)
    }

    // MARK: - 자동 갱신 감시

    /// 자동 갱신·환불·구입 요청 승인이 일어나면 애플이 여기로 거래를 밀어 넣습니다.
    ///
    /// 샌드박스에서 1개월 상품은 5분마다 갱신되므로, 이 스트림만 보고 있으면
    /// 서버 웹훅(`DID_RENEW`)이 제때 오는지 대조할 수 있습니다.
    func startListeningForUpdates(_ handler: @escaping (Transaction, String, Bool) -> Void) -> Task<Void, Never> {
        Task.detached {
            for await verification in Transaction.updates {
                handler(verification.unsafePayloadValue,
                        verification.jwsRepresentation,
                        SubscriptionTestFormatter.isVerified(verification))
            }
        }
    }
}
