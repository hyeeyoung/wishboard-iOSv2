//
//  MyPageViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/24/24.
//

import Combine
import Foundation
import Core
import WBNetwork
import ApplicationLibrary

class MypageViewModel {
    
    // Combine을 사용하여 사용자와 설정 데이터를 바인딩
    @Published var user: User
    @Published var settings: [Setting]

    /// 구독 상태. 프로필 딱지와 Plus 메뉴 문구가 여기를 따라갑니다.
    @Published var membership: SubscriptionStore.MembershipState = SubscriptionStore.shared.membership
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // 초기 데이터 설정
        self.user = User(profileImageUrl: "", nickname: UserManager.tempNickname ?? "닉네임", email: "email@example.com", pushState: false)
        var settings: [Setting] = [
            Setting(id: .pushNotification, title: "알림 설정", type: .switch(isOn: false, showDivider: false)),
            Setting(id: .changePassword, title: "비밀번호 변경", type: .normal(showDivider: true)),

            // 구독 상태에 따라 문구가 바뀌는 메뉴입니다. (#228)
            // 디자인상 '결제 내역' 이 바로 아래 붙지만, 그건 서버 결제 내역 API 가 나온 뒤입니다.
            Setting(id: .plus, title: SubscriptionStore.shared.membership.menuTitle, type: .normal(showDivider: true)),

            Setting(id: .bulkRegister, title: "위시리스트 한 번에 등록하기", type: .normal(showDivider: false)),
            Setting(id: .howToUse, title: "위시보드 이용방법", type: .normal(showDivider: false)),
            Setting(id: .contact, title: "문의하기", type: .normal(showDivider: false)),
            Setting(id: .useTerm, title: "이용약관", type: .normal(showDivider: false)),
            Setting(id: .privacyTerm, title: "개인정보 처리방침", type: .normal(showDivider: false)),
            Setting(id: .openSource, title: "오픈소스 라이브러리", type: .normal(showDivider: false)),
            Setting(id: .version, title: "버전정보", type: .subTitle(value: nil, showDivider: true)),

            Setting(id: .logout, title: "로그아웃", type: .normal(showDivider: false)),
            Setting(id: .withdraw, title: "회원탈퇴", type: .normal(showDivider: false)),
        ]

        // 인앱결제 연동 점검용 메뉴. 디버그 빌드에서만 보입니다.
        #if DEBUG
        settings.append(Setting(id: .subscriptionTest, title: "구독 결제 테스트", type: .normal(showDivider: false)))
        #endif

        self.settings = settings

        bindMembership()
    }

    /// 구독 상태가 바뀌면 Plus 메뉴 문구를 따라 바꿉니다.
    private func bindMembership() {
        SubscriptionStore.shared.$membership
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.membership = state

                guard let index = self.settings.firstIndex(where: { $0.id == .plus }) else { return }
                guard self.settings[index].title != state.menuTitle else { return }
                self.settings[index].title = state.menuTitle
            }
            .store(in: &cancellables)
    }
    
    /// 유저 데이터 조회
    func fetchUserData() {
        Task {
            do {
                let usecase = GetUserInfoUseCase()
                let data = try await usecase.execute()

                // 로그인 응답에 유저 ID 가 아직 없을 수 있어, 여기서도 받아 둡니다.
                if let userId = data.id, UserManager.userId != userId {
                    UserManager.userId = userId
                    MixpanelTracker.shared.identify(userId: userId)
                }

                DispatchQueue.main.async {
                    
                    let nickname = data.nickname
                    // 닉네임이 있다면 기기에 저장된 임시닉네임 삭제
                    if nickname != nil {
                        UserManager.tempNickname = ""
                    }
                    
                    self.user = User(profileImageUrl: data.profileImgUrl,
                                     nickname: nickname ?? "",
                                     email: data.email,
                                     pushState: data.pushState ?? false)
                    
                    // pushState 업데이트
                    self.updatePushStateSetting(isOn: data.pushState ?? false)
                    
                    // email 저장
                    UserManager.email = data.email

                    // 탭바 프로필 아이콘이 쓸 주소를 갱신합니다. 바뀐 경우에만 알립니다.
                    if UserManager.profileImageUrl != data.profileImgUrl {
                        UserManager.profileImageUrl = data.profileImgUrl
                        NotificationCenter.default.post(name: .UserProfileUpdated, object: nil)
                    }
                }
            } catch {
                throw error
            }
        }
    }
    
    /// 알림 토글 수정
    func updatePushStatus(isOn: Bool) {
        Task {
            do {
                let usecase = UpdatePushStateUseCase()
                _ = try await usecase.execute(state: isOn)
                
                self.updatePushStateSetting(isOn: isOn)
            } catch {
                throw error
            }
        }
    }
    
    /// 로그아웃
    func logout() async throws {
        do {
            let usecase = LogoutUseCase()
            _ = try await usecase.execute()
        } catch {
            throw error
        }
    }
    
    /// 로그아웃
    func deleteUser() async throws {
        do {
            let usecase = DeleteUserUseCase()
            _ = try await usecase.execute()
        } catch {
            throw error
        }
    }
    
    /// PushState 업데이트 (UI)
    private func updatePushStateSetting(isOn: Bool) {
        DispatchQueue.main.async {
            guard let index = self.settings.firstIndex(where: { $0.id == .pushNotification }) else { return }
            self.settings[index] = Setting(id: .pushNotification,
                                           title: "알림 설정",
                                           type: .switch(isOn: isOn, showDivider: false))
        }
    }
}
