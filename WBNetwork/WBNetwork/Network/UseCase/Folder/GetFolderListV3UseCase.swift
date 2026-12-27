//
//  GetFolderListV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 페이징 없는 폴더·컬렉션 목록. (아이템 담기, 폴더 순서 정렬)
///
/// 아이템 담기 화면에서는 `hidden` 이 true 인 것을 숨기고,
/// 폴더 순서 정렬 화면에서는 그대로 보여 줍니다.
public protocol GetFolderListV3UseCaseInterface {
    func execute(order: FolderOrder?) async throws -> [FolderOrCollectionInfo]
}

public class GetFolderListV3UseCase: GetFolderListV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(order: FolderOrder? = nil) async throws -> [FolderOrCollectionInfo] {
        return try await self.repository.getFolderList(order: order)
    }
}
