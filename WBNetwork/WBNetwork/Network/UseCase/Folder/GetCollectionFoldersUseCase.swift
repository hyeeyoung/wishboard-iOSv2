//
//  GetCollectionFoldersUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 컬렉션 안의 폴더 목록. 구독이 끝난 사람도 조회할 수 있습니다.
public protocol GetCollectionFoldersUseCaseInterface {
    func execute(collectionId: Int, page: Int, size: Int) async throws -> CollectionFoldersResponse
}

public class GetCollectionFoldersUseCase: GetCollectionFoldersUseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(collectionId: Int, page: Int = 0, size: Int = 10) async throws -> CollectionFoldersResponse {
        return try await self.repository.getCollectionFolders(collectionId: collectionId, page: page, size: size)
    }
}
