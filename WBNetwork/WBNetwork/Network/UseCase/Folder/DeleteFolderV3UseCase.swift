//
//  DeleteFolderV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더·컬렉션 삭제.
///
/// 컬렉션을 지우면 **안의 폴더도 모두** 지워집니다. 아이템은 폴더 미지정으로 남습니다.
/// 구독이 끝나도 지울 수 있습니다.
public protocol DeleteFolderV3UseCaseInterface {
    func execute(id: Int, type: FolderEntryType) async throws -> EmptyResponse
}

public class DeleteFolderV3UseCase: DeleteFolderV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(id: Int, type: FolderEntryType) async throws -> EmptyResponse {
        return try await self.repository.deleteFolder(id: id, type: type)
    }
}
