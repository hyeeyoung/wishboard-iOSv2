//
//  PasswordInputViewModel.swift
//  WishboardV2
//
//  Created by gomin on 3/5/25.
//

import Foundation
import Combine
import WBNetwork
import Core
import Moya

class PasswordInputViewModel {
    // 입력된 값
    @Published var input: String = ""
    
    // 유효성 검사 결과
    @Published var isValidPW: Bool = false
    @Published var isValidCode: Bool = false
    
    // 버튼 활성화 상태
    @Published var isButtonEnabled: Bool = false
    
    private var cancellables = Set<AnyCancellable>()
    
    init(type: InputType) {
        switch type {
        case .emailLogin:
            $input
                .map { self.validateCode($0) }
                .sink { [weak self] isValid in
                    self?.isValidCode = isValid
                    self?.isButtonEnabled = isValid
                }
                .store(in: &cancellables)
            break
            
        case .register:
            $input
                .map { self.validatePW($0) }
                .sink { [weak self] isValid in
                    self?.isValidPW = isValid
                    self?.isButtonEnabled = isValid
                }
                .store(in: &cancellables)
            break
        }
        
    }
    
    /// 비밀번호 형식 검증 함수
    private func validatePW(_ password: String) -> Bool {
        let passwordRegex = "^(?=.*[A-Za-z])(?=.*\\d)(?=.*[!@#$%^&*(),.?\":{}|<>]).{8,}$"
        return NSPredicate(format: "SELF MATCHES %@", passwordRegex).evaluate(with: password)
    }
    
    /// 코드 형식 검증 함수
    private func validateCode(_ code: String) -> Bool {
        return !code.isEmpty
    }
    
    /// 이메일로 로그인하기
    /// 인증코드 검증
    public func loginWithoutPassword(verify: Bool, email: String) async throws {
        let usecase = LoginWithoutPasswordUseCase(repository: AuthRepository())
        let response = try await usecase.execute(verify: verify,
                                                 email: email,
                                                 fcmToken: Self.fcmToken())
        try saveSession(from: response)
    }
    
    /// 회원가입
    public func register(email: String) async throws {
        let usecase = RegisterUseCase(repository: AuthRepository())
        let response = try await usecase.execute(email: email,
                                                 password: input,
                                                 fcmToken: Self.fcmToken())
        try saveSession(from: response)
        
        // 첫 로그인 유무 저장
        UserManager.isFirstLogin = true
    }
    
    /// 로그인 응답의 토큰을 기기에 저장합니다.
    ///
    /// 토큰이 없으면 저장하지 않고 에러를 던집니다.
    /// 예전에는 조용히 넘어가서, 토큰 없이 메인 화면까지 들어갔다가
    /// 첫 API 호출에서 401 을 받고 '자동 로그인이 만료되었습니다' 로 튕겼습니다.
    private func saveSession(from response: LoginResponse) throws {
        guard let accessToken = response.token?.accessToken,
              let refreshToken = response.token?.refreshToken else {
            throw AuthSessionError.missingToken
        }
        
        UserManager.accessToken = accessToken
        UserManager.refreshToken = refreshToken
        UserManager.tempNickname = response.temporaryNickname ?? ""
        // 믹스패널 사용자 식별용. 아직 안 내려오면 유저 정보 조회에서 채웁니다.
        UserManager.userId = response.userId
    }
    
    /// FCM 토큰은 아직 발급 전일 수 있습니다. 로그인을 막지 않도록 빈 문자열로 보냅니다.
    /// (일반 로그인도 같은 방식입니다.)
    private static func fcmToken() -> String {
        UserDefaults.standard.string(forKey: "fcmToken") ?? ""
    }
}
