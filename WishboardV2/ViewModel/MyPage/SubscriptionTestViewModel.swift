//
//  SubscriptionTestViewModel.swift
//  WishboardV2
//
//  구독 결제 테스트 화면의 동작을 모아 둔 뷰모델입니다. 서버 v2.25.1 스펙 기준.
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

    /// 가장 최근 결제/조회에서 얻은 거래. 서버 전송과 완료 처리에 씁니다.
    private(set) var lastJWS: String?
    private(set) var lastTransaction: Transaction?

    /// 서버가 마지막으로 알려 준 구독 등급.
    private var serverMembership: SubscriptionTestServer.Membership?

    private var updatesTask: Task<Void, Never>?
    private let store = SubscriptionTestStore.shared

    // MARK: - Life cycle

    init() {
        log("구독 결제 테스트 화면입니다.")
        log("상품: \(SubscriptionProduct.monthly) / \(SubscriptionProduct.yearly)")
        log("서버: \(SubscriptionTestServer.baseURL)")
        log("verify: POST \(SubscriptionTestServer.verifyPath)  ·  상태: GET \(SubscriptionTestServer.statusPath)")
        startListeningForUpdates()
    }

    deinit {
        updatesTask?.cancel()
    }

    /// 자동 갱신·환불이 발생하면 애플이 거래를 밀어 넣습니다.
    ///
    /// 샌드박스에서 월간 상품은 약 5분마다 갱신되므로 여기에 계속 찍힙니다.
    /// 갱신·해지·환불은 스토어가 서버로 직접 알려 주므로 앱이 verify 를 다시 부를 필요는 없습니다.
    private func startListeningForUpdates() {
        updatesTask = store.startListeningForUpdates { [weak self] transaction, jws, isVerified in
            guard let self = self else { return }
            Task { @MainActor in
                self.lastJWS = jws
                self.lastTransaction = transaction
                self.appendSectionBreak()
                self.log("🔔 Transaction.updates 수신 (자동 갱신 또는 환불)")
                self.log(SubscriptionTestFormatter.describe(transaction, isVerified: isVerified))
                self.log("""
                    서버 웹훅으로도 같은 사건이 전달됩니다. '서버 구독 상태 조회' 로 대조해 보세요.
                    이 거래도 완료 처리가 필요합니다. 쌓이면 다음 구매가 새 결제 대신 이 거래를 돌려줍니다.
                    """)
            }
        }
    }

    // MARK: - 1. 상품 조회

    func loadProducts() {
        run("구독 상품 정보 불러오기") {
            let products = try await self.store.loadProducts()
            guard !products.isEmpty else {
                self.log("❌ 상품이 0개입니다.")
                await self.logDiagnostics()
                self.log("""
                    확인할 것:
                    1) App Store Connect 상품 ID 가 위 목록과 정확히 같은지
                    2) 각 상품이 '제출 준비 완료' 인지 ('메타데이터 누락' 이면 안 내려옵니다)
                    3) 상품과 구독 그룹에 현지화·가격을 모두 입력했는지
                    4) 유료 앱 계약이 '활성' 상태인지 (세금·은행 정보 포함)
                    5) 방금 만든 상품이면 전파에 수십 분이 걸릴 수 있습니다
                    6) Xcode 실행이라면 Scheme → Run → Options → StoreKit Configuration 설정
                    """)
                await self.updateSummary()
                return
            }
            for product in products {
                self.log(SubscriptionTestFormatter.describe(product))
                if let eligible = await self.store.isEligibleForIntroOffer(product) {
                    self.log("첫 구독 할인 대상 : \(eligible ? "예" : "아니오")")
                }
                self.log("")
            }
            self.log("✅ 상품 \(products.count)개 확인")
            await self.updateSummary()
        }
    }

    /// 상품이 0개일 때 원인을 좁히는 정보를 찍습니다.
    private func logDiagnostics() async {
        let info = await store.diagnostics()
        log("""
            --- 진단 ---
            번들 ID        : \(info.bundleId)
            앱 버전         : \(info.appVersion)
            결제 가능       : \(info.canMakePayments ? "예" : "아니오")
            스토어프론트    : \(info.storefront)
            앱 영수증       : \(info.appReceipt)
            """)
        for entry in info.perProduct {
            if let error = entry.error {
                log("\(entry.id) : 조회 실패 — \(error)")
            } else {
                log("\(entry.id) : \(entry.found ? "있음" : "없음")")
            }
        }
        log("""
            읽는 법:
            · 번들 ID 가 App Store Connect 의 앱과 다르면 상품은 내려오지 않습니다.
            · 앱 영수증의 번들 ID 가 위와 다르면 설치 경로가 다른 앱입니다.
            · 스토어프론트가 비어 있으면 기기가 스토어에 로그인되지 않은 상태입니다.
            """)
    }

    // MARK: - 2. 구매

    func purchase(productId: String) {
        run("구독 구매 — \(productId)") {
            guard let product = self.store.product(for: productId) else {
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
                if transaction.environment == .xcode {
                    self.log("""
                        ⚠️ Xcode 로컬(.storekit) 결제입니다.
                        애플 서버에 기록이 없어서 서버 verify 는 반드시 400 이 납니다.
                        서버 연동 테스트는 샌드박스 계정 또는 TestFlight 로 해 주세요.
                        """)
                }
                self.log("→ 다음 단계: '구매 확인' (transactionId \(transaction.id))")
                self.log("""
                    ※ 이미 다른 요금제를 구독 중이었다면 스토어가 '변경' 으로 처리합니다.
                    상위(월→연)로 바꾸면 즉시 적용되고 새 거래가 생기므로 그 거래로 verify 를 부르면 됩니다.
                    하위(연→월)로 바꾸면 다음 갱신일에 적용되고, 이때는 verify 를 다시 부르지 않아도 됩니다.
                    """)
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

    // MARK: - 3. 구매 확인 (verify)

    func sendTokenToServer() {
        run("구매 확인 — POST \(SubscriptionTestServer.verifyPath)") {
            guard let transaction = self.lastTransaction else {
                self.log("❌ 보낼 거래가 없습니다. 구매하거나 '현재 구독 권한(로컬)' 을 먼저 조회해 주세요.")
                return
            }
            let response = try await SubscriptionTestServer.verify(transactionId: transaction.id)
            self.log(response.logText)

            if response.isSuccess {
                self.serverMembership = response.membership
                if let membership = response.membership, !membership.isPaid {
                    // 200 인데 FREE 면 이미 만료된 구독입니다. 복원 흐름에서 자주 나옵니다.
                    self.log("✅ 200 이지만 plan 이 FREE 입니다 — 이미 만료된 구독입니다.")
                    self.log("실제 앱에서는 '복원할 구독이 없어요' 로 안내해야 합니다.")
                } else {
                    self.log("✅ 구독 확인 성공 — \(response.membership?.summary ?? "등급 정보 없음")")
                }
                // 서버가 받아 줬으니 바로 완료 처리합니다. 실제 구현도 이 순서입니다.
                // 완료하지 않으면 다음 구매 때 이 거래가 그대로 돌아와 새 결제가 막힙니다.
                await self.store.finish(transaction)
                self.log("🧹 거래 \(transaction.id) 완료 처리(finish) 했습니다.")
                self.log("※ verify 는 여러 번 불러도 됩니다. 같은 구독이면 서버가 최신 상태로 갱신만 합니다.")
            } else {
                self.log("❌ 서버가 \(response.statusCode) 로 응답했습니다.")
                if let hint = response.failureHint { self.log(hint) }
                if let message = response.serverMessage { self.log("서버 메시지: \(message)") }
                self.log("완료 처리하지 않았습니다. 그대로 두면 다시 시도할 수 있습니다.")
            }
            await self.updateSummary()
        }
    }

    // MARK: - 4. 서버 구독 상태 조회

    func fetchServerStatus() {
        run("서버 구독 상태 조회 — GET \(SubscriptionTestServer.statusPath)") {
            let response = try await SubscriptionTestServer.status()
            self.log(response.logText)
            if response.isSuccess {
                self.serverMembership = response.membership
                if let membership = response.membership {
                    self.log("✅ 서버 기준 등급: \(membership.summary)")
                    self.log("(expiresAt 은 한국 시간입니다)")
                } else {
                    self.log("⚠️ 응답에 membership 필드가 없습니다. 서버 배포 버전을 확인해 주세요.")
                }
            } else if let hint = response.failureHint {
                self.log(hint)
            }
            await self.updateSummary()
        }
    }

    // MARK: - 5. 구매 복원

    func restorePurchases() {
        run("구매 복원") {
            self.log("AppStore.sync() 호출 — 암호 입력을 요구할 수 있습니다.")
            try await self.store.sync()
            self.log("동기화 완료. 권한을 다시 확인합니다.")
            let count = await self.logCurrentEntitlements()
            if count == 0 {
                // 스펙: 스토어에 구독이 없으면 verify 를 부르지 않고 안내만 합니다.
                self.log("스토어에 구독이 없습니다. 이 경우 verify 를 부르지 않습니다.")
                self.log("실제 앱에서는 '복원할 구독이 없어요' 로 안내합니다.")
            } else {
                self.log("→ '구매 확인' 을 눌러 verify 를 보내세요. 복원도 결제와 같은 API 를 씁니다.")
            }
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

    @discardableResult
    private func logCurrentEntitlements() async -> Int {
        let entitlements = await store.currentEntitlements()
        guard !entitlements.isEmpty else {
            log("유효한 구독 권한이 없습니다. (미구독 또는 만료)")
            return 0
        }
        for entitlement in entitlements {
            log(SubscriptionTestFormatter.describe(entitlement.transaction, isVerified: entitlement.isVerified))
            log("")
        }
        // 서버로 바로 보낼 수 있도록 가장 최근 것을 기억해 둡니다.
        if let latest = entitlements.last {
            lastJWS = latest.jws
            lastTransaction = latest.transaction
        }
        log("✅ 권한 \(entitlements.count)건")
        return entitlements.count
    }

    // MARK: - 7. 구독 상태 상세 (로컬)

    func checkSubscriptionStatus() {
        run("구독 상태 상세 (자동 갱신·유예 기간)") {
            guard !self.store.products.isEmpty else {
                self.log("❌ 상품 정보가 없습니다. '구독 상품 정보 불러오기' 를 먼저 눌러 주세요.")
                return
            }
            for product in self.store.products {
                let statuses = try await self.store.subscriptionStatuses(for: product)
                guard !statuses.isEmpty else { continue }
                self.log("=== \(product.id) ===")
                for (index, status) in statuses.enumerated() {
                    if statuses.count > 1 { self.log("--- \(index + 1)/\(statuses.count) ---") }
                    self.log(SubscriptionTestFormatter.describe(status))
                }
                self.log("")
            }
            self.log("구독 이력이 없으면 아무것도 출력되지 않습니다.")
        }
    }

    // MARK: - 8. 최신 거래 / 9. 전체 거래 내역

    func checkLatestTransaction() {
        run("최신 거래 조회") {
            var found = false
            for productId in SubscriptionProduct.all {
                guard let latest = await self.store.latestTransaction(for: productId) else { continue }
                found = true
                self.lastJWS = latest.jws
                self.lastTransaction = latest.transaction
                self.log(SubscriptionTestFormatter.describe(latest.transaction, isVerified: latest.isVerified))
                self.log("")
            }
            if !found { self.log("거래 이력이 없습니다.") }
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
        }
    }

    // MARK: - 11. 구독 관리 (해지)

    func openManageSubscriptions(in scene: UIWindowScene) {
        run("구독 관리 시트 (해지)") {
            try await self.store.showManageSubscriptions(in: scene)
            self.log("시트를 닫았습니다. 해지했다면 '구독 상태 상세' 에서 '자동 갱신 예정: 아니오' 로 바뀝니다.")
            self.log("※ 해지해도 남은 기간까지는 구독이 유지됩니다. 만료되면 서버가 FREE 로 바꿔 줍니다.")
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
            self.log("※ '구매 확인' 이 200 을 받으면 자동으로 처리되므로 보통은 쓸 일이 없습니다.")
            self.log("※ 쌓여 있는 미완료 거래를 손으로 치울 때만 씁니다.")
        }
    }

    // MARK: - 14. JWS 보조 기능

    /// 서버는 JWS 를 받지 않지만, 값 대조용으로 남겨 둡니다.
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
        log("[JWS 디코드] 서명 검증 없이 내용만 펼쳐 봅니다. 서버가 조회하는 값과 대조용입니다.")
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
            self.log("⏱ \(String(format: "%.2f", Date().timeIntervalSince(startedAt)))초")
            self.isBusy = false
        }
    }

    @MainActor
    private func updateSummary() async {
        var parts: [String] = ["상품 \(store.products.count)개"]

        let entitlements = await store.currentEntitlements()
        if let active = entitlements.first(where: { SubscriptionProduct.all.contains($0.transaction.productID) }) {
            parts.append("기기: 구독 중")
            parts.append("만료 \(SubscriptionTestFormatter.string(active.transaction.expirationDate))")
            parts.append(SubscriptionTestFormatter.describe(active.transaction.environment))
        } else {
            parts.append("기기: 미구독")
        }

        if let membership = serverMembership {
            parts.append("서버: \(membership.summary)")
        }
        summary = parts.joined(separator: " · ")
    }

    private func log(_ message: String) {
        let stamp = SubscriptionTestFormatter.dateFormatter.string(from: Date())
        let line = message.isEmpty ? "" : "[\(stamp)] \(message)"
        appendLine(line)
    }

    private func appendSectionBreak() {
        guard !logText.isEmpty else { return }
        appendLine(String(repeating: "─", count: 32))
    }

    private func appendLine(_ line: String) {
        if Thread.isMainThread {
            logText += (logText.isEmpty ? "" : "\n") + line
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.logText += (self.logText.isEmpty ? "" : "\n") + line
            }
        }
    }
}
