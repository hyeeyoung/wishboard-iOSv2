//
//  GetAppleTrialSignatureUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

public protocol GetAppleTrialSignatureUseCaseInterface {
    func execute(productId: String, appTransactionId: String) async throws -> AppleTrialSignatureResponse
}

/// 무료 체험을 막는 구매 옵션 서명 발급
///
/// **구매 직전에** 부르고, 받은 값은 그 구매 한 번에만 씁니다.
/// 실패하면 구매를 진행하면 안 됩니다. 서명 없이 결제하면 체험을 쓴 계정에도
/// Apple 이 체험을 줄 수 있습니다.
public class GetAppleTrialSignatureUseCase: GetAppleTrialSignatureUseCaseInterface {
    private let repository: UserRepositoryInterface

    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }

    public func execute(productId: String, appTransactionId: String) async throws -> AppleTrialSignatureResponse {
        return try await self.repository.getAppleTrialSignature(productId: productId,
                                                                appTransactionId: appTransactionId)
    }
}
