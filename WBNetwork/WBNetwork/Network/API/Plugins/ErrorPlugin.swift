//
//  ErrorPlugin.swift
//  WishboardV2
//
//  Created by gomin on 8/3/24.
//

import Foundation
import Moya
import Alamofire
import Core

public class ErrorPlugin: PluginType {
    var lastNetworkError: AFError? // 이전에 발생한 네트워크 에러를 저장할 변수
    
    public func didReceive(_ result: Swift.Result<Response, MoyaError>, target: TargetType) {
        // 점검 응답이면 다른 처리보다 먼저 알립니다.
        // 화면 쪽 catch 보다 플러그인이 먼저 불리므로, 여기서 켠 상태로 오류 스낵바를 막을 수 있습니다.
        if self.handleMaintenance(result) { return }

        switch result {
        case .failure(let error):
            if let code = error.response?.statusCode {
                switch code {
                // Internal Server Error
                case 500:
                    NotificationCenter.default.post(name: .ShowSnackBar, object: nil, userInfo: ["SnackBarType": SnackBarType.errorMessage])
                    break
                // No Data
                case 400:
                    break
                // 업데이트 관련
                case 426:
                    break
                // 유저 상태 관련
                case 401:
                    self.on401Error(error)
                    break
                default:
                    break
                }
            } else {
                self.onFail(error, target: target)
            }
        case .success(_):
            break
        }
    }
    
    /// 503 + `X-Maintenance-Mode: true` 면 점검 상태를 켜고 알립니다.
    ///
    /// 여러 API 가 동시에 503 을 받아도 알림은 매번 보내고, 알럿·토스트 중복은 받는 쪽에서 막습니다.
    /// - Returns: 점검 응답이었는지
    private func handleMaintenance(_ result: Swift.Result<Response, MoyaError>) -> Bool {
        let httpResponse: HTTPURLResponse?
        switch result {
        case .success(let response): httpResponse = response.response
        case .failure(let error): httpResponse = error.response?.response
        }

        guard let httpResponse = httpResponse,
              let notice = MaintenanceNotice(response: httpResponse) else {
            return false
        }

        MaintenanceState.isActive = true
        NotificationCenter.default.post(name: .ServiceMaintenance, object: nil, userInfo: ["MaintenanceNotice": notice])
        return true
    }

    public func onFail(_ error: MoyaError, target: TargetType) {
        switch error {
        case .underlying(let afError, _):
            // AFError Code
            if let afError = afError as? AFError {
                switch afError {
                case .sessionTaskFailed(_):
                    NotificationCenter.default.post(name: .ShowSnackBar, object: nil, userInfo: ["SnackBarType": SnackBarType.errorMessage])
                    return
                case .requestRetryFailed(_, _):
                    NotificationCenter.default.post(name: .ShowSnackBar, object: nil, userInfo: ["SnackBarType": SnackBarType.errorMessage])
                    break
                default:
                    break
                }
            }
        default:
            break
        }
    }
    
    public func on401Error(_ error: MoyaError) {
        // NOT_FOUND_USER, LOGOUT_BY_DEVICE_OVERFLOW 는 TokenInterceptor.retry 에서 이미 처리됨
        // 여기서 중복 처리하면 SignOutAndShowToast 알림이 두 번 발행되어 온보딩 이동이 두 번 일어나고
        // 두 번째 이동이 첫 번째 토스트를 방해하는 버그가 발생하므로 제거
    }
    
}
