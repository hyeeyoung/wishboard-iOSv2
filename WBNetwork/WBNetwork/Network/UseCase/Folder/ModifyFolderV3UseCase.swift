//
//  ModifyFolderV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더·컬렉션 이름 수정. 이름만 바꾸더라도 `type` 을 함께 보내야 합니다.
public protocol ModifyFolderV3UseCaseInterface {
    func execute(id: Int, request: UpdateFolderV3Request) async throws -> FolderV3Response
}

public class ModifyFolderV3UseCase: ModifyFolderV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(id: Int, request: UpdateFolderV3Request) async throws -> FolderV3Response {
        return try await self.repository.modifyFolder(id: id, request: request)
    }
}
