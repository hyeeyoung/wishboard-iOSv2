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

    /// 실패 응답의 본문.
    ///
    /// 서버가 `code` 와 `message` 를 함께 내려주는 경우(`MEMBERSHIP_REQUIRED`,
    /// 구매 검증 409 등) 에 쓰는 값으로, 상태 코드만으로는 알 수 없는 사유를 담고 있습니다.
    /// 본문이 없거나 형태가 다르면 nil 입니다.
    var apiError: APIError? {
        guard let data = (self as? MoyaError)?.response?.data else { return nil }
        return try? JSONDecoder().decode(APIError.self, from: data)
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

    /// 아래 셋은 **폴더 내 아이템 조회(v3)** 에만 내려옵니다.
    ///
    /// `itemStatus` 필터나 지금 보는 페이지와 **상관없이 늘 폴더 전체 기준**입니다.
    /// 통화가 섞여 있어도 환산하지 않고 통화별로 나눠 줍니다. 원화가 있으면 맨 앞입니다.
    ///
    /// - 구독 중이면 통화별 합계
    /// - 구독 중이지만 해당하는 아이템이 없으면 빈 배열
    /// - **구독이 없거나 만료면 nil** (가격을 가려야 하는 경우)
    ///
    /// 빈 배열과 nil 의 뜻이 다르므로 `?? []` 로 뭉개면 안 됩니다.
    public let totalPrices: [FolderTotalPrice]?
    /// 소장템을 뺀 위시템만의 합계.
    public let wishTotalPrices: [FolderTotalPrice]?
    /// 소장템만의 합계.
    public let ownedTotalPrices: [FolderTotalPrice]?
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
