//
//  GetMembershipPaymentDetailUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 결제 내역 상세.
///
/// 본인 것이 아니거나 지금 빌드에서 볼 수 없는 결제면 404 입니다.
public protocol GetMembershipPaymentDetailUseCaseInterface {
    func execute(id: Int) async throws -> MembershipPaymentDetailResponse
}

public class GetMembershipPaymentDetailUseCase: GetMembershipPaymentDetailUseCaseInterface {
    private let repository: UserRepositoryInterface
    
    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }
    
    public func execute(id: Int) async throws -> MembershipPaymentDetailResponse {
        return try await self.repository.getMembershipPaymentDetail(id: id)
    }
}
