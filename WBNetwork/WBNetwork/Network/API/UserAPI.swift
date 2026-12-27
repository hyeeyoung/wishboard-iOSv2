//
//  UserAPI.swift
//  WBNetwork
//
//  Created by gomin on 8/24/24.
//

import Foundation
import Moya
import Core

/// 탈퇴 피드백 등록 요청
///
/// `detail` 은 직접 입력이 필요한 사유에서만 보냅니다.
/// 그 외의 사유에 빈 문자열이라도 함께 보내면 400 입니다.
public struct WithdrawalFeedbackRequest {
    /// 탈퇴 사유 목록 조회에서 받은 code
    public let reason: String
    /// 직접 입력 내용. 앞뒤 공백은 서버에서 제거합니다.
    public let detail: String?

    public init(reason: String, detail: String? = nil) {
        self.reason = reason
        self.detail = detail
    }
}

/// 구매 검증 요청. 스토어에 따라 보내는 값이 다릅니다.
public enum VerifyMembershipRequest {
    /// Apple: StoreKit 거래의 `transactionId`
    case apple(transactionId: String)
    /// Google: 구매 토큰과 상품 ID
    case google(purchaseToken: String, productId: String)

    var store: String {
        switch self {
        case .apple: return "APPLE"
        case .google: return "GOOGLE"
        }
    }
}

public enum UserAPI {
    /// 유저 정보 조회
    case getUserInfo
    /// 알림 토글 수정
    case updatePushState(state: Bool)
    /// 유저 탈퇴
    case deleteUser
    /// 유저 정보 수정
    case modifyProfile(profileImg: Data?, nickname: String?)
    /// 비밀번호 변경
    case modifyPassword(password: String)
    /// 탈퇴 사유 목록 조회
    case getWithdrawalReasons
    /// 탈퇴 피드백 등록
    case postWithdrawalFeedback(request: WithdrawalFeedbackRequest)

    /// 환불 심사용 이용 기록 제공 동의가 필요한지 조회
    case getRefundDataSharingConsent

    /// 환불 심사용 이용 기록 제공 동의·미동의 저장
    ///
    /// `version` 은 시트에 실제로 보여 준 콜아웃 버전입니다.
    case updateRefundDataSharingConsent(agreed: Bool, version: String)

    /// 무료 체험을 막는 구매 옵션 서명 발급 (iOS 전용)
    case postAppleTrialSignature(productId: String, appTransactionId: String)

    /// 구매 검증
    ///
    /// 성공하면 갱신된 구독 상태가 그대로 내려와, `/user` 를 한 번 더 부를 필요가 없습니다.
    /// 409 는 그 거래가 **다른 위시보드 계정에 이미 묶여 있다**는 뜻이고,
    /// 사유는 응답 본문의 `message` 에 담겨 옵니다.
    case postMembershipVerify(request: VerifyMembershipRequest)

    /// 결제 내역 목록
    ///
    /// 환불은 따로 한 줄이 생기지 않고 원래 결제의 `status` 가 바뀝니다.
    case getMembershipPayments(page: Int, size: Int)

    /// 결제 내역 상세
    ///
    /// 본인 것이 아니거나 지금 빌드에서 볼 수 없는 결제면 404 입니다.
    case getMembershipPaymentDetail(id: Int)
}

extension UserAPI: TargetType, AccessTokenAuthorizable {
    public var baseURL: URL {
        return URL(string: "\(NetworkMacro.BaseURL)/user")!
    }
    
    public var path: String {
        switch self {
        case .getUserInfo:
            return ""
        case .updatePushState(let state):
            let path = state ? "true" : "false"
            return "push-state/\(path)"
        case .deleteUser:
            return ""
        case .modifyProfile:
            return ""
        case .modifyPassword:
            return "/re-passwd"
        case .getWithdrawalReasons:
            return "/withdrawal-reasons"
        case .postWithdrawalFeedback:
            return "/withdrawal-feedback"
        case .getRefundDataSharingConsent, .updateRefundDataSharingConsent:
            return "/consents/refund-data-sharing"
        case .postAppleTrialSignature:
            return "/membership/apple/trial-signature"
        case .postMembershipVerify:
            return "/membership/verify"
        case .getMembershipPayments:
            return "/membership/payments"
        case .getMembershipPaymentDetail(let id):
            return "/membership/payments/\(id)"
        }
    }

    public var method: Moya.Method {
        switch self {
        case .getUserInfo:
            return .get
        case.updatePushState:
            return .put
        case .deleteUser:
            return .delete
        case .modifyProfile:
            return .put
        case .modifyPassword:
            return .put
        case .getWithdrawalReasons:
            return .get
        case .postWithdrawalFeedback:
            return .post
        case .getRefundDataSharingConsent:
            return .get
        case .updateRefundDataSharingConsent:
            return .put
        case .postAppleTrialSignature:
            return .post
        case .postMembershipVerify:
            return .post
        case .getMembershipPayments, .getMembershipPaymentDetail:
            return .get
        }
    }

    public var task: Moya.Task {
        var parameters: [String: Any] = [:]
        
        switch self {
        case .getUserInfo:
            parameters = [:]
        case .modifyProfile(let profilImg, let nickname):
            let formData = makeMultipartFormData(profileImg: profilImg, nickname: nickname)
            return .uploadMultipart(formData)
        case .modifyPassword(let password):
            parameters = ["newPassword": password]
        case .updateRefundDataSharingConsent(let agreed, let version):
            parameters = ["agreed": agreed, "version": version]
        case .postAppleTrialSignature(let productId, let appTransactionId):
            parameters = ["productId": productId, "appTransactionId": appTransactionId]
        case .postMembershipVerify(let request):
            parameters = ["store": request.store]
            switch request {
            case .apple(let transactionId):
                parameters["transactionId"] = transactionId
            case .google(let purchaseToken, let productId):
                parameters["purchaseToken"] = purchaseToken
                parameters["productId"] = productId
            }
        case .getMembershipPayments(let page, let size):
            // 서버가 Spring 의 Pageable 을 그대로 받아 Swagger 에는 객체 하나로 보이지만,
            // 실제로는 다른 목록 API 와 같은 쿼리 파라미터입니다.
            parameters = ["page": page, "size": size]
        case .postWithdrawalFeedback(let request):
            parameters = ["reason": request.reason]
            // 직접 입력이 필요한 사유에만 담습니다. 빈 문자열이라도 함께 보내면 400 입니다.
            if let detail = request.detail {
                parameters["detail"] = detail
            }
        default:
            parameters = [:]
        }
        
        let encoding: ParameterEncoding = self.method == .post || self.method == .put ? JSONEncoding.default : URLEncoding.default
        return .requestParameters(parameters: parameters, encoding: encoding)
    }

    public var headers: [String : String]? {
        return NetworkMacro.DeviceInfoHeader
    }
    
    public var authorizationType: Moya.AuthorizationType? {
        return .bearer
    }
    
    public var validationType: ValidationType {
        return .successCodes
    }
    
    func makeMultipartFormData(profileImg: Data?, nickname: String?) -> [Moya.MultipartFormData] {
        var formData: [Moya.MultipartFormData] = []
        
        var requestBody: [String: Any] = [
            "nickname": nickname
        ]

        // JSON 직렬화 → MultipartFormData
        if let jsonData = try? JSONSerialization.data(withJSONObject: requestBody, options: []) {
            let requestPart = MultipartFormData(provider: .data(jsonData), name: "request", mimeType: "application/json")
            formData.append(requestPart)
        }

        // 이미지
        if let image = profileImg {
            let imageData = MultipartFormData(
                provider: .data(image),
                name: "profileImage",
                fileName: "profile.jpeg",
                mimeType: "image/jpeg"
            )
            formData.append(imageData)
        }

        return formData
   }
}
