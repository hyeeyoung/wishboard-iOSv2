//
//  GetFolderItemListV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더 내 아이템 목록.
///
/// 응답의 `totalPrices` · `wishTotalPrices` · `ownedTotalPrices` 는 **구독이 없으면 nil**,
/// 구독 중인데 해당 아이템이 없으면 빈 배열입니다. 둘의 뜻이 다릅니다.
public protocol GetFolderItemListV3UseCaseInterface {
    func execute(folderId: Int, page: Int, size: Int, itemStatus: ItemStatusType?) async throws -> CommonPaginationResponse<[WishListResponse]>
}

public class GetFolderItemListV3UseCase: GetFolderItemListV3UseCaseInterface {
    private let repository: FolderV3RepositoryInterface
    
    public init(repository: FolderV3RepositoryInterface = FolderV3Repository()) {
        self.repository = repository
    }
    
    public func execute(folderId: Int, page: Int = 0, size: Int = 10, itemStatus: ItemStatusType? = nil) async throws -> CommonPaginationResponse<[WishListResponse]> {
        return try await self.repository.getFolderItemList(folderId: folderId, page: page, size: size, itemStatus: itemStatus)
    }
}
