//
//  GetItemDetailV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템 상세. v2 응답에 `collectionId` · `collectionName` 이 더해진 형태입니다.
public protocol GetItemDetailV3UseCaseInterface {
    func execute(id: Int) async throws -> ItemInfoV3Response
}

public class GetItemDetailV3UseCase: GetItemDetailV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(id: Int) async throws -> ItemInfoV3Response {
        return try await self.repository.getItemDetail(id: id)
    }
}
