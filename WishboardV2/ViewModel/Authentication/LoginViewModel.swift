//
//  LoginViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/12/24.
//

import Foundation
import Combine
import WBNetwork
import Core

final class LoginViewModel {
    // Input
    @Published var email: String = ""
    @Published var password: String = ""

    // Output
    @Published var isLoginButtonEnabled: Bool = false
    
    private var cancellables = Set<AnyCancellable>()

    init() {
        // Combine을 사용하여 email과 password의 유효성을 검사하고, 조건이 충족되면 로그인 버튼을 활성화
        Publishers.CombineLatest($email, $password)
            .map { [weak self] email, password in
                return self?.isValidEmail(email) == true && self?.isValidPassword(password) == true
            }
            .assign(to: \.isLoginButtonEnabled, on: self)
            .store(in: &cancellables)
    }
    
    // 이메일 유효성 검사
    private func isValidEmail(_ email: String) -> Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format:"SELF MATCHES %@", emailRegex)
        return emailPredicate.evaluate(with: email)
    }
    
    // 비밀번호 유효성 검사
    private func isValidPassword(_ password: String) -> Bool {
        guard password.count >= 8 else { return false }
        
        let digitRegex = ".*[0-9]+.*"
        let lowerCaseRegex = ".*[a-z]+.*"
        let upperCaseRegex = ".*[A-Z]+.*"
        let specialCharacterRegex = ".*[!&^%$#@()/]+.*"
        
        let digitTest = NSPredicate(format:"SELF MATCHES %@", digitRegex).evaluate(with: password)
        let lowerCaseTest = NSPredicate(format:"SELF MATCHES %@", lowerCaseRegex).evaluate(with: password)
        let upperCaseTest = NSPredicate(format:"SELF MATCHES %@", upperCaseRegex).evaluate(with: password)
        let specialCharacterTest = NSPredicate(format:"SELF MATCHES %@", specialCharacterRegex).evaluate(with: password)
        
        // 4가지 중 최소 2가지를 포함해야 함
        let validConditions = [digitTest, lowerCaseTest, upperCaseTest, specialCharacterTest]
        let validCount = validConditions.filter { $0 }.count
        
        return validCount >= 2
    }
    
    // 로그인 처리
    func login() async throws {
        let fcmToken = UserDefaults.standard.string(forKey: "fcmToken") ?? ""
        
        let usecase = LoginUseCase()
        let data = try await usecase.execute(email: self.email, password: self.password, fcmToken: fcmToken)
        
        // 토큰이 없으면 저장하지 않고 에러를 던집니다.
        // 예전에는 조용히 넘어가서, 토큰 없이 메인 화면까지 들어갔다가
        // 첫 API 호출에서 401 을 받고 '자동 로그인이 만료되었습니다' 로 튕겼습니다.
        guard let accessToken = data.token?.accessToken,
              let refreshToken = data.token?.refreshToken else {
            throw AuthSessionError.missingToken
        }
        
        UserManager.accessToken = accessToken
        UserManager.refreshToken = refreshToken
        UserManager.tempNickname = data.temporaryNickname ?? ""
        // 믹스패널 사용자 식별용. 아직 안 내려오면 유저 정보 조회에서 채웁니다.
        UserManager.userId = data.userId
    }
}

/// 로그인·회원가입 응답을 세션으로 저장하지 못한 경우.
enum AuthSessionError: LocalizedError {
    case missingToken
    
    var errorDescription: String? {
        "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
    }
}
