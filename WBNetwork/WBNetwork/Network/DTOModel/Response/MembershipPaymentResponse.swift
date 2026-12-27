//
//  MembershipPaymentResponse.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 결제 내역 한 줄.
///
/// **환불은 따로 한 줄이 생기지 않습니다.** 원래 결제의 `status` 가 `REFUNDED` 로 바뀝니다.
/// dev·local 빌드에서는 샌드박스 결제만 보입니다.
public struct MembershipPaymentResponse: Decodable {
    /// 상세 조회에 쓰는 값입니다.
    public let id: Int?
    /// `APPLE` / `GOOGLE`
    public let store: String?
    /// `MONTHLY` / `YEARLY`. 서버가 모르는 상품이면 nil 입니다.
    public let period: String?
    /// `PAID` / `REFUNDED` / `TRIAL_IN_PROGRESS` / `TRIAL_ENDED`
    public let status: String?
    /// 무료 체험은 0 입니다. **환불돼도 원래 결제 금액이 그대로** 내려옵니다.
    /// 서버가 금액을 모르면 nil 입니다.
    public let price: Decimal?
    /// ISO 4217 통화 코드. `price` 가 nil 이면 함께 nil 입니다.
    public let currency: String?
    /// 결제 시각. `"2026-12-27 12:00:00"` (Asia/Seoul) 형태의 문자열입니다.
    public let paidAt: String?
}

/// 결제 내역 상세.
///
/// 목록의 값에 더해 이용 기간과 주문 번호, 다음 결제 예정이 내려옵니다.
public struct MembershipPaymentDetailResponse: Decodable {
    public let id: Int?
    public let store: String?
    public let period: String?
    public let status: String?
    public let price: Decimal?
    public let currency: String?
    public let paidAt: String?

    /// 이 결제로 이용할 수 있는 기간의 끝. 시작은 `paidAt` 입니다.
    public let expiresAt: String?
    /// Google 주문 번호 또는 Apple 거래 ID.
    public let orderId: String?
    /// 환불되지 않았으면 nil 입니다.
    public let refundedAt: String?

    /// 아래 셋은 **이 결제의 구독이 지금도 자동 갱신 중일 때만** 값이 있습니다.
    /// 해지했거나 이미 끝났거나 환불된 결제면 전부 nil 입니다.
    public let nextPaymentAt: String?
    public let nextPaymentPrice: Decimal?
    public let nextPaymentCurrency: String?
}
