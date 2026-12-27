//
//  FolderV3Manager.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public final class FolderV3Manager {
    public static let shared = FolderV3Manager()

    public func getFolders(order: FolderOrder? = nil, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderOrCollection]> {
        return try await API.FolderV3.requestRaw(.getFolders(order: order, page: page, size: size))
    }
    public func getCollectionFolders(collectionId: Int, page: Int = 0, size: Int = 10) async throws -> CollectionFoldersResponse {
        return try await API.FolderV3.request(.getCollectionFolders(collectionId: collectionId, page: page, size: size))
    }
    public func getFolderList(order: FolderOrder? = nil) async throws -> [FolderOrCollectionInfo] {
        return try await API.FolderV3.request(.getFolderList(order: order))
    }
    public func addFolder(request: CreateFolderV3Request) async throws -> FolderV3Response {
        return try await API.FolderV3.request(.addFolder(request: request))
    }
    public func modifyFolder(id: Int, request: UpdateFolderV3Request) async throws -> FolderV3Response {
        return try await API.FolderV3.request(.modifyFolder(id: id, request: request))
    }
    public func reorderFolders(items: [FolderOrderItem]) async throws -> EmptyResponse {
        return try await API.FolderV3.request(.reorderFolders(items: items))
    }
    public func deleteFolder(id: Int, type: FolderEntryType) async throws -> EmptyResponse {
        return try await API.FolderV3.request(.deleteFolder(id: id, type: type))
    }
    public func getFolderItemList(folderId: Int, page: Int = 0, size: Int = 10, itemStatus: ItemStatusType? = nil) async throws -> CommonPaginationResponse<[WishListResponse]> {
        return try await API.FolderV3.requestRaw(.getFolderItemList(folderId: folderId, page: page, size: size, itemStatus: itemStatus))
    }
    public func getFolderThumbnailImages(folderId: Int, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderThumbnailImageResponse]> {
        return try await API.FolderV3.requestRaw(.getFolderThumbnailImages(folderId: folderId, page: page, size: size))
    }
    public func setFolderThumbnail(folderId: Int, itemImageId: Int) async throws -> FolderThumbnailResponse {
        return try await API.FolderV3.request(.setFolderThumbnail(folderId: folderId, itemImageId: itemImageId))
    }
    public func deleteFolderThumbnail(folderId: Int) async throws -> FolderThumbnailResponse {
        return try await API.FolderV3.request(.deleteFolderThumbnail(folderId: folderId))
    }
}
