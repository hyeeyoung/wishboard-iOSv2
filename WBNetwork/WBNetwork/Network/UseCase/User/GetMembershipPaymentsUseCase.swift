//
//  GetMembershipPaymentsUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 결제 내역 목록.
///
/// 한 쪽 기본값이 **20** 으로, 다른 목록 API(10) 와 다릅니다.
/// 환불은 따로 한 줄이 생기지 않고 원래 결제의 `status` 가 `REFUNDED` 로 바뀝니다.
public protocol GetMembershipPaymentsUseCaseInterface {
    func execute(page: Int, size: Int) async throws -> CommonPaginationResponse<[MembershipPaymentResponse]>
}

public class GetMembershipPaymentsUseCase: GetMembershipPaymentsUseCaseInterface {
    private let repository: UserRepositoryInterface
    
    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }
    
    public func execute(page: Int = 0, size: Int = 20) async throws -> CommonPaginationResponse<[MembershipPaymentResponse]> {
        return try await self.repository.getMembershipPayments(page: page, size: size)
    }
}
