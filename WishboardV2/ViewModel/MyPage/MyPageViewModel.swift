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
    ///
    /// `SubscriptionStore` 는 메인 액터라 여기서 바로 읽을 수 없습니다.
    /// 마지막으로 저장해 둔 값으로 시작하고, 실제 구독은 VC 가 넘겨 줍니다.
    @Published var membership: SubscriptionStore.MembershipState = .stored
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // 초기 데이터 설정
        self.user = User(profileImageUrl: "", nickname: UserManager.tempNickname ?? "닉네임", email: "email@example.com", pushState: false)
        var settings: [Setting] = [
            Setting(id: .pushNotification, title: "알림 설정", type: .switch(isOn: false, showDivider: false)),
            Setting(id: .changePassword, title: "비밀번호 변경", type: .normal(showDivider: true)),

            // 구독 상태에 따라 문구가 바뀌는 메뉴입니다. (#228)
            Setting(id: .plus, title: SubscriptionStore.MembershipState.stored.menuTitle, type: .normal(showDivider: false)),
            // 결제 내역은 구독 여부와 상관없이 늘 보입니다.
            Setting(id: .paymentHistory, title: "결제 내역", type: .normal(showDivider: true)),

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

        self.settings = settings
    }

    /// 구독 상태를 반영합니다. 메뉴 문구를 먼저 바꾸고 딱지를 바꿉니다.
    func applyMembership(_ state: SubscriptionStore.MembershipState) {
        if let index = settings.firstIndex(where: { $0.id == .plus }),
           settings[index].title != state.menuTitle {
            settings[index].title = state.menuTitle
        }

        // 메뉴 노출이 이 값을 보고 갈리므로 먼저 넣고 나서 판단합니다.
        if membership != state {
            membership = state
        }
        applyUsageConsentVisibility()
    }

    // MARK: - Plus 이용 기록 제공 동의 (#251)

    private static let usageConsentTitle = "Plus 이용 기록 제공 동의"

    /// 동의 여부를 되돌릴 때 함께 보내야 하는 콜아웃 버전.
    ///
    /// 서버가 GET 으로 내려준 값을 그대로 돌려줍니다. 이 값이 없으면 PUT 을 보낼 수 없어서,
    /// 받아 오기 전에는 메뉴 자체를 띄우지 않습니다.
    private var usageConsentVersion: String?
    private var usageConsentAgreed = false
    /// 과거에 한 번이라도 답한 적이 있는지. 메뉴를 띄울지 정하는 데 씁니다.
    private var hasAnsweredUsageConsent = false

    /// 이용 기록 동의 상태를 받아 옵니다. 마이페이지에 들어올 때마다 부릅니다.
    func fetchUsageConsent() {
        Task { @MainActor in
            guard let consent = try? await GetRefundDataSharingConsentUseCase().execute(),
                  let version = consent.version else {
                // 받아 오지 못하면 메뉴를 띄우지 않습니다. 버전이 없으면 되돌릴 수도 없습니다.
                return
            }
            self.usageConsentVersion = version
            self.usageConsentAgreed = consent.agreed ?? false
            self.hasAnsweredUsageConsent = consent.agreedVersion != nil
            self.applyUsageConsentVisibility()
        }
    }

    /// 동의 시트에서 답한 결과를 바로 반영합니다.
    ///
    /// 시트가 이미 서버에 보냈으므로 여기서 또 보내지 않습니다. 화면만 맞춥니다.
    /// 답을 한 순간 `agreedVersion` 이 생기므로 '답한 적 있음' 도 함께 켭니다.
    func applyUsageConsentAnswer(agreed: Bool) {
        usageConsentAgreed = agreed
        hasAnsweredUsageConsent = true
        // 이 함수가 토글 값까지 담아 메뉴를 다시 만듭니다.
        applyUsageConsentVisibility()
    }

    /// 토글을 올리고 내릴 때마다 서버에 보냅니다.
    func updateUsageConsent(isOn: Bool) {
        guard let version = usageConsentVersion else { return }
        usageConsentAgreed = isOn
        updateUsageConsentSetting(isOn: isOn)

        Task {
            _ = try? await UpdateRefundDataSharingConsentUseCase()
                .execute(agreed: isOn, version: version)
        }
    }

    /// 메뉴를 넣거나 뺍니다.
    ///
    /// 구독이나 무료 체험을 **한 번이라도 거친** 사람에게만 보입니다. 아무것도 한 적이
    /// 없으면 제공할 이용 기록 자체가 없어서 띄우지 않습니다.
    private func applyUsageConsentVisibility() {
        let shouldShow = usageConsentVersion != nil && hasUsedPlus
        let index = settings.firstIndex(where: { $0.id == .usageConsent })

        guard shouldShow else {
            if let index {
                settings.remove(at: index)
                setPlusEndsGroup(true)
            }
            return
        }

        let setting = Setting(id: .usageConsent,
                              title: Self.usageConsentTitle,
                              type: .switch(isOn: usageConsentAgreed, showDivider: true))
        if let index {
            settings[index] = setting
        } else if let lastIndex = settings.firstIndex(where: { $0.id == .paymentHistory }) {
            // 'Wish Board Plus …' · '결제 내역' 과 한 묶음이고, 그 둘 **아래**에 붙습니다.
            settings.insert(setting, at: lastIndex + 1)
        }
        // 묶음의 마지막 줄이 토글로 바뀌었으니 구분선도 옮깁니다.
        setPlusEndsGroup(false)
    }

    /// 구독이나 무료 체험을 거친 적이 있는지.
    ///
    /// `.none(trialAvailable: true)` 는 구독도 체험도 한 적이 없는 사람입니다.
    /// 체험 없이 결제만 하고 해지한 경우는 체험 이력에 안 잡혀서, 예전에 동의를
    /// 물어본 적이 있는지(`agreedVersion`)로 함께 봅니다.
    private var hasUsedPlus: Bool {
        if hasAnsweredUsageConsent { return true }
        return membership != .none(trialAvailable: true)
    }

    /// '결제 내역' 이 Plus 묶음의 마지막 줄인지 정합니다.
    ///
    /// 묶음은 `Wish Board Plus …` · `결제 내역` · (있으면) 이용 기록 토글 순입니다.
    /// 구분선은 **마지막 줄 아래**에만 붙습니다.
    private func setPlusEndsGroup(_ endsGroup: Bool) {
        guard let index = settings.firstIndex(where: { $0.id == .paymentHistory }) else { return }
        settings[index].type = .normal(showDivider: endsGroup)
    }

    private func updateUsageConsentSetting(isOn: Bool) {
        guard let index = settings.firstIndex(where: { $0.id == .usageConsent }) else { return }
        settings[index].type = .switch(isOn: isOn, showDivider: true)
    }
    
    /// 유저 데이터 조회
    func fetchUserData() {
        Task {
            do {
                let usecase = GetUserInfoUseCase()
                let data = try await usecase.execute()

                // 받아 온 멤버십을 구독 상태의 주인에게 넘깁니다.
                //
                // **이게 없으면 구독이 끝나도 앱은 계속 Plus 인 줄 압니다.** 서버 멤버십을
                // 스토어에 넣어 주는 곳이 탭바의 앱 실행 직후 조회뿐이라, 앱을 켜 둔 채로
                // 구독이 끝나면 아무도 알려 주지 않습니다. 그러면 프로필의 Plus 딱지가
                // 남고, 컬렉션명 수정 같은 유료 기능 문도 열린 채로 있습니다.
                //
                // 조회에 실패하면 catch 로 빠져서 여기 오지 않습니다. 실패를 넣으면
                // 구독자를 미구독으로 떨어뜨립니다.
                await MainActor.run {
                    SubscriptionStore.shared.applyServerMembership(from: data.membership)
                }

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
