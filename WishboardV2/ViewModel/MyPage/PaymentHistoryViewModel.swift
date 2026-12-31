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
    /// 당겨서 새로고침 중인지. 표의 인디케이터가 따로 돌아서 로딩뷰는 띄우지 않습니다.
    @Published private(set) var isRefreshing = false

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
        // 당겨서 새로고침은 자체 인디케이터가 있어 로딩뷰를 덮지 않습니다.
        isInitialLoading = reset && !isRefreshing && sections.isEmpty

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
                //
                // 당겨서 새로고침이 생기면서 이 경우를 자주 밟게 됩니다. 잠깐 끊긴 사이에
                // 당기면 목록이 통째로 비어 '결제 내역이 없어요' 가 뜹니다.
                hasMore = false
            }

            isLoading = false
            isInitialLoading = false
            isRefreshing = false
            hasLoadedOnce = true
        }
    }

    /// 당겨서 새로고침. 목록과 상단 구독 카드를 함께 다시 받아 옵니다.
    func refresh() {
        // 이미 도는 조회가 있으면 거기에 맡깁니다. 그게 끝나면 인디케이터도 내려갑니다.
        guard !isLoading else {
            isRefreshing = false
            return
        }
        isRefreshing = true
        fetchMembership()
        fetch(reset: true)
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
            guard let data = try? await GetUserInfoUseCase().execute() else { return }
            // 조회에 성공했으면 구독 상태의 주인에게도 알려 줍니다. 여기서만 쓰고 말면
            // 결제 내역 카드만 최신이고 앱의 나머지는 옛 상태로 남습니다.
            SubscriptionStore.shared.applyServerMembership(from: data.membership)

            guard let membership = data.membership else { return }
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
        // **체험 중에도 보여 줍니다.** 체험을 그만두려면 결국 스토어에서 해지해야 하고,
        // 이 화면 말고는 들어갈 길이 마땅치 않습니다. 이미 해지한 사람에게만 감춥니다.
        canCancel = autoRenew

        let periodName = PaymentFormat.periodName(membership.period)
        let title = periodName.map { "Wish Board Plus \($0)" } ?? "Wish Board Plus"

        let expires = PaymentFormat.parse(membership.expiresAt).map { PaymentFormat.date($0) }
        let nextDate = PaymentFormat.parse(membership.nextPaymentAt).map { PaymentFormat.date($0) }
        let nextPrice = PaymentFormat.price(membership.nextPaymentPrice,
                                            currency: membership.nextPaymentCurrency)

        var lines: [String] = []
        let notice: String?
        let badge: String?

        if isInTrial {
            // **체험은 저절로 유료로 넘어가지 않습니다.** 한국에서는 넘어가기 전에
            // 고객이 따로 동의해야 하고, 동의하지 않으면 결제되지 않고 그냥 끝납니다.
            // 그래서 결제 예정일도, 해지하면 결제되지 않는다는 안내도 두지 않습니다.
            // 둘 다 가만히 두면 돈이 빠진다는 뜻이라 사실과 다릅니다.
            badge = "무료 체험 중"
            if let expires = expires { lines.append("\(expires)까지 체험할 수 있어요!") }
            notice = nil
        } else if autoRenew {
            badge = nil
            if let nextDate = nextDate {
                lines.append([ "다음 결제일 " + nextDate, nextPrice].compactMap { $0 }.joined(separator: " · "))
            }
            notice = "\(storeName)에서 구독을 관리하거나 해지할 수 있어요"
        } else {
            // 이미 해지했고 이용 기간만 남은 상태입니다. 다음 결제가 없으니 **끝나는 날**을
            // 알려 줍니다. 서버가 다음 결제일을 남겨 보내더라도 여기서는 쓰지 않습니다.
            // 해지하라는 안내도 이미 해지한 사람에게는 맞지 않아 두지 않습니다.
            badge = nil
            if let expires = expires { lines.append("구독 종료일 " + expires) }
            notice = nil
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
