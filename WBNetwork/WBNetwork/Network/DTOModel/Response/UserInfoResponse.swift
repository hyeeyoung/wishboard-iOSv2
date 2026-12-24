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

    // TODO: 구독 정보(membership)가 아직 여기에 없습니다.
    // 마이페이지가 구독 상태에 따라 딱지와 메뉴 문구를 바꾸려면(#228) 다음이 필요합니다.
    //   - 지금 구독 중인지, 그리고 그게 무료 체험 기간인지
    //   - 이 계정이 무료 체험을 이미 써 봤는지
    // 지금 서버가 주는 건 plan 과 expiresAt 뿐이라 체험 관련 판단을 할 수 없습니다.
    // 필드가 생기면 여기에 추가하고 SubscriptionStore.applyServerTrialInfo(_:) 로 넘기면 됩니다.
}
