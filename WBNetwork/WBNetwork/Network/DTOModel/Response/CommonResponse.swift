//
//  CommonResponse.swift
//  WishboardV2
//
//  Created by gomin on 8/3/24.
//

import Foundation
import Moya

public extension Error {
    /// 네트워크 에러의 HTTP 상태 코드.
    ///
    /// 호출하는 쪽이 Moya 를 직접 import 하지 않고도 상태 코드로 분기할 수 있게 둡니다.
    /// 링크 공유 익스텐션처럼 Moya 를 링크하지 않는 타깃에서 필요합니다.
    var httpStatusCode: Int? {
        (self as? MoyaError)?.response?.statusCode
    }
}

/// 공통 에러 처리
public struct APIError: Error, Decodable {
    public var status: Int?
    public var success: Bool?
    public var message: String?
    public var code: String?
}

/// 응답구조 통일
/// General 처리
public struct CommonResponse<T: Decodable>: Decodable {
    public var status: Int?
    public var success: Bool?
    public var message: String?
    public var code: String?
    public var data: T?
}

/// 페이징 응답 구조
public struct CommonPaginationResponse<T: Decodable>: Decodable {
    public var status: Int?
    public var success: Bool?
    public var message: String?
    public var code: String?
    public var data: PaginationResponse<T>?
}

public struct PaginationResponse<T: Decodable>: Decodable {
    public let totalPages, totalElements: Int?
    public let first, last: Bool?
    public let size: Int?
    public let content: T?
    public let number: Int?
    public let sort: Sort?
    public let numberOfElements: Int?
    public let pageable: Pageable?
    public let empty: Bool
    /// 조회 조건에 해당하는 위시템 개수 (아이템 목록 조회에만 내려옵니다)
    public let wishCount: Int?
    /// 조회 조건에 해당하는 소장템 개수 (아이템 목록 조회에만 내려옵니다)
    public let ownedCount: Int?
}

public struct Pageable: Codable {
    public let offset: Int?
    public let sort: Sort?
    public let pageSize: Int?
    public let paged: Bool?
    public let pageNumber: Int?
    public let unpaged: Bool?
}

public struct Sort: Codable {
    public let empty, sorted, unsorted: Bool?
}

public struct EmptyResponse: Codable { }
