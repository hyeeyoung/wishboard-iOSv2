//
//  UserManager.swift
//  WBNetwork
//
//  Created by gomin on 8/24/24.
//

import Foundation

public final class UserAPIManager {
    public static let shared = UserAPIManager()
    
    public func getUserInfo() async throws -> UserInfoResponse {
        return try await API.User.request(.getUserInfo)
    }
    
    public func updatePushState(state: Bool) async throws -> EmptyResponse {
        return try await API.User.request(.updatePushState(state: state))
    }
    
    public func deleteUser() async throws -> EmptyResponse {
        return try await API.User.request(.deleteUser)
    }
    
    public func getWithdrawalReasons() async throws -> [WithdrawalReasonResponse] {
        return try await API.User.request(.getWithdrawalReasons)
    }
    
    public func postWithdrawalFeedback(request: WithdrawalFeedbackRequest) async throws -> EmptyResponse {
        return try await API.User.request(.postWithdrawalFeedback(request: request))
    }

    public func getRefundDataSharingConsent() async throws -> RefundDataSharingConsentResponse {
        return try await API.User.request(.getRefundDataSharingConsent)
    }

    public func updateRefundDataSharingConsent(agreed: Bool, version: String) async throws -> EmptyResponse {
        return try await API.User.request(.updateRefundDataSharingConsent(agreed: agreed, version: version))
    }

    public func getAppleTrialSignature(productId: String,
                                       appTransactionId: String) async throws -> AppleTrialSignatureResponse {
        return try await API.User.request(.postAppleTrialSignature(productId: productId,
                                                                   appTransactionId: appTransactionId))
    }
    
    public func modifyProfile(profileImg: Data?, nickname: String?) async throws -> EmptyResponse {
        return try await API.User.request(.modifyProfile(profileImg: profileImg, nickname: nickname))
    }
    
    public func modifyPassword(password: String) async throws -> EmptyResponse {
        return try await API.User.request(.modifyPassword(password: password))
    }
}
