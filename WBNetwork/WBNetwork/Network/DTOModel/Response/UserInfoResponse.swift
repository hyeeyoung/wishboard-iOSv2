//
//  UserInfoResponse.swift
//  WBNetwork
//
//  Created by gomin on 8/24/24.
//

import Foundation

public struct UserInfoResponse: Decodable {
    public let email: String
    public let profileImgUrl: String?
    public let nickname: String?
    public let pushState: Bool?
    public let id: Int?
    public let membership: Membership?

    /// 서버가 보는 구독 상태.
    ///
    /// 구독한 적이 없으면 통째로 내려오지 않을 수 있어 전부 옵셔널입니다.
    public struct Membership: Decodable {
        /// "PLUS" / "FREE" 등. 지금 어떤 요금제인지.
        public let plan: String?
        /// 이용 종료 시각. `"2027-01-07 12:00:00"` 형태의 문자열로 옵니다.
        /// ISO8601 이 아니라 쓰는 쪽에서 포맷을 정해 파싱해야 합니다.
        public let expiresAt: String?
        /// 무료 체험 상태. 계정당 한 번이고 iOS·Android 를 합쳐서 봅니다.
        ///
        /// - `NOT_USED`: 체험을 쓴 적이 없음
        /// - `IN_PROGRESS`: 지금 체험 중 (이때 `plan` 은 PLUS)
        /// - `USED`: 체험을 썼고 끝남. FREE 가 되어도 이 값은 유지됩니다.
        ///
        /// 체험 뒤 첫 결제가 실패한 유예 기간은 `USED` 입니다.
        public let freeTrialStatus: String?

        /// 결제 주기. `MONTHLY` / `YEARLY`.
        ///
        /// FREE 면 null 입니다. 서버가 모르는 상품이면 PLUS 여도 null 일 수 있습니다.
        /// Apple 에서 월간 → 연간으로 바꾸면 **다음 갱신일부터** YEARLY 입니다.
        public let period: String?
        /// "APPLE" / "GOOGLE" 등. 어느 스토어에서 결제했는지.
        public let store: String?
        /// 이 구독을 위시보드 계정에 묶는 토큰.
        ///
        /// 결제할 때 이 값을 그대로 넘깁니다. 유저마다 바뀌지 않고 FREE 여도 내려옵니다.
        /// 거래를 계정에 연결하는 유일한 끈이라 **앱이 만든 값이 아니라 이 값**을 씁니다.
        public let appAccountToken: String?

        /// 자동 갱신 여부. 양쪽 스토어 중 **하나라도 켜져 있으면** true 입니다.
        ///
        /// FREE 면 false 입니다. 해지했지만 아직 이용 기간이 남은 상태는
        /// `plan` 이 PLUS 이면서 이 값이 false 입니다.
        ///
        /// StoreKit 으로 판단하면 **다른 스토어에서 결제한 구독을 알 수 없습니다.**
        /// 자동 갱신 여부는 이 값으로 봅니다.
        public let autoRenew: Bool?

        /// 다음 결제일. `"2027-01-07 12:00:00"` (Asia/Seoul) 형태의 문자열입니다.
        /// `autoRenew` 가 false 면 nil 입니다.
        public let nextPaymentAt: String?

        /// 다음 결제 금액. 서버가 모르면 nil 입니다.
        public let nextPaymentPrice: Decimal?

        /// ISO 4217 통화 코드. `nextPaymentPrice` 가 nil 이면 함께 nil 입니다.
        public let nextPaymentCurrency: String?
    }

}

/// 구매 검증(`POST /v2/user/membership/verify`) 의 응답.
///
/// 유저 조회의 `membership` 과 **같은 구조**라 타입을 따로 두지 않습니다.
public typealias MembershipResponse = UserInfoResponse.Membership
