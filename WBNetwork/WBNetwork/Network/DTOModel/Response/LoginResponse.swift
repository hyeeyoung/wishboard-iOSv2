//
//  LoginResponse.swift
//  WishboardV2
//
//  Created by gomin on 8/12/24.
//

import Foundation

public struct LoginResponse: Decodable {
    public var token: LoginRepsonseTokenData?
    /// 서버 유저 ID. 아직 안 내려오는 동안에는 nil 이고, 그때는 유저 정보 조회로 채웁니다.
    public var userId: Int?
    public var temporaryNickname: String?
    public var pushState: Int?
}

public struct LoginRepsonseTokenData: Decodable {
    public var accessToken: String?
    public var refreshToken: String?
}
