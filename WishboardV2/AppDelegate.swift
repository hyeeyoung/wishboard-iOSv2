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
import WBNetwork
import ApplicationLibrary
import GoogleMobileAds

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // 예전 버전이 남긴 평문 비밀번호 제거
        UserManager.purgeLegacyCredentials()

        FirebaseApp.configure()

        // 애드몹. 광고를 받기 전에 한 번 시작해 둬야 합니다.
        MobileAds.shared.start()

        // 구독 상태 확인과 자동 갱신 감시 시작.
        // 갱신·환불은 앱이 꺼져 있는 동안에도 일어나서, 켤 때마다 한 번 맞춰 줍니다.
        _Concurrency.Task { @MainActor in
            SubscriptionStore.shared.start()
        }

        // 믹스패널
        MixpanelTracker.shared.initialize()
        identifyMixpanelUser()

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
        //
        // 예전에는 여기서 값을 채운 뒤 바로 return 해 버려서, 앱을 설치하고 처음 켠
        // 세션에서는 아래 네트워크 모니터링이 시작되지 않았습니다.
        if UserManager.deviceInfo == nil {
            UserManager.deviceInfo = UUID().uuidString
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

// MARK: - 믹스패널 사용자 식별

extension AppDelegate {

    /// 믹스패널에 사용자를 식별시킵니다.
    ///
    /// 유저 ID 는 로그인·회원가입 응답에서 받아 둡니다. 다만 이미 로그인한 채로 이 버전을 받은 사용자는
    /// 그 경로를 다시 타지 않아 ID 가 없으므로, 그때 한 번만 유저 정보 조회로 채웁니다.
    /// 조회에 실패하면 다음 실행에서 다시 시도합니다.
    func identifyMixpanelUser() {
        if let userId = UserManager.userId {
            MixpanelTracker.shared.identify(userId: userId)
            return
        }

        guard UserManager.accessToken != nil, UserManager.refreshToken != nil else { return }

        _Concurrency.Task {
            guard let info = try? await GetUserInfoUseCase().execute() else { return }

            // 받아 온 김에 구독 상태도 맞춰 둡니다. 유저 ID 가 없어 아래에서 빠져나가도
            // 멤버십은 반영되어야 해서, 그 앞에 둡니다.
            await MainActor.run {
                SubscriptionStore.shared.applyServerMembership(from: info.membership)
            }

            guard let userId = info.id else { return }
            UserManager.userId = userId
            MixpanelTracker.shared.identify(userId: userId)
        }
    }
}

// MARK: - FCM Messaging
extension AppDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        #if DEBUG
        print("파이어베이스 토큰: \(fcmToken)")
        #endif
        
        if let fcmToken = fcmToken {
            UserDefaults.standard.set(fcmToken, forKey: PushTokenProvider.storageKey)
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
