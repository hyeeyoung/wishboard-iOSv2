//
//  PasswordInputViewController.swift
//  WishboardV2
//
//  Created by gomin on 3/5/25.
//

import Foundation
import UIKit
import Combine
import SnapKit
import Core
import Moya
import ApplicationLibrary

final class PasswordInputViewController: UIViewController {
    
    private let passwordInputView = PasswordInputView()
    private let viewModel: PasswordInputViewModel
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - UI Components
    
    private var keyboardHeight: CGFloat = 0.0
    private var type: InputType
    private let validationCode: String?
    private let email: String
    // MARK: - Initializers
    
    init(type: InputType, email: String, code: String? = nil) {
        self.type = type
        self.email = email
        self.validationCode = code
        self.viewModel = PasswordInputViewModel(type: type)
        
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationController?.navigationBar.isHidden = true
        
        setupUI()
        bindViewModel()
        setupKeyboardObservers()
        setupDelegates()
        
        // 화면 진입 시 키보드 자동 띄우기
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.passwordInputView.textField.becomeFirstResponder()
        }
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .white
        
        self.view.addSubview(passwordInputView)
        passwordInputView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
        }
        
        passwordInputView.configure(type: self.type)
        
        passwordInputView.actionButton.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(50)
            make.bottom.equalTo(self.view.safeAreaLayoutGuide).inset(16) // 초기 상태
        }
    }
    
    private func setupDelegates() {
        passwordInputView.toolBar.delegate = self
        
        /// 이메일로 로그인
        passwordInputView.emailLoginAction = { [weak self] code in
            if code == self?.validationCode {
                self?.callLoginWithoutPassword()
            } else {
                self?.viewModel.isValidCode = false
                self?.passwordInputView.errorLabel.isHidden = false
            }
            
        }
        
        /// 회원가입
        passwordInputView.registerAction = { [weak self] pw in
            self?.callRegisterAPI()
        }
        
        /// 이용약관 화면으로 이동
        passwordInputView.termsLabel.onTapTerms = {
            self.moveToWebVC(Storage.useTermURL.rawValue, "이용약관")
        }

        /// 개인정보 처리방침 화면으로 이동
        passwordInputView.termsLabel.onTapPrivacy = {
            self.moveToWebVC(Storage.privacyTermURL.rawValue, "개인정보 처리방침")
        }
    }
    
    /// 이메일로 로그인하기
    private func callLoginWithoutPassword() {
        _Concurrency.Task {
            do {
                let _ = try await self.viewModel.loginWithoutPassword(verify: true, email: self.email)
                print("이메일과 인증번호로 로그인 성공")
                
                // 화면 이동
                self.navigationController?.popToRootViewController(animated: false)
                let tabBarController = TabBarViewController()
                tabBarController.modalPresentationStyle = .fullScreen
                self.present(tabBarController, animated: true, completion: nil)
                
            } catch {
                if let moyaError = error as? MoyaError, let response = moyaError.response {
                    if response.statusCode == 404 {
                        // 가입되지 않은 이메일(계정 탈퇴 포함) → 빨간 에러 문구 표시
                        self.passwordInputView.errorLabel.text = ErrorMessage.nonExistAccount
                        self.passwordInputView.errorLabel.isHidden = false
                    } else {
                        SnackBar.shared.show(type: .errorMessage)
                    }
                }
                throw error
            }
        }
    }
    
    /// 회원가입하기
    private func callRegisterAPI() {
        _Concurrency.Task {
            do {
                let _ = try await self.viewModel.register(email: self.email)
                print("회원가입 성공")
                AnalyticsManager.shared.log(.signupSucceeded(provider: .email))
                if let userId = UserManager.userId {
                    MixpanelTracker.shared.identify(userId: userId)
                }
                
                // 화면 이동
                self.navigationController?.popToRootViewController(animated: false)
                let tabBarController = TabBarViewController()
                tabBarController.modalPresentationStyle = .fullScreen
                self.present(tabBarController, animated: true, completion: nil)
                
            } catch {
                if let moyaError = error as? MoyaError, let response = moyaError.response {
                    if response.statusCode == 409 {
                        self.passwordInputView.errorLabel.text = ErrorMessage.existAccount
                        self.passwordInputView.errorLabel.isHidden = false
                        return
                    } else {
                        SnackBar.shared.show(type: .errorMessage)
                    }
                }

                throw error
            }
        }
    }
    
    /// 웹뷰로 화면 이동
    private func moveToWebVC(_ link: String, _ title: String) {
        let vc = WebViewController()
        vc.webURL = link
        vc.setUpTitle(title)
        
        self.navigationController?.pushViewController(vc, animated: true)
    }
    
    // MARK: - ViewModel Binding
    private func bindViewModel() {
        passwordInputView.textField.textPublisher
            .assign(to: \.input, on: viewModel)
            .store(in: &cancellables)
        
        switch type {
        case .emailLogin:
            viewModel.$isValidCode.dropFirst()
                .sink { [weak self] isValid in
                    self?.passwordInputView.errorLabel.isHidden = isValid
                }
                .store(in: &cancellables)
        case .register:
            viewModel.$isValidPW.dropFirst()
                .sink { [weak self] isValid in
                    self?.passwordInputView.errorLabel.text = ErrorMessage.password
                    self?.passwordInputView.errorLabel.isHidden = isValid
                }
                .store(in: &cancellables)
        }
        
        viewModel.$isButtonEnabled
            .sink { [weak self] isEnabled in
                self?.passwordInputView.actionButton.isEnabled = isEnabled
                self?.passwordInputView.actionButton.backgroundColor = isEnabled ? .green_500 : .gray_100
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Keyboard Handling
    private func setupKeyboardObservers() {
        NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)
            .sink { [weak self] notification in
                guard let self = self, let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                self.passwordInputView.actionButton.snp.updateConstraints { make in
                    make.bottom.equalTo(self.view.safeAreaLayoutGuide).inset(keyboardFrame.height - 16)
                }
                self.view.layoutIfNeeded()
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
            .sink { [weak self] _ in
                self?.passwordInputView.actionButton.snp.updateConstraints { make in
                    make.bottom.equalTo(self!.view.safeAreaLayoutGuide).inset(16)
                }
                self?.view.layoutIfNeeded()
            }
            .store(in: &cancellables)
    }
}

extension PasswordInputViewController: InputToolBarDelegate {
    func leftNaviItemTap() {
        DispatchQueue.main.async { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
}
