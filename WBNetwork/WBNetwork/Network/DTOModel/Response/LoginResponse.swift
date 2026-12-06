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
}

public struct LoginRepsonseTokenData: Decodable {
    public var accessToken: String?
    public var refreshToken: String?
}
