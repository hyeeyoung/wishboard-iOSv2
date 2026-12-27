//
//  ModifyItemV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템 수정.
///
/// `version` 과 `imageChanged` 를 반드시 담아야 하고, `version` 이 서버와 다르면 409 입니다.
/// 구독 없이 컬렉션 안 폴더로 옮기면 403 입니다.
public protocol ModifyItemV3UseCaseInterface {
    func execute(id: Int, item: RequestItemV3DTO) async throws -> ItemInfoV3Response
}

public class ModifyItemV3UseCase: ModifyItemV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(id: Int, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await self.repository.modifyItem(id: id, item: item)
    }
}
