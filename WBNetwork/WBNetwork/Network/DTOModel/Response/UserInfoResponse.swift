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
        /// 무료 체험 플래그.
        ///
        /// TODO: **아직 쓰지 않습니다.** 뜻을 서버와 확정해야 합니다.
        ///   (가) "지금 이 구독이 무료 체험이다"      -> ServerTrialInfo.isInFreeTrial
        ///   (나) "이 계정이 체험을 써 본 적 있다"     -> ServerTrialInfo.hasUsedFreeTrial
        /// `membership` 안에서 `plan`·`expiresAt`·`store` 와 나란히 있는 걸로 봐서는
        /// (가) 로 읽히지만, 확정 전에 넣으면 화면이 틀린 말을 합니다.
        /// 체험 판단에는 두 값이 다 필요하니 나머지 하나도 같이 받아야 합니다.
        public let freeTrial: Bool?
        /// "APPLE" / "GOOGLE" 등. 어느 스토어에서 결제했는지.
        public let store: String?
        /// 이 구독을 위시보드 계정에 묶는 토큰.
        ///
        /// TODO: 지금 앱은 `SubscriptionTestStore.appAccountToken()` 으로 자체 생성한 값을
        /// 결제에 넘기고 있습니다. 서버도 값을 내려주므로 둘이 어긋날 수 있습니다.
        /// 거래를 계정에 연결하는 유일한 끈이라 **서버 값으로 통일**해야 합니다.
        public let appAccountToken: String?
    }

    // TODO: 이 계정이 무료 체험을 **이미 써 봤는지**(통산 이력)는 아직 안 내려옵니다.
    // 결제 유도 화면의 "스토어 체험 가능 && 위시보드 체험 미사용" 규칙에서
    // 뒷항이 이 값이라, 생기기 전까지는 늘 '미사용' 으로 둡니다.
    // 생기면 여기에 추가하고 SubscriptionStore.ServerTrialInfo.hasUsedFreeTrial 로 넘기면 됩니다.
}
