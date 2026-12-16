//
//  LoginViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/12/24.
//

import Foundation
import Combine
import FirebaseMessaging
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
        let usecase = LoginUseCase()
        let data = try await usecase.execute(email: self.email,
                                             password: self.password,
                                             fcmToken: await PushTokenProvider.current())
        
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

/// 로그인·회원가입이 서버로 보내는 FCM 토큰을 가져옵니다.
///
/// 서버는 이 토큰을 로그인·회원가입 때 한 번만 받아 두고 푸시 발송에 씁니다.
/// 따로 갱신하는 API 가 없어서, 여기서 빈 값을 보내면 그 계정은 푸시를 못 받습니다.
/// 그래서 저장된 값이 없으면 Firebase 에 직접 물어본 뒤 캐시에 채워 둡니다.
enum PushTokenProvider {
    static let storageKey = "fcmToken"
    
    #if !targetEnvironment(simulator)
    /// Firebase 응답을 기다리는 최대 시간. 로그인이 멈춰 보이지 않도록 끊어 둡니다.
    private static let timeout: UInt64 = 3_000_000_000
    #endif
    
    static func current() async -> String {
        if let cached = UserDefaults.standard.string(forKey: storageKey), !cached.isEmpty {
            return cached
        }
        
        // 시뮬레이터는 APNs 토큰을 받지 못해 FCM 토큰도 발급되지 않습니다.
        // 매번 응답을 기다려 봐야 로그인만 느려지므로 바로 비웁니다.
        // (위 캐시 조회는 그대로 타므로, 혹시 발급된 적이 있으면 그 값을 씁니다.)
        #if targetEnvironment(simulator)
        return ""
        #else
        // 앱을 막 설치했거나 알림 등록이 늦으면 아직 저장 전일 수 있습니다.
        guard let token = await fetch(), !token.isEmpty else {
            // 못 받아도 로그인은 진행합니다. 다음 토큰 발급 때 기기에 채워집니다.
            return ""
        }
        UserDefaults.standard.set(token, forKey: storageKey)
        return token
        #endif
    }
    
    #if !targetEnvironment(simulator)
    private static func fetch() async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { try? await Messaging.messaging().token() }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
    #endif
}
