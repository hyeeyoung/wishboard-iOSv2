//
//  SplashViewController.swift
//  WishboardV2
//
//  Created by gomin on 7/27/24.
//

import Foundation
import UIKit
import Core
import WBNetwork

class SplashViewController: UIViewController {
    
    private let logo = UIImageView().then {
        $0.image = Image.splashLogo
    }
    private let debugVersion = UILabel().then {
        $0.text = "Version: \(Bundle.appVersion)(\(Bundle.appBuildVersion))\nServer: \(NetworkMacro.BaseURL)"
        $0.numberOfLines = 0
        $0.font = UIFont.systemFont(ofSize: 10)
        $0.textColor = .gray_700
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white

        setupUI()
    }

    private func setupUI() {
        self.view.addSubview(logo)
        
        logo.snp.makeConstraints { make in
            make.center.equalToSuperview()
//            make.leading.trailing.lessThanOrEqualToSuperview().inset(72)
        }
        
        #if DEBUG
        self.setUpVersionLabel("dev")
        #endif
        
    }
    
    private func setUpVersionLabel(_ version: String) {
        self.view.addSubview(debugVersion)
        
        debugVersion.snp.makeConstraints { make in
            make.leading.equalTo(logo)
            make.bottom.equalToSuperview().inset(50)
        }
    }

    public func checkAppVersion() {
        Task {
            do {
                let usecase = GetVersionUseCase(repository: VersionRepository())
                let response = try await usecase.execute()

                // 0. 점검이 진행 중이면 버전 비교보다 먼저 막습니다.
                //    점검 중에는 이 API 만 열려 있고 다른 앱 API 는 503 이라, 들어가도 아무것도 못 합니다.
                //    예약(SCHEDULED)은 아직 시작 전이므로 그대로 통과시킵니다.
                if let maintenance = response.maintenance, maintenance.isActive {
                    self.showMaintenanceAlert(maintenance)
                    return
                }

                self.handleVersion(response)
            } catch {
                throw error
            }
        }
    }

    /// 점검이 없을 때의 버전 비교
    private func handleVersion(_ response: VersionResponse) {
        // 1. 서버로부터 받은 데이터 (API 응답)
        guard let minVersion = response.minVersion,
              let recommendedVersion = response.recommendedVersion,
              let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            return
        }

        // 2. 버전 비교
        if isVersion(currentVersion, lessThan: minVersion) {
            // 강제 업데이트 알럿
            self.showForceUpdateAlert()
        } else if isVersion(currentVersion, lessThan: recommendedVersion) {
            // 권장 업데이트 알럿
            self.showRecommendUpdateAlert()
        } else {
            // 최신 버전, 다음 화면으로 이동
            moveToNextScreen()
        }
    }

    // 3. 버전 비교 헬퍼 함수
    private func isVersion(_ currentVersion: String, lessThan targetVersion: String) -> Bool {
        return currentVersion.compare(targetVersion, options: .numeric) == .orderedAscending
    }

    // 4. 알럿창 표시 함수
    /// 권장 업데이트 알럿
    private func showRecommendUpdateAlert() {
        // Show Alert
        let alert = AlertViewController(alertType: .recommendUpdate)
        alert.buttonHandlers = [
            { _ in
                self.quitButtonDidTap()
            }, { _ in
                self.appUpdateButtonDidTap()
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        self.present(alert, animated: true, completion: nil)
    }
    /// 강제 업데이트 알럿
    private func showForceUpdateAlert() {
        // Show Alert
        let alert = AlertViewController(alertType: .forceUpdate)
        alert.buttonHandlers = [
            { _ in
                self.appUpdateButtonDidTap()
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        self.present(alert, animated: true, completion: nil)
    }

    /// 서버 점검 안내 알럿
    ///
    /// 제목은 고정이고, 본문은 어드민이 쓴 문구와 예상 종료 시각으로 만듭니다.
    private func showMaintenanceAlert(_ maintenance: MaintenanceResponse) {
        let alert = AlertViewController(
            alertType: .custom(
                title: "서버 점검 중이에요",
                message: maintenanceMessage(maintenance),
                buttonTitles: ["확인"],
                buttonColors: [.green_700]
            )
        )
        alert.buttonHandlers = [
            { _ in
                self.recheckMaintenance()
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        self.present(alert, animated: true, completion: nil)
    }

    /// 확인을 눌렀을 때. 점검이 끝났는지 다시 확인합니다.
    ///
    /// 끝났으면 그대로 진행하고, 아직이면 앱을 종료합니다.
    /// 조회 자체가 실패하면 끝났는지 알 수 없으므로 종료합니다.
    private func recheckMaintenance() {
        Task {
            let usecase = GetVersionUseCase(repository: VersionRepository())

            guard let response = try? await usecase.execute(),
                  response.maintenance?.isActive != true else {
                self.terminateApp()
                return
            }

            self.handleVersion(response)
        }
    }

    /// 앱을 종료합니다.
    ///
    /// 홈 버튼을 누른 것처럼 내리는 방법도 있지만 비공개 API 라, 심사를 생각해 쓰지 않았습니다.
    private func terminateApp() {
        exit(0)
    }

    /// `{안내 문구} {예상 종료 시각}에 끝날 예정이에요.`
    ///
    /// 문구나 종료 시각이 비어 있어도 안내가 어색해지지 않게, 있는 것만 씁니다.
    private func maintenanceMessage(_ maintenance: MaintenanceResponse) -> String {
        let notice = maintenance.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let endAt = maintenance.endAtDate.map { SplashViewController.endAtFormatter.string(from: $0) }

        switch (notice.isEmpty, endAt) {
        case (false, .some(let time)): return "\(notice) \(time)에 끝날 예정이에요."
        case (false, .none):           return notice
        case (true, .some(let time)):  return "\(time)에 끝날 예정이에요."
        case (true, .none):            return "잠시 후 다시 이용해 주세요."
        }
    }

    /// 종료 시각은 서버가 준 `Asia/Seoul` 기준 그대로 보여 줍니다.
    private static let endAtFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "yyyy.MM.dd HH:mm"
        return formatter
    }()

    // 5. 화면 이동 함수 (알럿창 이벤트 완료 후)
    private func moveToNextScreen() {
        guard let sceneDelegate = UIApplication.shared.connectedScenes.first?.delegate as? SceneDelegate else { return }

        let nextVC: UIViewController
        if let _ = UserManager.accessToken, let _ = UserManager.refreshToken {
            nextVC = TabBarViewController() // 메인 화면
        } else {
            let onboardingVC = OnboardingViewController() // 온보딩 화면
            nextVC = UINavigationController(rootViewController: onboardingVC)
        }

        sceneDelegate.changeRootVC(nextVC, animated: true)
    }
    
    @objc private func appUpdateButtonDidTap() {
        // 앱 업데이트를 위해 앱스토어로 이동
        if let appStoreURL = URL(string: "https://itunes.apple.com/app/6443808936") {
            if UIApplication.shared.canOpenURL(appStoreURL) {
                UIApplication.shared.open(appStoreURL, options: [:], completionHandler: nil)
            }
        }
    }
    
    @objc private func quitButtonDidTap() {
        self.dismiss(animated: false)
        moveToNextScreen()
    }
}
