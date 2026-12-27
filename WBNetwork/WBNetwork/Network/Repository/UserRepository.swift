//
//  UserRepository.swift
//  WBNetwork
//
//  Created by gomin on 8/24/24.
//

import Foundation

public protocol UserRepositoryInterface {
    func getUserInfo() async throws -> UserInfoResponse
    func updatePushState(state: Bool) async throws -> EmptyResponse
    func deleteUser() async throws -> EmptyResponse
    func getWithdrawalReasons() async throws -> [WithdrawalReasonResponse]
    func postWithdrawalFeedback(request: WithdrawalFeedbackRequest) async throws -> EmptyResponse
    func getRefundDataSharingConsent() async throws -> RefundDataSharingConsentResponse
    func updateRefundDataSharingConsent(agreed: Bool, version: String) async throws -> EmptyResponse
    func getAppleTrialSignature(productId: String, appTransactionId: String) async throws -> AppleTrialSignatureResponse
    func modifyProfile(profileImg: Data?, nickname: String?) async throws -> EmptyResponse
    func modifyPassword(password: String) async throws -> EmptyResponse
    func verifyMembership(request: VerifyMembershipRequest) async throws -> MembershipResponse
    func getMembershipPayments(page: Int, size: Int) async throws -> CommonPaginationResponse<[MembershipPaymentResponse]>
    func getMembershipPaymentDetail(id: Int) async throws -> MembershipPaymentDetailResponse
}

public final class UserRepository: UserRepositoryInterface {
    public init() { }
    
    public func getUserInfo() async throws -> UserInfoResponse {
        return try await UserAPIManager.shared.getUserInfo()
    }
    
    public func updatePushState(state: Bool) async throws -> EmptyResponse {
        return try await UserAPIManager.shared.updatePushState(state: state)
    }
    
    public func deleteUser() async throws -> EmptyResponse {
        return try await UserAPIManager.shared.deleteUser()
    }
    
    public func getWithdrawalReasons() async throws -> [WithdrawalReasonResponse] {
        return try await UserAPIManager.shared.getWithdrawalReasons()
    }
    
    public func postWithdrawalFeedback(request: WithdrawalFeedbackRequest) async throws -> EmptyResponse {
        return try await UserAPIManager.shared.postWithdrawalFeedback(request: request)
    }

    public func getRefundDataSharingConsent() async throws -> RefundDataSharingConsentResponse {
        return try await UserAPIManager.shared.getRefundDataSharingConsent()
    }

    public func updateRefundDataSharingConsent(agreed: Bool, version: String) async throws -> EmptyResponse {
        return try await UserAPIManager.shared.updateRefundDataSharingConsent(agreed: agreed, version: version)
    }

    public func getAppleTrialSignature(productId: String,
                                       appTransactionId: String) async throws -> AppleTrialSignatureResponse {
        return try await UserAPIManager.shared.getAppleTrialSignature(productId: productId,
                                                                      appTransactionId: appTransactionId)
    }
    
    public func modifyProfile(profileImg: Data?, nickname: String?) async throws -> EmptyResponse {
        return try await UserAPIManager.shared.modifyProfile(profileImg: profileImg, nickname: nickname)
    }
    
    public func modifyPassword(password: String) async throws -> EmptyResponse {
        return try await UserAPIManager.shared.modifyPassword(password: password)
    }

    public func verifyMembership(request: VerifyMembershipRequest) async throws -> MembershipResponse {
        return try await UserAPIManager.shared.verifyMembership(request: request)
    }

    public func getMembershipPayments(page: Int = 0, size: Int = 20) async throws -> CommonPaginationResponse<[MembershipPaymentResponse]> {
        return try await UserAPIManager.shared.getMembershipPayments(page: page, size: size)
    }

    public func getMembershipPaymentDetail(id: Int) async throws -> MembershipPaymentDetailResponse {
        return try await UserAPIManager.shared.getMembershipPaymentDetail(id: id)
    }
}
