//
//  RemoveItemsFromFolderBulkV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더에서 아이템 일괄 제거. 아이템과 폴더는 지워지지 않습니다.
public protocol RemoveItemsFromFolderBulkV3UseCaseInterface {
    func execute(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse
}

public class RemoveItemsFromFolderBulkV3UseCase: RemoveItemsFromFolderBulkV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    /// 선택한 아이템을 폴더에서 한 번에 뺍니다. 아이템 자체는 지워지지 않습니다.
    ///
    /// itemIds 가 한 요청의 최대 개수(500)를 넘으면 나눠서 순서대로 호출합니다.
    /// 도중에 실패하면 그때까지 처리된 id 를 담은 `BulkItemsPartialFailureError` 를 던집니다.
    /// 화면이 어디까지 빠졌는지 알아야 목록을 맞게 되돌릴 수 있기 때문입니다.
    ///
    /// v2 `RemoveItemsFromFolderBulkUseCase` 와 같은 동작입니다. 주소만 v3 로 갑니다.
    public func execute(request: BulkRemoveItemsFromFolderRequest) async throws -> EmptyResponse {
        let requests = request.chunked()
        guard requests.count > 1 else {
            return try await self.repository.removeItemsFromFolderBulk(request: request)
        }

        var processedItemIds: [Int] = []
        for chunk in requests {
            do {
                _ = try await self.repository.removeItemsFromFolderBulk(request: chunk)
                processedItemIds.append(contentsOf: chunk.itemIds ?? [])
            } catch {
                throw BulkItemsPartialFailureError(processedItemIds: processedItemIds, underlying: error)
            }
        }
        return EmptyResponse()
    }
}
