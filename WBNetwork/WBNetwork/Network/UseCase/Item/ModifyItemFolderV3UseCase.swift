//
//  ModifyItemFolderV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템의 폴더 지정.
///
/// 구독 없이 컬렉션 안 폴더로 지정하면 403 입니다.
/// 이미 담긴 폴더 그대로 보내는 것은 허용됩니다.
public protocol ModifyItemFolderV3UseCaseInterface {
    func execute(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response
}

public class ModifyItemFolderV3UseCase: ModifyItemFolderV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(itemId: Int, folderId: Int) async throws -> ItemInfoV3Response {
        return try await self.repository.modifyItemFolder(itemId: itemId, folderId: folderId)
    }
}
