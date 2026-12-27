//
//  VerifyMembershipUseCase.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 구매 검증.
///
/// 성공하면 갱신된 구독 상태가 그대로 내려와 `/user` 를 한 번 더 부를 필요가 없습니다.
/// **409 는 그 거래가 다른 위시보드 계정에 이미 묶여 있다는 뜻**이고,
/// 사유는 실패 응답의 `apiError?.message` 에 담겨 옵니다.
public protocol VerifyMembershipUseCaseInterface {
    func execute(request: VerifyMembershipRequest) async throws -> MembershipResponse
}

public class VerifyMembershipUseCase: VerifyMembershipUseCaseInterface {
    private let repository: UserRepositoryInterface
    
    public init(repository: UserRepositoryInterface = UserRepository()) {
        self.repository = repository
    }
    
    public func execute(request: VerifyMembershipRequest) async throws -> MembershipResponse {
        return try await self.repository.verifyMembership(request: request)
    }
}
