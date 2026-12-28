//
//  PaymentHistoryViewModel.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import Foundation
import Combine
import WBNetwork

/// 마이페이지 > 결제 내역 목록의 상태. (#228)
final class PaymentHistoryViewModel {

    /// 한 달치 묶음. 머리글 하나와 그 달의 결제 건들입니다.
    struct MonthSection {
        let title: String
        var items: [MembershipPaymentResponse]
    }

    @Published private(set) var sections: [MonthSection] = []
    /// 처음 들어왔을 때만 로딩을 띄웁니다. 다음 페이지를 받을 때는 띄우지 않습니다.
    @Published private(set) var isInitialLoading = false
    /// 한 번이라도 조회를 끝냈는지. 빈 화면은 이 값이 true 가 된 뒤에만 보여 줍니다.
    @Published private(set) var hasLoadedOnce = false

    private var isLoading = false
    private var hasMore = true
    private var page = 0
    /// 서버 기본값과 맞춥니다. 다른 목록 API(10) 와 달리 결제 내역만 20 입니다.
    private let pageSize = 20

    /// 지금까지 받아 온 건수.
    var itemCount: Int { sections.reduce(0) { $0 + $1.items.count } }

    /// 보여 줄 것이 하나도 없는지. 조회가 끝나기 전에는 false 입니다.
    var isEmpty: Bool { hasLoadedOnce && sections.isEmpty }

    func item(at indexPath: IndexPath) -> MembershipPaymentResponse? {
        guard indexPath.section < sections.count else { return nil }
        let items = sections[indexPath.section].items
        guard indexPath.row < items.count else { return nil }
        return items[indexPath.row]
    }

    // MARK: - 조회

    func fetch(reset: Bool = false) {
        guard !isLoading, hasMore || reset else { return }
        isLoading = true
        isInitialLoading = reset && sections.isEmpty

        if reset {
            page = 0
            hasMore = true
        }

        _Concurrency.Task { @MainActor in
            do {
                let response = try await GetMembershipPaymentsUseCase()
                    .execute(page: page, size: pageSize)

                if reset { sections.removeAll() }
                append(response.data?.content ?? [])

                hasMore = !(response.data?.last ?? true)
                if hasMore { page += 1 }
            } catch {
                // 실패해도 이미 받아 둔 건 지우지 않습니다. 보던 목록이 사라지면
                // 사용자는 결제 내역이 없어진 줄 압니다.
                if reset { sections = [] }
                hasMore = false
            }

            isLoading = false
            isInitialLoading = false
            hasLoadedOnce = true
        }
    }

    /// 다음 페이지를 미리 불러올 거리. 끝에서 이만큼 남으면 요청합니다.
    private var prefetchDistance: Int { pageSize }

    func loadNextIfNeeded(indexPath: IndexPath) {
        // 몇 번째 줄인지 전체 기준으로 셉니다. 섹션이 나뉘어 있어 그냥은 알 수 없습니다.
        var passed = 0
        for (index, section) in sections.enumerated() {
            if index == indexPath.section {
                passed += indexPath.row
                break
            }
            passed += section.items.count
        }
        guard passed >= itemCount - prefetchDistance else { return }
        fetch()
    }

    // MARK: - 상단 구독 요약 카드

    /// 카드에 채울 내용. 구독 중이 아니면 nil 이고, 그때는 카드가 보이지 않습니다.
    @Published private(set) var summary: PaymentSummaryCardView.Model?
    /// 하단에 '구독 해지' 를 보여 줄지. 자동 갱신이 켜진 구독만 해지할 것이 있습니다.
    @Published private(set) var canCancel = false
    /// 하단 안내 문구에 들어갈 스토어 이름.
    @Published private(set) var storeName = "App Store"

    /// 구독 상태를 서버에서 다시 받아 옵니다.
    ///
    /// **StoreKit 이 아니라 서버가 기준입니다.** 다른 스토어에서 결제한 구독이나
    /// 이 계정의 체험 이력은 StoreKit 만으로는 알 수 없습니다.
    func fetchMembership() {
        _Concurrency.Task { @MainActor in
            #if DEBUG
            // 디버그 상태 스위치가 켜져 있으면 그 상태를 씁니다.
            // 이 화면은 `/user` 를 직접 불러서, 그러지 않으면 프리셋과 어긋납니다.
            if let override = SubscriptionStore.shared.debugMembershipOverride {
                apply(override)
                return
            }
            #endif

            guard let membership = try? await GetUserInfoUseCase().execute().membership else { return }
            apply(membership)
        }
    }

    private func apply(_ membership: UserInfoResponse.Membership) {
        storeName = PaymentFormat.storeName(membership.store)

        guard membership.plan?.uppercased() == "PLUS" else {
            summary = nil
            canCancel = false
            return
        }

        let isInTrial = membership.freeTrialStatus?.uppercased() == "IN_PROGRESS"
        let autoRenew = membership.autoRenew ?? false
        canCancel = autoRenew && !isInTrial

        let periodName = PaymentFormat.periodName(membership.period)
        let title = periodName.map { "Wish Board Plus \($0)" } ?? "Wish Board Plus"

        let expires = PaymentFormat.parse(membership.expiresAt).map { PaymentFormat.date($0) }
        let nextDate = PaymentFormat.parse(membership.nextPaymentAt).map { PaymentFormat.date($0) }
        let nextPrice = PaymentFormat.price(membership.nextPaymentPrice,
                                            currency: membership.nextPaymentCurrency)

        var lines: [String] = []
        let notice: String
        let badge: String?

        if isInTrial {
            badge = "무료 체험 중"
            if let expires = expires { lines.append("\(expires)까지 체험할 수 있어요!") }
            // 해지한 체험은 다음 결제가 없어서 서버가 날짜를 주지 않습니다. 그러면 이 줄은 빠집니다.
            if let nextDate = nextDate {
                lines.append([nextDate + " 결제 예정", nextPrice].compactMap { $0 }.joined(separator: " · "))
            }
            notice = "체험이 끝나기 전에 \(storeName)에서 해지하면 결제되지 않아요"
        } else {
            badge = nil
            if let nextDate = nextDate {
                lines.append([ "다음 결제일 " + nextDate, nextPrice].compactMap { $0 }.joined(separator: " · "))
            } else if let expires = expires {
                // 해지했지만 이용 기간이 남은 상태입니다. 더 빠져나갈 돈이 없어 남은 기간만 알려 줍니다.
                lines.append("\(expires)까지 이용할 수 있어요")
            }
            notice = "\(storeName)에서 구독을 관리하거나 해지할 수 있어요"
        }

        summary = PaymentSummaryCardView.Model(badge: badge,
                                               title: title,
                                               lines: lines,
                                               notice: notice)
    }

    /// 받아 온 건들을 월별로 이어 붙입니다.
    ///
    /// 서버가 최신순으로 주므로, 페이지가 넘어가도 **같은 달이 다시 나오면 앞 묶음에 이어 붙입니다.**
    /// 새 묶음을 만들면 `2026년 12월` 머리글이 두 번 보입니다.
    private func append(_ newItems: [MembershipPaymentResponse]) {
        for item in newItems {
            // 결제 시각을 못 읽으면 어느 달인지 가를 수 없어 건너뜁니다.
            guard let paidAt = PaymentFormat.parse(item.paidAt) else { continue }
            let title = PaymentFormat.monthTitle(paidAt)

            if let lastIndex = sections.indices.last, sections[lastIndex].title == title {
                sections[lastIndex].items.append(item)
            } else {
                sections.append(MonthSection(title: title, items: [item]))
            }
        }
    }
}
