//
//  GetFolderThumbnailImagesV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더 대표 사진 후보 이미지.
public protocol GetFolderThumbnailImagesV3UseCaseInterface {
    func execute(folderId: Int, page: Int, size: Int) async throws -> CommonPaginationResponse<[FolderThumbnailImageResponse]>
}

public class GetFolderThumbnailImagesV3UseCase: GetFolderThumbnailImagesV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(folderId: Int, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderThumbnailImageResponse]> {
        return try await self.repository.getFolderThumbnailImages(folderId: folderId, page: page, size: size)
    }
}
