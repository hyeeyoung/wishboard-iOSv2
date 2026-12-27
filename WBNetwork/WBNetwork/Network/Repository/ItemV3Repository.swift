//
//  ItemV3Repository.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public protocol ItemV3RepositoryInterface {
    func getItemDetail(id: Int) async throws -> ItemInfoV3Response
    func addItem(type: AddItemType, item: RequestItemV3DTO) async throws -> ItemInfoV3Response
    func modifyItem(id: Int, item: RequestItemV3DTO) async throws -> ItemInfoV3Response
    func modifyItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response
    func removeItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response
    func parseItemUrl(link: String) async throws -> ItemParseResponse?
    func removeItemsFromFolderBulk(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse
}

public final class ItemV3Repository: ItemV3RepositoryInterface {
    public init() { }

    public func getItemDetail(id: Int) async throws -> ItemInfoV3Response {
        return try await ItemV3Manager.shared.getItemDetail(id: id)
    }
    public func addItem(type: AddItemType, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await ItemV3Manager.shared.addItem(type: type, item: item)
    }
    public func modifyItem(id: Int, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await ItemV3Manager.shared.modifyItem(id: id, item: item)
    }
    public func modifyItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await ItemV3Manager.shared.modifyItemFolder(itemId: itemId, folderId: folderId)
    }
    public func removeItemFolder(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await ItemV3Manager.shared.removeItemFolder(itemId: itemId, folderId: folderId)
    }
    public func parseItemUrl(link: String) async throws -> ItemParseResponse? {
        return try await ItemV3Manager.shared.parseItemUrl(link: link)
    }
    public func removeItemsFromFolderBulk(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse {
        return try await ItemV3Manager.shared.removeItemsFromFolderBulk(request: request)
    }
}
