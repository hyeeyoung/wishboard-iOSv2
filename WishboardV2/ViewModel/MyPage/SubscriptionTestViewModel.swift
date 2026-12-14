//
//  SubscriptionTestViewModel.swift
//  WishboardV2
//
//  구독 결제 테스트 화면의 동작을 모아 둔 뷰모델입니다.
//

import Foundation
import Combine
import StoreKit
import UIKit
import Core

final class SubscriptionTestViewModel {

    // MARK: - Output

    @Published private(set) var logText: String = ""
    @Published private(set) var summary: String = "상품을 먼저 불러와 주세요."
    @Published private(set) var isBusy: Bool = false

    /// 가장 최근 결제/조회에서 얻은 JWS. 서버 전송과 복사에 씁니다.
    private(set) var lastJWS: String?
    private(set) var lastTransaction: Transaction?

    private var updatesTask: Task<Void, Never>?
    private let store = SubscriptionTestStore.shared

    // MARK: - Life cycle

    init() {
        appendSectionBreak()
        log("구독 결제 테스트 화면입니다.")
        log("상품 ID: \(SubscriptionProduct.plus)")
        log("서버: \(SubscriptionTestServer.baseURL)")
        if let token = SubscriptionTestStore.appAccountToken() {
            log("appAccountToken: \(token.uuidString) (userId \(UserManager.userId ?? -1))")
        } else {
            log("appAccountToken: 없음 (userId 미확보)")
        }
        startListeningForUpdates()
    }

    deinit {
        updatesTask?.cancel()
    }

    /// 자동 갱신·환불이 발생하면 애플이 거래를 밀어 넣습니다.
    /// 샌드박스에서 1개월 상품은 약 5분마다 갱신되므로 여기에 계속 찍힙니다.
    private func startListeningForUpdates() {
        updatesTask = store.startListeningForUpdates { [weak self] transaction, jws, isVerified in
            guard let self = self else { return }
            Task { @MainActor in
                self.lastJWS = jws
                self.lastTransaction = transaction
                self.appendSectionBreak()
                self.log("🔔 Transaction.updates 수신 (자동 갱신 또는 환불)")
                self.log(SubscriptionTestFormatter.describe(transaction, isVerified: isVerified))
                self.log("→ '토큰 서버 전송' 을 눌러 이 거래를 서버에 반영할 수 있습니다.")
            }
        }
    }

    // MARK: - 1. 상품 조회

    func loadProducts() {
        run("구독 상품 정보 불러오기") {
            let products = try await self.store.loadProducts()
            guard !products.isEmpty else {
                self.log("❌ 상품이 0개입니다.")
                self.log("""
                    확인할 것:
                    1) App Store Connect 의 상품 ID 가 '\(SubscriptionProduct.plus)' 와 정확히 같은지
                    2) 구독 상품 상태가 '제출 준비' 이상인지 (메타데이터·가격 전부 입력)
                    3) 유료 앱 계약(Paid Apps Agreement) 체결 및 세금/은행 정보 입력 여부
                    4) 앱 번들 ID 가 상품이 속한 앱과 같은지
                    5) Xcode 실행이라면 Scheme → Run → Options → StoreKit Configuration 설정
                    """)
                await self.updateSummary()
                return
            }
            for product in products {
                self.log(SubscriptionTestFormatter.describe(product))
                if let eligible = await self.store.isEligibleForIntroOffer(product) {
                    self.log("첫 구독 할인 대상 : \(eligible ? "예" : "아니오")")
                }
            }
            self.log("✅ 상품 \(products.count)개 확인")
            await self.updateSummary()
        }
    }

    // MARK: - 2. 구매

    func purchase() {
        run("구독 구매") {
            guard let product = self.store.product(for: SubscriptionProduct.plus) else {
                self.log("❌ 상품 정보가 없습니다. '구독 상품 정보 불러오기' 를 먼저 눌러 주세요.")
                return
            }
            let outcome = try await self.store.purchase(product)
            switch outcome {
            case .success(let jws, let transaction, let isVerified):
                self.lastJWS = jws
                self.lastTransaction = transaction
                self.log("✅ 결제 완료")
                self.log(SubscriptionTestFormatter.describe(transaction, isVerified: isVerified))
                self.log("[JWS] \(SubscriptionTestFormatter.shorten(jws))")
                if transaction.environment == .xcode {
                    self.log("""
                        ⚠️ Xcode 로컬(.storekit) 환경입니다.
                        애플 서버를 거치지 않아 서버로 웹훅이 가지 않고,
                        이 JWS 는 애플 라이브러리 검증을 통과하지 못합니다.
                        서버 연동 테스트는 TestFlight 또는 샌드박스 계정으로 해 주세요.
                        """)
                }
                self.log("→ 다음 단계: '토큰 서버 전송'")
            case .cancelled:
                self.log("유저가 결제 시트를 닫았습니다.")
            case .pending:
                self.log("승인 대기 상태입니다. (가족 공유의 '구입 요청' 등)")
                self.log("승인되면 Transaction.updates 로 들어옵니다.")
            case .unknown:
                self.log("알 수 없는 결과입니다.")
            }
            await self.updateSummary()
        }
    }

    // MARK: - 3. 토큰 서버 전송

    func sendTokenToServer() {
        run("토큰 서버 전송") {
            guard let jws = self.lastJWS, let transaction = self.lastTransaction else {
                self.log("❌ 보낼 토큰이 없습니다. 구매하거나 '현재 구독 권한(로컬)' 을 먼저 조회해 주세요.")
                return
            }
            let response = try await SubscriptionTestServer.verify(
                jws: jws,
                transactionId: transaction.id,
                originalTransactionId: transaction.originalID,
                productId: transaction.productID,
                environment: transaction.environment.rawValue
            )
            self.log(response.logText)
            self.log(response.isSuccess ? "✅ 서버 전송 성공" : "❌ 서버가 \(response.statusCode) 로 응답했습니다.")
        }
    }

    // MARK: - 4. 서버 구독 상태 조회

    func fetchServerStatus() {
        run("서버 구독 상태 조회") {
            let response = try await SubscriptionTestServer.status()
            self.log(response.logText)
        }
    }

    // MARK: - 5. 구매 복원

    func restorePurchases() {
        run("구매 복원") {
            self.log("AppStore.sync() 호출 — 암호 입력을 요구할 수 있습니다.")
            try await self.store.sync()
            self.log("동기화 완료. 권한을 다시 확인합니다.")
            await self.logCurrentEntitlements()
            await self.updateSummary()
        }
    }

    // MARK: - 6. 현재 구독 권한 (로컬)

    func checkCurrentEntitlements() {
        run("현재 구독 권한 (로컬)") {
            await self.logCurrentEntitlements()
            await self.updateSummary()
        }
    }

    private func logCurrentEntitlements() async {
        let entitlements = await store.currentEntitlements()
        guard !entitlements.isEmpty else {
            log("유효한 구독 권한이 없습니다. (미구독 또는 만료)")
            return
        }
        for entitlement in entitlements {
            log(SubscriptionTestFormatter.describe(entitlement.transaction, isVerified: entitlement.isVerified))
            log("[JWS] \(SubscriptionTestFormatter.shorten(entitlement.jws))")
        }
        // 서버로 바로 보낼 수 있도록 가장 최근 것을 기억해 둡니다.
        if let latest = entitlements.last {
            lastJWS = latest.jws
            lastTransaction = latest.transaction
        }
        log("✅ 권한 \(entitlements.count)건")
    }

    // MARK: - 7. 구독 상태 상세 (로컬)

    func checkSubscriptionStatus() {
        run("구독 상태 상세 (자동 갱신·유예 기간)") {
            guard let product = self.store.product(for: SubscriptionProduct.plus) else {
                self.log("❌ 상품 정보가 없습니다. '구독 상품 정보 불러오기' 를 먼저 눌러 주세요.")
                return
            }
            let statuses = try await self.store.subscriptionStatuses(for: product)
            guard !statuses.isEmpty else {
                self.log("구독 이력이 없습니다.")
                return
            }
            for (index, status) in statuses.enumerated() {
                self.log("--- 상태 \(index + 1)/\(statuses.count) ---")
                self.log(SubscriptionTestFormatter.describe(status))
            }
        }
    }

    // MARK: - 8. 최신 거래 / 9. 전체 거래 내역

    func checkLatestTransaction() {
        run("최신 거래 조회") {
            guard let latest = await self.store.latestTransaction(for: SubscriptionProduct.plus) else {
                self.log("이 상품의 거래 이력이 없습니다.")
                return
            }
            self.lastJWS = latest.jws
            self.lastTransaction = latest.transaction
            self.log(SubscriptionTestFormatter.describe(latest.transaction, isVerified: latest.isVerified))
            self.log("[JWS] \(SubscriptionTestFormatter.shorten(latest.jws))")
        }
    }

    func checkAllTransactions() {
        run("전체 거래 내역") {
            let transactions = await self.store.allTransactions()
            guard !transactions.isEmpty else {
                self.log("거래 내역이 없습니다.")
                return
            }
            for (index, transaction) in transactions.enumerated() {
                self.log("--- \(index + 1)/\(transactions.count) ---")
                self.log(SubscriptionTestFormatter.describe(transaction))
            }
        }
    }

    // MARK: - 10. 앱 영수증

    func checkAppTransaction() {
        run("앱 영수증 (AppTransaction)") {
            let result = try await self.store.appTransaction()
            self.log(SubscriptionTestFormatter.describe(result.appTransaction))
            self.log("[JWS] \(SubscriptionTestFormatter.shorten(result.jws))")
        }
    }

    // MARK: - 11. 구독 관리 (해지)

    func openManageSubscriptions(in scene: UIWindowScene) {
        run("구독 관리 시트 (해지)") {
            try await self.store.showManageSubscriptions(in: scene)
            self.log("시트를 닫았습니다. 해지했다면 '구독 상태 상세' 에서 '자동 갱신 예정: 아니오' 로 바뀝니다.")
            self.log("※ 해지해도 남은 기간까지는 '구독 중' 으로 유지됩니다. 즉시 해지가 아닙니다.")
        }
    }

    // MARK: - 12. 환불 요청

    func requestRefund(in scene: UIWindowScene) {
        run("환불 요청") {
            guard let transaction = self.lastTransaction else {
                self.log("❌ 환불할 거래가 없습니다. 구매하거나 '최신 거래 조회' 를 먼저 눌러 주세요.")
                return
            }
            let status = try await self.store.requestRefund(for: transaction, in: scene)
            switch status {
            case .success:
                self.log("환불 요청을 접수했습니다. 애플 심사 후 결과가 나옵니다.")
            case .userCancelled:
                self.log("유저가 환불 시트를 닫았습니다.")
            @unknown default:
                self.log("알 수 없는 결과입니다.")
            }
        }
    }

    // MARK: - 13. 거래 완료 처리

    func finishLastTransaction() {
        run("거래 완료 처리 (finish)") {
            guard let transaction = self.lastTransaction else {
                self.log("❌ 완료 처리할 거래가 없습니다.")
                return
            }
            await self.store.finish(transaction)
            self.log("transaction \(transaction.id) 를 완료 처리했습니다.")
            self.log("※ 서버 저장이 끝난 뒤에만 호출해야 합니다. 호출 전에는 앱 실행마다 같은 거래가 다시 들어옵니다.")
        }
    }

    // MARK: - 14. JWS 보조 기능

    func copyJWS() -> Bool {
        guard let jws = lastJWS else {
            log("❌ 복사할 JWS 가 없습니다.")
            return false
        }
        UIPasteboard.general.string = jws
        log("JWS 를 클립보드에 복사했습니다. (\(jws.count)자)")
        return true
    }

    func decodeJWS() {
        guard let jws = lastJWS else {
            log("❌ 디코드할 JWS 가 없습니다.")
            return
        }
        appendSectionBreak()
        log("[JWS 디코드] 서명 검증 없이 내용만 펼쳐 봅니다.")
        log(SubscriptionTestFormatter.decodeJWSPayload(jws))
    }

    func copyLog() {
        UIPasteboard.general.string = logText
        log("로그 전체를 클립보드에 복사했습니다.")
    }

    func clearLog() {
        logText = ""
        log("로그를 지웠습니다.")
    }

    // MARK: - 서버 설정

    func updateServerSettings(verifyPath: String, statusPath: String, apiVersion: Int) {
        SubscriptionTestServer.verifyPath = verifyPath
        SubscriptionTestServer.statusPath = statusPath
        SubscriptionTestServer.apiVersion = apiVersion
        appendSectionBreak()
        log("서버 설정을 저장했습니다.")
        log("base   : \(SubscriptionTestServer.baseURL)")
        log("verify : POST \(SubscriptionTestServer.verifyPath)")
        log("status : GET  \(SubscriptionTestServer.statusPath)")
    }

    // MARK: - 공통

    /// 모든 버튼이 거치는 실행기. 제목·소요 시간·에러를 일관되게 찍습니다.
    private func run(_ title: String, _ body: @escaping () async throws -> Void) {
        Task { @MainActor in
            self.isBusy = true
            self.appendSectionBreak()
            self.log("▶ \(title)")
            let startedAt = Date()
            do {
                try await body()
            } catch {
                self.log("❌ 실패: \(error.localizedDescription)")
                self.log("(\(String(describing: error)))")
            }
            let elapsed = Date().timeIntervalSince(startedAt)
            self.log("⏱ \(String(format: "%.2f", elapsed))초")
            self.isBusy = false
        }
    }

    @MainActor
    private func updateSummary() async {
        var parts: [String] = []
        parts.append("상품 \(store.products.count)개")

        let entitlements = await store.currentEntitlements()
        if let active = entitlements.first(where: { $0.transaction.productID == SubscriptionProduct.plus }) {
            parts.append("구독 중")
            parts.append("만료 \(SubscriptionTestFormatter.string(active.transaction.expirationDate))")
            parts.append(SubscriptionTestFormatter.describe(active.transaction.environment))
        } else {
            parts.append("미구독")
        }
        summary = parts.joined(separator: " · ")
    }

    private func log(_ message: String) {
        let stamp = SubscriptionTestFormatter.dateFormatter.string(from: Date())
        let line = "[\(stamp)] \(message)"
        if Thread.isMainThread {
            logText += (logText.isEmpty ? "" : "\n") + line
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.logText += (self.logText.isEmpty ? "" : "\n") + line
            }
        }
    }

    private func appendSectionBreak() {
        guard !logText.isEmpty else { return }
        if Thread.isMainThread {
            logText += "\n" + String(repeating: "─", count: 32)
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.logText += "\n" + String(repeating: "─", count: 32)
            }
        }
    }
}
