//
//  SceneDelegate.swift
//  WishboardV2
//
//  Created by gomin on 7/27/24.
//

import UIKit
import Core
import EchoKit
import ApplicationLibrary
import WBNetwork

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
        // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
        // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).
        guard let _ = (scene as? UIWindowScene) else { return }
        
        // Notification 수신 등록
        NotificationCenter.default.addObserver(self, selector: #selector(signOutEvent), name: .SignOut, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(NetworkErrorEvent), name: .ReceivedNetworkError, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showSnackBar), name: .ShowSnackBar, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(signOutAndShowToast), name: .SignOutAndShowToast, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showMaintenanceAlert), name: .ServiceMaintenance, object: nil)
        
        // MARK: Navigation controller
        guard let windowScene = (scene as? UIWindowScene) else { return }
        window = UIWindow(frame: windowScene.coordinateSpace.bounds)
        window?.windowScene = windowScene

        let splashVC = SplashViewController()
        window?.rootViewController = splashVC
        window?.makeKeyAndVisible()
        
        // 디버그 콘솔은 앱 윈도우가 키 윈도우가 된 뒤에 띄웁니다.
        // 윈도우가 생기기 전에 start() 하면 EchoKit 이 붙을 윈도우를 못 찾습니다.
        #if DEBUG
        Console.start()
        #endif
        
        // MARK: Light mode
        //iOS 13 부터 다크모드가 적용되므로 다음과 같은 조건문 성립.
        if #available(iOS 13.0, *) {
            // iOS 13 부터는 다크모드로만 제한.
            self.window?.overrideUserInterfaceStyle = UIUserInterfaceStyle.light
        } else {
            self.window?.overrideUserInterfaceStyle = UIUserInterfaceStyle.light
        }
        
        // 일정 시간 후에 온보딩 화면으로 전환
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            // 앱 버전 체크 후 화면이동
            splashVC.checkAppVersion()
        }
    }
    
    /// 네트워크 에러 발생 시 온보딩으로 이동
    @objc private func NetworkErrorEvent() {
        DispatchQueue.main.async {
            // 기존 유저 데이터 삭제
            UserManager.removeUserData()
            // 싱글턴이라 따로 비워 주지 않으면 이전 계정의 구독 상태가 그대로 남습니다.
            _Concurrency.Task { @MainActor in
                SubscriptionStore.shared.resetForAccountChange()
            }
            MixpanelTracker.shared.reset()
            // 온보딩 화면으로 이동하는 로직
            self.setRootOnboarding()
        }
    }
    
    /// 로그아웃 시 온보딩으로 이동
    @objc private func signOutEvent() {
        EventStreamManager.shared.stop()
        DispatchQueue.main.async {
            // 기존 유저 데이터 삭제
            UserManager.removeUserData()
            // 싱글턴이라 따로 비워 주지 않으면 이전 계정의 구독 상태가 그대로 남습니다.
            _Concurrency.Task { @MainActor in
                SubscriptionStore.shared.resetForAccountChange()
            }
            MixpanelTracker.shared.reset()
            // 온보딩 화면으로 이동하는 로직
            self.setRootOnboarding()
        }
    }
    
    /// 자동 로그인 만료 (토큰 재발급 실패) 시 온보딩으로 이동 및 토스트 노출
    @objc private func signOutAndShowToast(_ notification: Foundation.Notification) {
        EventStreamManager.shared.stop()
        let snackBarType = notification.userInfo?["SnackBarType"] as? SnackBarType ?? .refreshTokenFailed
        DispatchQueue.main.async {
            // 기존 유저 데이터 삭제
            UserManager.removeUserData()
            // 싱글턴이라 따로 비워 주지 않으면 이전 계정의 구독 상태가 그대로 남습니다.
            _Concurrency.Task { @MainActor in
                SubscriptionStore.shared.resetForAccountChange()
            }
            MixpanelTracker.shared.reset()
            // 온보딩 화면으로 이동하는 로직 - 전환 완료 후 토스트 노출
            self.setRootOnboarding {
                SnackBar.shared.show(type: snackBarType)
            }
        }
    }
    
    /// 스낵바 출력
    @objc private func showSnackBar(_ notification: Foundation.Notification) {
        DispatchQueue.main.async {
            if let snackBarType = notification.userInfo?["SnackBarType"] as? SnackBarType {
                SnackBar.shared.show(type: snackBarType)
            }
        }
    }
    
    /// 사용 중 점검 시작 (API 503 + `X-Maintenance-Mode: true`) 시 점검 알럿 노출
    ///
    /// 여러 API 가 한꺼번에 503 을 받으므로, 이미 떠 있으면 다시 띄우지 않습니다.
    @objc private func showMaintenanceAlert(_ notification: Foundation.Notification) {
        guard let notice = notification.userInfo?["MaintenanceNotice"] as? MaintenanceNotice else { return }
        DispatchQueue.main.async {
            guard AlertViewController.presentedMaintenanceAlert == nil,
                  let topViewController = self.topViewController() else { return }

            EventStreamManager.shared.stop()
            topViewController.view.endEditing(true)
            topViewController.present(AlertViewController.maintenance(notice), animated: true)
        }
    }

    /// 지금 맨 위에 떠 있는 화면. 알럿은 여기에 띄웁니다.
    private func topViewController() -> UIViewController? {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    /// 메인 화면 이동
    private func setRootTabBar() {
        let tabBarController = TabBarViewController()
        tabBarController.modalPresentationStyle = .fullScreen
        self.window?.rootViewController = tabBarController
    }
    
    /// 온보딩 화면 설정
    private func setRootOnboarding(completion: (() -> Void)? = nil) {
        let onboardingViewController = OnboardingViewController()
        let navigationController = UINavigationController(rootViewController: onboardingViewController)
        guard let window = self.window else { return }
        window.rootViewController = navigationController
        window.makeKeyAndVisible()
        UIView.transition(with: window, duration: 0.3, options: [.transitionCrossDissolve], animations: nil) { _ in
            completion?()
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
        // This occurs shortly after the scene enters the background, or when its session is discarded.
        // Release any resources associated with this scene that can be re-created the next time the scene connects.
        // The scene may re-connect later, as its session was not necessarily discarded (see `application:didDiscardSceneSessions` instead).
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Called when the scene has moved from an inactive state to an active state.
        // Use this method to restart any tasks that were paused (or not yet started) when the scene was inactive.
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
        // This may occur due to temporary interruptions (ex. an incoming phone call).
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // 실시간 이벤트는 포그라운드에서만 받습니다. 로그인 상태가 아니면 연결하지 않습니다.
        EventStreamManager.shared.start()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // 백그라운드 알림은 기존 푸시가 맡으므로 연결을 끊습니다.
        EventStreamManager.shared.stop()
        // Called as the scene transitions from the foreground to the background.
        // Use this method to save data, release shared resources, and store enough scene-specific state information
        // to restore the scene back to its current state.
    }

    /// rootVC를 바꾸는 메소드
    func changeRootVC(_ vc:UIViewController, animated: Bool) {
        guard let window = self.window else { return }
        window.rootViewController = vc // 전환
        window.makeKeyAndVisible()
        
        UIView.transition(with: window, duration: 0.2, options: [.transitionCrossDissolve], animations: nil, completion: nil)
    }
}

