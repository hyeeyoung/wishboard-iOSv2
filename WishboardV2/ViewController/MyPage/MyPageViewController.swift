//
//  MyPageViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/24/24.
//

import Foundation
import UIKit
import MessageUI
import Combine
import Core
import ApplicationLibrary

struct User {
    var profileImageUrl: String?
    var nickname: String
    var email: String
    var pushState: Bool
}

struct Setting {
    var id: SettingID
    var title: String
    var type: SettingType
}

/// 메뉴를 가리키는 이름.
///
/// 구독 상태에 따라 메뉴가 중간에 끼고 빠지기 때문에, 줄 번호로 분기하면
/// 메뉴 하나가 늘어날 때마다 엉뚱한 화면이 열립니다.
enum SettingID {
    case pushNotification
    case changePassword
    case plus
    case paymentHistory
    case usageConsent
    case bulkRegister
    case howToUse
    case contact
    case useTerm
    case privacyTerm
    case openSource
    case version
    case logout
    case withdraw
}

enum SettingType {
    case normal(showDivider: Bool) // 일반적인 셀
    case `switch`(isOn: Bool, showDivider: Bool) // 스위치가 있는 셀
    case subTitle(value: String?, showDivider: Bool) // 부제목이 있는 셀
}

extension SettingType {

    /// 이 메뉴로 한 묶음이 끝나는지. 끝나면 아래에 회색 구분선이 붙습니다.
    var showsDivider: Bool {
        switch self {
        case .normal(let showDivider),
             .switch(_, let showDivider),
             .subTitle(_, let showDivider):
            return showDivider
        }
    }

    /// 눌러서 들어갈 수 있는 메뉴인지. 스위치와 버전정보는 눌러도 할 일이 없습니다.
    var isSelectable: Bool {
        switch self {
        case .normal: return true
        case .switch, .subTitle: return false
        }
    }
}

class MypageViewController: UIViewController {
    
    private let mypageView = MypageView()
    private let viewModel = MypageViewModel()
    private var cancellables = Set<AnyCancellable>()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true
        
        setupMyPageView()
        setupBindings()

        // 이용 기록 동의는 **여기서 한 번만** 받습니다.
        //
        // 토글 메뉴를 띄우려면 서버가 준 `version` 이 있어야 해서 받아 두긴 해야 하는데,
        // 거의 바뀌지 않는 값입니다. 전에는 `viewWillAppear` 에 있어서 마이페이지에
        // 들어올 때마다, 하위 화면에서 뒤로 올 때마다 조회가 나갔습니다.
        //
        // 탭 VC 는 한 번 만들어지면 계속 살아 있어 이 함수는 앱 실행당 한 번만 돕니다.
        // 이 기기에서 바꾼 값은 `.UsageConsentAnswered` 알림과 토글 처리가 바로
        // 반영하므로, 다시 받지 않아도 화면은 맞습니다. 다른 기기에서 바꾼 값만
        // 다음 실행 때 들어옵니다.
        viewModel.fetchUsageConsent()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 탭 VC 는 한 번 만들어지면 계속 살아 있어 viewDidLoad 가 다시 돌지 않습니다.
        // 구독 상태와 프로필은 다른 화면에서도 바뀌므로 들어올 때마다 다시 받습니다.
        viewModel.fetchUserData()

        // 결제·해지는 앱 밖(App Store 시트)에서도 일어나서, 들어올 때마다 확인합니다.
        _Concurrency.Task { @MainActor in
            await SubscriptionStore.shared.refreshStatus()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        self.tabBarController?.tabBar.isHidden = false
    }
    
    private func setupMyPageView() {
        self.view.addSubview(mypageView)
        mypageView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }
        mypageView.delegate = self
        mypageView.moveModifyProfile = { [weak self] in
            self?.didTapEditProfile()
        }
        mypageView.showProfileImageDetail = { [weak self] url in
            self?.presentProfileImageDetail(url)
        }
        mypageView.refreshAction = { [weak self] in
            self?.viewModel.fetchUserData()
            self?.mypageView.refreshControl.endRefreshing()
        }
    }
    
    private func setupBindings() {
        // Combine을 사용하여 ViewModel의 데이터와 View를 바인딩
        viewModel.$user
            .sink { [weak self] user in
                self?.mypageView.updateProfile(with: user)
            }
            .store(in: &cancellables)
        
        viewModel.$settings
            .sink { [weak self] settings in
                self?.mypageView.updateSettings(with: settings)
            }
            .store(in: &cancellables)

        viewModel.$membership
            .sink { [weak self] membership in
                self?.mypageView.updateMembership(membership)
            }
            .store(in: &cancellables)

        // 이용 기록 동의 시트는 탭바 위에 겹쳐 떠서, 내려가도 이 화면의 `viewWillAppear`
        // 가 다시 돌지 않습니다. 그래서 답을 해도 토글이 그대로였습니다.
        // 답한 결과를 알림으로 받아 바로 맞춥니다.
        NotificationCenter.default.publisher(for: .UsageConsentAnswered)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let agreed = notification.userInfo?["agreed"] as? Bool else { return }
                self?.viewModel.applyUsageConsentAnswer(agreed: agreed)
            }
            .store(in: &cancellables)

        // 구독 상태는 메인 액터에서만 읽을 수 있어 VC 가 받아 뷰모델에 넘깁니다.
        SubscriptionStore.shared.$membership
            .receive(on: DispatchQueue.main)
            .sink { [weak self] membership in
                self?.viewModel.applyMembership(membership)
            }
            .store(in: &cancellables)
    }
    
    /// 프로필 이미지를 크게 봅니다. 아이템 상세에서 쓰는 화면을 그대로 씁니다.
    private func presentProfileImageDetail(_ url: String) {
        let vc = ImageDetailViewController(imageUrls: [url], initialIndex: 0)
        self.present(vc, animated: true)
    }
    
    func didTapEditProfile() {
        // 프로필 편집 화면으로 이동
        let profileImgUrl = self.viewModel.user.profileImageUrl
        let nickname = self.viewModel.user.nickname
        let nextVC = ModifyProfileViewController(profileImgUrl, nickname)
        
        nextVC.modifyProfileAction = { [weak self] in
            self?.viewModel.fetchUserData()
        }
        
        self.navigationController?.pushViewController(nextVC, animated: true)
    }
    
    /// 웹뷰로 화면 이동
    private func moveToWebVC(_ link: String, _ title: String) {
        let vc = WebViewController()
        vc.webURL = link
        vc.setUpTitle(title)
        
        self.navigationController?.pushViewController(vc, animated: true)
    }
}

extension MypageViewController: MypageViewDelegate {
    /// 설정 탭 이벤트
    func didSelectSetting(at indexPath: IndexPath) {
        guard viewModel.settings.indices.contains(indexPath.row) else { return }

        switch viewModel.settings[indexPath.row].id {
        case .changePassword:
            let vc = ModifyPasswordViewController()
            self.navigationController?.pushViewController(vc, animated: true)

        case .plus:
            // 구독 상태와 상관없이 결제 유도 화면으로 들어갑니다.
            // 구독 중이면 그 화면이 혜택 안내와 해지 버튼을 보여 줍니다.
            present(PaywallViewController.makePresentable(entryPoint: .myPage), animated: true)

        case .paymentHistory:
            let vc = PaymentHistoryViewController()
            self.navigationController?.pushViewController(vc, animated: true)

        case .bulkRegister:
            let webVC = BulkRegisterWebViewController()
            webVC.modalPresentationStyle = .fullScreen
            present(webVC, animated: true)

        case .howToUse:
            self.moveToWebVC(Storage.howToUseLink.rawValue, "위시보드 이용 방법")

        case .contact:
            showSendEmail()

        case .useTerm:
            self.moveToWebVC(Storage.useTermURL.rawValue, "이용약관")

        case .privacyTerm:
            self.moveToWebVC(Storage.privacyTermURL.rawValue, "개인정보 처리방침")

        case .openSource:
            self.moveToWebVC(Storage.openSourceLibraryURL.rawValue, "오픈소스 라이브러리")

        case .logout:
            self.presentLogoutAlert()

        case .withdraw:
            self.moveToWithdrawFeedback()

        // 스위치가 달린 줄과 버전정보는 눌러도 할 일이 없습니다.
        case .pushNotification, .usageConsent, .version:
            break
        }
    }
    
    /// 로그아웃 팝업창 노출
    private func presentLogoutAlert() {
        let alert = AlertViewController(alertType: .logout)
        alert.buttonHandlers = [
            { _ in
                print("로그아웃 취소")
            }, { _ in
                self.requestLogout()
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        present(alert, animated: true, completion: nil)
    }
    
    /// 로그아웃 및 화면 전환, 유저데이터 삭제
    private func requestLogout() {
        self.dismiss(animated: true) {
            NotificationCenter.default.post(name: .SignOut, object: nil)
        }
        Task {
            try? await self.viewModel.logout()
        }
    }
    
    /// 탈퇴 피드백 화면으로 이동
    ///
    /// 예전에는 여기서 이메일 입력 알럿을 거쳤지만, 지금은 탈퇴 사유를 받는 화면으로 대체했습니다.
    private func moveToWithdrawFeedback() {
        let vc = WithdrawFeedbackViewController()
        self.navigationController?.pushViewController(vc, animated: true)
    }
    
    /// 알림 허용 상태값 변경
    func pushStateStatusChanged(isOn: Bool) {
        viewModel.updatePushStatus(isOn: isOn)
    }

    func usageConsentChanged(isOn: Bool) {
        viewModel.updateUsageConsent(isOn: isOn)
    }
}

// MARK: - Mail Delegate
extension MypageViewController: MFMailComposeViewControllerDelegate {
    /// '문의하기' 메뉴 탭 이벤트 - 이메일 전송
    private func showSendEmail() {
        if MFMailComposeViewController.canSendMail() {
            let compseVC = MFMailComposeViewController()
            compseVC.mailComposeDelegate = self
            
            let deviceModel = UIDevice.current.modelName
            let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
            let osVersion = UIDevice.current.systemVersion
            // 메일 앱의 발신 계정이 가입 계정과 다를 수 있어, 가입 이메일을 함께 적어 둡니다.
            // 마이페이지 진입 시 유저 정보를 조회하면서 갱신된 값입니다.
            let accountEmail = UserManager.email ?? "unknown"
            
            let messageBody = """
                            안녕하세요. 위시보드 입니다. 🔫
                            문의 내용을 하단에 작성해 주세요.
                            답변은 전송주신 메일로 회신드리겠습니다. 💌
                            감사합니다. 😉
                            -------------





                            -------------
                            Account: \(accountEmail)
                            Device: \(deviceModel)
                            App version: \(appVersion)
                            OS Version: \(osVersion)
                            """
            
            compseVC.setToRecipients(["wishboard2022@gmail.com"])
            compseVC.setSubject("위시보드에게 문의하기")
            compseVC.setMessageBody(messageBody, isHTML: false)
            
            self.present(compseVC, animated: true, completion: nil)
            
        }
        else {
            self.showSendMailErrorAlert()
        }
    }
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true, completion: nil)
    }
    /// 이메일 전송 실패 알럿창
    func showSendMailErrorAlert() {
        let sendMailErrorAlert = UIAlertController(title: "메일을 전송 실패", message: "아이폰 이메일 설정을 확인하고 다시 시도해주세요.", preferredStyle: .alert)
        let confirmAction = UIAlertAction(title: "확인", style: .default) {
            (action) in
            print("확인")
        }
        sendMailErrorAlert.addAction(confirmAction)
        self.present(sendMailErrorAlert, animated: true, completion: nil)
    }
}
