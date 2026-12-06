//
//  AppDelegate.swift
//  WishboardV2
//
//  Created by gomin on 7/27/24.
//

import UIKit
import FirebaseMessaging
import Firebase
import UserNotifications
import Core
import ApplicationLibrary

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // 예전 버전이 남긴 평문 비밀번호 제거
        UserManager.purgeLegacyCredentials()

        FirebaseApp.configure()

        // 믹스패널. 이미 로그인된 상태로 앱을 켠 경우에도 사용자를 다시 식별해 둡니다.
        MixpanelTracker.shared.initialize()
        if let userId = UserManager.userId {
            MixpanelTracker.shared.identify(userId: userId)
        }
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self

        let authOptions: UNAuthorizationOptions = [.alert, .badge, .sound]
        UNUserNotificationCenter.current().requestAuthorization(options: authOptions) { granted, error in
            if granted {
                print("알림 등록이 완료되었습니다.")
            }
        }
        application.registerForRemoteNotifications()
        
        // Device-Info 설정
        guard let deviceInfo = UserManager.deviceInfo else {
            let uuid = UUID().uuidString
            UserManager.deviceInfo = uuid
            return true
        }
        
        // 네트워크 모니터링 시작
        NetworkMonitor.shared.startMonitoring()
        // 네트워크 체킹 감지
        NotificationCenter.default.addObserver(forName: .NetworkStatusChanged, object: nil, queue: .main) { notification in
            if let isConnected = notification.object as? Bool {
                if !isConnected {
                    UIApplication.shared.connectedScenes
                        .compactMap { $0 as? UIWindowScene }
                        .flatMap { $0.windows }
                        .first { $0.isKeyWindow }?
                        .endEditing(true)
                    SnackBar.shared.show(type: .networkCheck)
                } else {
                    SnackBar.shared.hideNetworkCheckingSnackBar()
                }
            }
        }
        
        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }


}

// MARK: - FCM Messaging
extension AppDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        #if DEBUG
        print("파이어베이스 토큰: \(fcmToken)")
        #endif
        
        if let fcmToken = fcmToken {
            UserDefaults.standard.set(fcmToken, forKey: "fcmToken")
        }
    }
}
// MARK: - Notification
extension AppDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,willPresent notification: UNNotification,withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.alert, .badge, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,didReceive response: UNNotificationResponse,withCompletionHandler completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}
