//
//  UpdateRefundDataSharingConsentUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public protocol UpdateRefundDataSharingConsentUseCaseInterface {
    func execute(agreed: Bool, version: String) async throws -> EmptyResponse
}

/// 이용 기록 제공 동의·미동의 저장
///
/// 시트의 '동의하기'(`agreed = true`)·'동의 안 함'(`agreed = false`) 에 씁니다.
/// `version` 은 **시트에 실제로 보여 준** 콜아웃 버전입니다.
public class UpdateRefundDataSharingConsentUseCase: UpdateRefundDataSharingConsentUseCaseInterface {
    private let repository: UserRepositoryInterface

    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }

    public func execute(agreed: Bool, version: String) async throws -> EmptyResponse {
        return try await self.repository.updateRefundDataSharingConsent(agreed: agreed, version: version)
    }
}
