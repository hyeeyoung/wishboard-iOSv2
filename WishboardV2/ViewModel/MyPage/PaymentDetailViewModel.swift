//
//  PaymentDetailViewModel.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import Foundation
import Combine
import WBNetwork

/// 결제 내역 상세의 상태. (#228)
final class PaymentDetailViewModel {

    /// 가운데 정보 영역의 한 줄.
    struct Row {
        let title: String
        let value: String
        /// 주문 번호처럼 오른쪽에 복사 버튼이 붙는 줄.
        let isCopyable: Bool
    }

    let paymentId: Int

    @Published private(set) var detail: MembershipPaymentDetailResponse?
    @Published private(set) var isLoading = false
    /// 조회에 실패했는지. 실패하면 화면에 보여 줄 것이 없습니다.
    @Published private(set) var didFail = false

    init(paymentId: Int) {
        self.paymentId = paymentId
    }

    var status: PaymentStatus? {
        detail?.status.flatMap { PaymentStatus(rawValue: $0.uppercased()) }
    }

    /// 맨 위 큰 금액. 무료 체험은 `0원` 입니다.
    var priceText: String? {
        PaymentFormat.price(detail?.price, currency: detail?.currency)
    }

    var productTitle: String {
        PaymentFormat.productTitle(period: detail?.period)
    }

    /// 복사 버튼이 가져갈 값.
    var orderId: String? {
        guard let orderId = detail?.orderId, !orderId.isEmpty else { return nil }
        return orderId
    }

    /// 가운데 정보 줄들.
    ///
    /// **체험이 끝난 건에는 '다음 결제일' 이 없습니다.** 더 결제될 것이 없기 때문입니다.
    /// 그 밖의 건도 서버가 다음 결제 정보를 주지 않으면(해지했거나 환불됐으면) 빼고 보여 줍니다.
    var rows: [Row] {
        guard let detail = detail else { return [] }
        var rows: [Row] = []

        if let paidAt = PaymentFormat.parse(detail.paidAt) {
            rows.append(Row(title: "결제일", value: PaymentFormat.dateTime(paidAt), isCopyable: false))
        }

        // **결제일 바로 다음(두 번째) 줄입니다.** 언제 돈이 나갔고 언제 돌아왔는지를
        // 나란히 보여 주는 자리라, 이용 기간보다 앞에 둡니다.
        if let refundedAt = PaymentFormat.parse(detail.refundedAt) {
            rows.append(Row(title: "환불일", value: PaymentFormat.dateTime(refundedAt), isCopyable: false))
        }

        // 시작은 결제일, 끝은 이용 종료일입니다. 둘 다 있어야 기간이 성립합니다.
        if let from = PaymentFormat.parse(detail.paidAt),
           let to = PaymentFormat.parse(detail.expiresAt) {
            rows.append(Row(title: "이용 기간",
                            value: "\(PaymentFormat.date(from)) - \(PaymentFormat.date(to))",
                            isCopyable: false))
        }

        rows.append(Row(title: "결제 수단",
                        value: PaymentFormat.storeName(detail.store),
                        isCopyable: false))

        if let nextText = nextPaymentText {
            rows.append(Row(title: "다음 결제일", value: nextText, isCopyable: false))
        }

        if let orderId = orderId {
            rows.append(Row(title: "주문 번호", value: orderId, isCopyable: true))
        }

        return rows
    }

    /// 다음 결제일 줄의 값.
    ///
    /// 체험 중이면 금액을 함께 보여 줍니다. 아직 한 번도 결제된 적이 없어서
    /// 얼마가 빠지는지 알려 줘야 하기 때문입니다. (`2027.12.26 · 19,000원`)
    private var nextPaymentText: String? {
        // 체험이 끝났거나 **환불된 건**은 더 빠져나갈 돈이 없습니다.
        // 서버도 보통 다음 결제 정보를 주지 않지만, 값이 남아 있어도 보이면 안 됩니다.
        guard status != .trialEnded,
              status != .refunded,
              let date = PaymentFormat.parse(detail?.nextPaymentAt) else { return nil }

        let dateText = PaymentFormat.date(date)
        guard status == .trialInProgress,
              let price = PaymentFormat.price(detail?.nextPaymentPrice,
                                              currency: detail?.nextPaymentCurrency) else {
            return dateText
        }
        return "\(dateText) · \(price)"
    }

    // MARK: - 조회

    func fetch() {
        guard !isLoading else { return }
        isLoading = true
        didFail = false

        _Concurrency.Task { @MainActor in
            do {
                detail = try await GetMembershipPaymentDetailUseCase().execute(id: paymentId)
            } catch {
                // 본인 것이 아니거나 지금 빌드에서 볼 수 없는 결제면 404 입니다.
                didFail = true
            }
            isLoading = false
        }
    }
}
