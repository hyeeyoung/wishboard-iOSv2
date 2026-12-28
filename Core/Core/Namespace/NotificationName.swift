//
//  NotificationName.swift
//  Core
//
//  Created by gomin on 8/17/24.
//

import Foundation

extension Foundation.Notification.Name {
    public static let SignOut = Foundation.Notification.Name("SignOut")
    public static let ReceivedNetworkError = Foundation.Notification.Name("didReceiveUnauthorizedError")
    public static let ShowSnackBar = Foundation.Notification.Name("ShowSnackBar")
    public static let ItemUpdated = Foundation.Notification.Name("ItemUpdated")
    public static let NetworkStatusChanged = Foundation.Notification.Name("NetworkStatusChanged")
    public static let SignOutAndShowToast = Foundation.Notification.Name("SignOutAndShowToast")
    public static let RefreshTokenFailed = Foundation.Notification.Name("RefreshTokenFailed")
    public static let LogoutByDeviceOverFlow = Foundation.Notification.Name("LogoutByDeviceOverFlow")
    /// 유저 정보(`/user`) 를 다시 받아 왔음. 탭바 프로필 아이콘이 이 알림을 듣습니다.
    public static let UserProfileUpdated = Foundation.Notification.Name("UserProfileUpdated")
    /// Plus 이용 기록 제공 동의에 답했음. userInfo["agreed"] 에 Bool 이 담깁니다.
    ///
    /// 동의 시트는 탭바 위에 `.overFullScreen` 으로 떠서, 내려가도 아래 화면의
    /// `viewWillAppear` 가 다시 돌지 않습니다. 마이페이지 토글이 이 알림을 듣습니다.
    public static let UsageConsentAnswered = Foundation.Notification.Name("UsageConsentAnswered")
    /// 사용 중 점검이 시작됨 (API 503 + `X-Maintenance-Mode: true`). userInfo["MaintenanceNotice"] 에 값이 담깁니다.
    public static let ServiceMaintenance = Foundation.Notification.Name("ServiceMaintenance")
}
