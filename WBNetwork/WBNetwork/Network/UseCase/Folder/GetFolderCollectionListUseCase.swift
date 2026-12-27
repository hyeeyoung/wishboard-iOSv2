//
//  GetFolderCollectionListUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더 탭 목록. 폴더와 컬렉션이 한 배열에 섞여 내려옵니다.
///
/// **폴더 ID 와 컬렉션 ID 는 겹칠 수 있으므로** `type` 과 `id` 를 함께 키로 쓰세요.
public protocol GetFolderCollectionListUseCaseInterface {
    func execute(order: FolderOrder?, page: Int, size: Int) async throws -> CommonPaginationResponse<[FolderOrCollection]>
}

public class GetFolderCollectionListUseCase: GetFolderCollectionListUseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(order: FolderOrder? = nil, page: Int = 0, size: Int = 10) async throws -> CommonPaginationResponse<[FolderOrCollection]> {
        return try await self.repository.getFolders(order: order, page: page, size: size)
    }
}
