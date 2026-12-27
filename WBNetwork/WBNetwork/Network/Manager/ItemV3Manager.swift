//
//  ItemV3Manager.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public final class ItemV3Manager {
    public static let shared = ItemV3Manager()

    public func getItemDetail(id: Int) async throws -> ItemInfoV3Response {
        return try await API.ItemV3.request(.getItemDetail(id: id))
    }
    public func addItem(type: AddItemType, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await API.ItemV3.request(.addItem(type: type, item: item))
    }
    public func modifyItem(id: Int, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await API.ItemV3.request(.modifyItem(id: id, item: item))
    }
    public func modifyItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await API.ItemV3.request(.modifyItemFolder(itemId: itemId, folderId: folderId))
    }
    public func removeItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await API.ItemV3.request(.removeItemFolder(itemId: itemId, folderId: folderId))
    }
    /// 가져올 게 없으면 서버가 204 를 내려 주고, 그때는 nil 입니다.
    public func parseItemUrl(link: String) async throws -> ItemParseResponse? {
        return try await API.ItemV3.requestAllowingNoContent(.parseItemUrl(link: link))
    }
    public func removeItemsFromFolderBulk(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse {
        return try await API.ItemV3.request(.removeItemsFromFolderBulk(request: request))
    }
}
