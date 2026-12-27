//
//  ParseItemUrlV3UseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 아이템 파싱. 가져올 게 없으면 서버가 204 를 주고, 그때는 nil 입니다.
public protocol ParseItemUrlV3UseCaseInterface {
    func execute(link: String) async throws -> ItemParseResponse?
}

public class ParseItemUrlV3UseCase: ParseItemUrlV3UseCaseInterface {
    private let repository: ItemV3RepositoryInterface
    
    public init(repository: ItemV3RepositoryInterface = ItemV3Repository()) {
        self.repository = repository
    }
    
    public func execute(link: String) async throws -> ItemParseResponse? {
        return try await self.repository.parseItemUrl(link: link)
    }
}
