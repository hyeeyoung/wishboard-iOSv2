//
//  GetRefundDataSharingConsentUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public protocol GetRefundDataSharingConsentUseCaseInterface {
    func execute() async throws -> RefundDataSharingConsentResponse
}

/// 이용 기록 제공 동의가 필요한지 조회
public class GetRefundDataSharingConsentUseCase: GetRefundDataSharingConsentUseCaseInterface {
    private let repository: UserRepositoryInterface

    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }

    public func execute() async throws -> RefundDataSharingConsentResponse {
        return try await self.repository.getRefundDataSharingConsent()
    }
}
