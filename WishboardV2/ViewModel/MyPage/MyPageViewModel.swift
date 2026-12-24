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
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // 초기 데이터 설정
        self.user = User(profileImageUrl: "", nickname: UserManager.tempNickname ?? "닉네임", email: "email@example.com", pushState: false)
        var settings: [Setting] = [
            Setting(title: "알림 설정", type: .switch(isOn: false, showDivider: false)),
            Setting(title: "비밀번호 변경", type: .normal(showDivider: true)),
            
            Setting(title: "위시리스트 한 번에 등록하기", type: .normal(showDivider: false)),
            Setting(title: "위시보드 이용방법", type: .normal(showDivider: false)),
            Setting(title: "문의하기", type: .normal(showDivider: false)),
            Setting(title: "이용약관", type: .normal(showDivider: false)),
            Setting(title: "개인정보 처리방침", type: .normal(showDivider: false)),
            Setting(title: "오픈소스 라이브러리", type: .normal(showDivider: false)),
            Setting(title: "버전정보", type: .subTitle(value: nil, showDivider: true)),
            
            Setting(title: "로그아웃", type: .normal(showDivider: false)),
            Setting(title: "회원탈퇴", type: .normal(showDivider: false)),

            // 결제 유도 화면으로 가는 임시 진입점입니다.
            // 디자인상 자리는 '비밀번호 변경' 아래지만, 그 구성은 마이페이지 구독 섹션(#228) 과 함께 들어옵니다.
            Setting(title: "Wish Board Plus 사용해 보기", type: .normal(showDivider: false)),
        ]

        // 인앱결제 연동 점검용 메뉴. 디버그 빌드에서만 보입니다.
        #if DEBUG
        settings.append(Setting(title: "구독 결제 테스트", type: .normal(showDivider: false)))
        #endif

        self.settings = settings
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
            self.settings[0] = Setting(title: "알림 설정", type: .switch(isOn: isOn, showDivider: false))
        }
    }
}
