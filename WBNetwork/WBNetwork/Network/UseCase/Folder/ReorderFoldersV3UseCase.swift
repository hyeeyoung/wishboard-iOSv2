//
//  ReorderFoldersV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더·컬렉션 순서 정렬.
///
/// 최상위에 있는 것 **전부**를 원하는 순서대로 보냅니다. 구독이 끝나도 바꿀 수 있습니다.
public protocol ReorderFoldersV3UseCaseInterface {
    func execute(items: [FolderOrderItem]) async throws -> EmptyResponse
}

public class ReorderFoldersV3UseCase: ReorderFoldersV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(items: [FolderOrderItem]) async throws -> EmptyResponse {
        return try await self.repository.reorderFolders(items: items)
    }
}
