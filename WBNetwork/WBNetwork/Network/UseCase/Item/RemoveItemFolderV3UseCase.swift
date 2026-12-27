//
//  RemoveItemFolderV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템의 폴더 지정 해제. 폴더에서 빼는 것은 **구독이 없어도 됩니다.**
public protocol RemoveItemFolderV3UseCaseInterface {
    func execute(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response
}

public class RemoveItemFolderV3UseCase: RemoveItemFolderV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await self.repository.removeItemFolder(itemId: itemId, folderId: folderId)
    }
}
