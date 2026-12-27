//
//  AddItemV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템 등록.
///
/// 구독 없이 컬렉션 안 폴더에 담으면 403 입니다.
/// `itemCurrency` 를 보내지 않으면 서버가 KRW 로 저장합니다.
public protocol AddItemV3UseCaseInterface {
    func execute(type: AddItemType, item: RequestItemV3DTO) async throws -> ItemInfoV3Response
}

public class AddItemV3UseCase: AddItemV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(type: AddItemType, item: RequestItemV3DTO) async throws -> ItemInfoV3Response {
        return try await self.repository.addItem(type: type, item: item)
    }
}
