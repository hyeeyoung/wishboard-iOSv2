//
//  ItemInfoV3Response.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// v3 아이템 응답.
///
/// v2(`WishListResponse`) 와 같은 필드에 **컬렉션 정보 두 개**가 더해진 형태입니다.
/// 컬렉션 안의 폴더에 담긴 아이템이 아니면 둘 다 nil 입니다.
public struct ItemInfoV3Response: Decodable {
    public var id: Int?
    public var userId: Int?
    public var folderId: Int?
    public var folderName: String?
    /// 이 아이템이 담긴 폴더가 속한 컬렉션. 최상위 폴더면 nil 입니다.
    public var collectionId: Int?
    /// 이 아이템이 담긴 폴더가 속한 컬렉션 이름. 최상위 폴더면 nil 입니다.
    public var collectionName: String?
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
    /// ISO 4217 통화 코드. 보내지 않고 등록한 아이템은 KRW 로 저장됩니다.
    public var itemCurrency: String?
}
