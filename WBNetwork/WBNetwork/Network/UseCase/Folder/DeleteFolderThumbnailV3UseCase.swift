//
//  DeleteFolderThumbnailV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더 대표 사진 해제. 컬렉션 안 폴더는 구독이 없으면 403 입니다.
public protocol DeleteFolderThumbnailV3UseCaseInterface {
    func execute(folderId: Int) async throws -> FolderThumbnailResponse
}

public class DeleteFolderThumbnailV3UseCase: DeleteFolderThumbnailV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(folderId: Int) async throws -> FolderThumbnailResponse {
        return try await self.repository.deleteFolderThumbnail(folderId: folderId)
    }
}
