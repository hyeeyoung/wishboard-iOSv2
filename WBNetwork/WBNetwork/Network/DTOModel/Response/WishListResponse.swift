//
//  WishListResponse.swift
//  WishboardV2
//
//  Created by gomin on 8/17/24.
//

import Foundation

public struct WishListResponse: Decodable {
    public var id: Int?
    public var userId: Int?
    public var folderId: Int?
    public var folderName: String?
    public var itemImages: [ItemImageResponse]?
    public var itemName: String?
    public var itemPrice: String?
    public var itemUrl: String?
    public var itemMemo: String?
    public var itemNotificationType: String?
    public var itemNotificationDate: String?
    public var createdAt: String?
    public var updatedAt: String?
    public var version: Int?
    public var itemStatus: ItemStatusType?
}

public extension WishListResponse {
    /// v3 아이템 응답을 v2 모델로 옮깁니다.
    ///
    /// 아이템 목록 조회(`GET /item`)는 아직 v2 라 홈·폴더 화면이 `WishListResponse` 를 그대로 쓰고 있습니다.
    /// 상세·등록·수정만 v3 로 옮기면서 화면 모델까지 한꺼번에 바꾸지 않으려고 둔 변환입니다.
    /// v3 에만 있는 `collectionId` · `collectionName` · `itemCurrency` 는 아직 쓰는 화면이 없어 버립니다.
    init(_ response: ItemInfoV3Response) {
        self.init(id: response.id,
                  userId: response.userId,
                  folderId: response.folderId,
                  folderName: response.folderName,
                  itemImages: response.itemImages,
                  itemName: response.itemName,
                  itemPrice: response.itemPrice,
                  itemUrl: response.itemUrl,
                  itemMemo: response.itemMemo,
                  itemNotificationType: response.itemNotificationType,
                  itemNotificationDate: response.itemNotificationDate,
                  createdAt: response.createdAt,
                  updatedAt: response.updatedAt,
                  version: response.version,
                  itemStatus: response.itemStatus)
    }
}

public struct ItemImageResponse: Decodable {
    public var itemImg: String?
    public var itemImageUrl: String?

    public init(itemImg: String? = nil, itemImageUrl: String? = nil) {
        self.itemImg = itemImg
        self.itemImageUrl = itemImageUrl
    }
}

public struct ItemCountsResponse: Decodable {
    public var totalCount: Int?
    public var ownedCount: Int?
}
