//
//  RemoveItemsFromFolderBulkV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더에서 아이템 일괄 제거. 아이템과 폴더는 지워지지 않습니다.
public protocol RemoveItemsFromFolderBulkV3UseCaseInterface {
    func execute(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse
}

public class RemoveItemsFromFolderBulkV3UseCase: RemoveItemsFromFolderBulkV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse {
        return try await self.repository.removeItemsFromFolderBulk(request: request)
    }
}
