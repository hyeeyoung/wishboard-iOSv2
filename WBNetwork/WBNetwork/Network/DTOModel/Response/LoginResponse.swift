//
//  LoginResponse.swift
//  WBNetwork
//
//  Created by gomin on 8/16/24.
//

import Foundation

public struct LoginResponse: Decodable {
    public var token: LoginRepsonseTokenData?
    /// 서버 유저 ID. 믹스패널 사용자 식별에 씁니다.
    public var userId: Int?
    public var temporaryNickname: String?
    public var pushState: Int?

    private enum CodingKeys: String, CodingKey {
        case token, temporaryNickname, pushState
        case userId
        case userIdSnakeCase = "user_id"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        token = try container.decodeIfPresent(LoginRepsonseTokenData.self, forKey: .token)
        temporaryNickname = try container.decodeIfPresent(String.self, forKey: .temporaryNickname)
        pushState = try container.decodeIfPresent(Int.self, forKey: .pushState)

        // 이 프로젝트는 키 변환 설정 없이 디코딩해서, 이름이 한 글자만 달라도 조용히 nil 이 됩니다.
        // 유저 ID 가 nil 이면 믹스패널 식별이 통째로 빠지는데 티가 안 나므로, 두 표기를 모두 받습니다.
        userId = try container.decodeIfPresent(Int.self, forKey: .userId)
            ?? container.decodeIfPresent(Int.self, forKey: .userIdSnakeCase)
    }
}

public struct LoginRepsonseTokenData: Decodable {
    public var accessToken: String?
    public var refreshToken: String?
}
