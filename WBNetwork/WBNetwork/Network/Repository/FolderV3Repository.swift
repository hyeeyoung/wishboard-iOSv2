//
//  FolderV3Repository.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public protocol FolderV3RepositoryInterface {
    func getFolders(order: FolderOrder?, page: Int, size: Int) async throws -> CommonPaginationResponse<[FolderOrCollection]>
    func getCollectionFolders(collectionId: Int, page: Int, size: Int) async throws -> CollectionFoldersResponse
    func getFolderList(order: FolderOrder?) async throws -> [FolderOrCollectionInfo]
    func addFolder(request: CreateFolderV3Request) async throws -> FolderV3Response
    func modifyFolder(id: Int, request: UpdateFolderV3Request) async throws -> FolderV3Response
    func reorderFolders(items: [FolderOrderItem]) async throws -> EmptyResponse
    func deleteFolder(id: Int, type: FolderEntryType) async throws -> EmptyResponse
    func getFolderItemList(folderId: Int, page: Int, size: Int, itemStatus: ItemStatusType?) async throws -> CommonPaginationResponse<[WishListResponse]>
    func getFolderThumbnailImages(folderId: Int, page: Int, size: Int) async throws -> CommonPaginationResponse<[FolderThumbnailImageResponse]>
    func setFolderThumbnail(folderId: Int, itemImageId: Int) async throws -> FolderThumbnailResponse
    func deleteFolderThumbnail(folderId: Int) async throws -> FolderThumbnailResponse
}

public final class FolderV3Repository: FolderV3RepositoryInterface {
    public init() { }

    public func getFolders(order: FolderOrder? = nil, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderOrCollection]> {
        return try await FolderV3Manager.shared.getFolders(order: order, page: page, size: size)
    }
    public func getCollectionFolders(collectionId: Int, page: Int = 0, size: Int = 10) async throws -> CollectionFoldersResponse {
        return try await FolderV3Manager.shared.getCollectionFolders(collectionId: collectionId, page: page, size: size)
    }
    public func getFolderList(order: FolderOrder? = nil) async throws -> [FolderOrCollectionInfo] {
        return try await FolderV3Manager.shared.getFolderList(order: order)
    }
    public func addFolder(request: CreateFolderV3Request) async throws -> FolderV3Response {
        return try await FolderV3Manager.shared.addFolder(request: request)
    }
    public func modifyFolder(id: Int, request: UpdateFolderV3Request) async throws -> FolderV3Response {
        return try await FolderV3Manager.shared.modifyFolder(id: id, request: request)
    }
    public func reorderFolders(items: [FolderOrderItem]) async throws -> EmptyResponse {
        return try await FolderV3Manager.shared.reorderFolders(items: items)
    }
    public func deleteFolder(id: Int, type: FolderEntryType) async throws -> EmptyResponse {
        return try await FolderV3Manager.shared.deleteFolder(id: id, type: type)
    }
    public func getFolderItemList(folderId: Int, page: Int = 0, size: Int = 10, itemStatus: ItemStatusType? = nil) async throws -> CommonPaginationResponse<[WishListResponse]> {
        return try await FolderV3Manager.shared.getFolderItemList(folderId: folderId, page: page, size: size, itemStatus: itemStatus)
    }
    public func getFolderThumbnailImages(folderId: Int, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderThumbnailImageResponse]> {
        return try await FolderV3Manager.shared.getFolderThumbnailImages(folderId: folderId, page: page, size: size)
    }
    public func setFolderThumbnail(folderId: Int, itemImageId: Int) async throws -> FolderThumbnailResponse {
        return try await FolderV3Manager.shared.setFolderThumbnail(folderId: folderId, itemImageId: itemImageId)
    }
    public func deleteFolderThumbnail(folderId: Int) async throws -> FolderThumbnailResponse {
        return try await FolderV3Manager.shared.deleteFolderThumbnail(folderId: folderId)
    }
}
