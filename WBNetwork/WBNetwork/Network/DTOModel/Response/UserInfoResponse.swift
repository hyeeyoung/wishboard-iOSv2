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
    }

}
