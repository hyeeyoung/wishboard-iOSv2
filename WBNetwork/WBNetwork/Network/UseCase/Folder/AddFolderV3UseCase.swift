//
//  AddFolderV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더·컬렉션 만들기.
///
/// 컬렉션과 컬렉션 안 폴더는 구독이 없으면 403, 같은 위치에 이름이 겹치면 409 입니다.
public protocol AddFolderV3UseCaseInterface {
    func execute(request: CreateFolderV3Request) async throws -> FolderV3Response
}

public class AddFolderV3UseCase: AddFolderV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(request: CreateFolderV3Request) async throws -> FolderV3Response {
        return try await self.repository.addFolder(request: request)
    }
}
