//
//  UserManager.swift
//  Core
//
//  Created by gomin on 8/16/24.
//

import Foundation

@propertyWrapper
public struct UserDefault<T> {
    public let key: String
    public let defaultValue: T
    public let storage: UserDefaults
    
    public var wrappedValue: T {
        get { self.storage.object(forKey: self.key) as? T ?? self.defaultValue }
        set { self.storage.set(newValue, forKey: self.key) }
    }
    
    public init(key: String, defaultValue: T, storage: UserDefaults = .standard) {
        self.key = key
        self.defaultValue = defaultValue
        self.storage = storage
    }
}

public class UserManager {
    // 앱 그룹을 사용하는 UserDefaults 인스턴스 생성
    private static let sharedDefaults = UserDefaults(suiteName: "group.gomin.Wishboard.Share")!

    @UserDefault(key: UserDefaultKey.accessToken, defaultValue: nil, storage: sharedDefaults)
    public static var accessToken: String?
    
    @UserDefault(key: UserDefaultKey.refreshToken, defaultValue: nil, storage: sharedDefaults)
    public static var refreshToken: String?
    
    @UserDefault(key: UserDefaultKey.deviceInfo, defaultValue: nil, storage: sharedDefaults)
    public static var deviceInfo: String?
    
    @UserDefault(key: UserDefaultKey.email, defaultValue: nil, storage: sharedDefaults)
    public static var email: String?
    
    @UserDefault(key: UserDefaultKey.isFirstLogin, defaultValue: nil, storage: sharedDefaults)
    public static var isFirstLogin: Bool?
    
    @UserDefault(key: UserDefaultKey.tempNickname, defaultValue: "", storage: sharedDefaults)
    public static var tempNickname: String?

    @UserDefault(key: UserDefaultKey.gridColumnType, defaultValue: 2, storage: sharedDefaults)
    public static var gridColumnType: Int

    /// 서버가 내려주는 유저 ID. 믹스패널 사용자 식별에 씁니다.
    @UserDefault(key: UserDefaultKey.userId, defaultValue: nil, storage: sharedDefaults)
    public static var userId: Int?

    /// Wish Board Plus 구독 중인지.
    ///
    /// StoreKit 조회는 비동기라 앱을 켠 직후에는 결과가 없습니다. 광고를 띄울지,
    /// 가격을 가릴지 같은 판단은 그 전에도 해야 해서 마지막 결과를 들고 있습니다.
    /// 공유 익스텐션에서도 봐야 하므로 앱 그룹에 둡니다.
    @UserDefault(key: UserDefaultKey.isPlusSubscriber, defaultValue: false, storage: sharedDefaults)
    public static var isPlusSubscriber: Bool

    /// 이용 기록 제공 동의 시트에 한 번이라도 답했는지. 결제 직후 한 번만 띄우기 위한 값입니다.
    @UserDefault(key: UserDefaultKey.hasAnsweredUsageConsent, defaultValue: false, storage: sharedDefaults)
    public static var hasAnsweredUsageConsent: Bool

    /// 마지막으로 확인한 구독 상태. App Store 응답이 오기 전에 마이페이지를 그리는 데 씁니다.
    /// 값의 뜻은 `SubscriptionStore.MembershipState` 가 정합니다.
    @UserDefault(key: UserDefaultKey.plusMembership, defaultValue: nil, storage: sharedDefaults)
    public static var plusMembership: String?

    /// 마지막으로 조회한 프로필 사진 주소.
    ///
    /// 탭바 아이콘을 앱이 켜지자마자 그려야 하는데, 그때는 아직 `/user` 응답이 오기 전입니다.
    /// 저장해 둔 주소로 먼저 그리고, 응답이 오면 바뀐 경우에만 다시 그립니다.
    @UserDefault(key: UserDefaultKey.profileImageUrl, defaultValue: nil, storage: sharedDefaults)
    public static var profileImageUrl: String?
    
    /// 예전 버전이 평문으로 저장해 두던 비밀번호 키. 지우기 위해서만 남겨 둡니다.
    private static let legacyPasswordKey = "password"

    /// 사용자 데이터 삭제 (로그아웃, 탈퇴)
    public static func removeUserData() {
        sharedDefaults.removeObject(forKey: UserDefaultKey.accessToken)
        sharedDefaults.removeObject(forKey: UserDefaultKey.refreshToken)
        sharedDefaults.removeObject(forKey: UserDefaultKey.email)
        // 계정을 바꿔 로그인했을 때 이전 사용자의 닉네임이 보이지 않도록 함께 지웁니다.
        sharedDefaults.removeObject(forKey: UserDefaultKey.tempNickname)
        sharedDefaults.removeObject(forKey: UserDefaultKey.userId)
        // 구독은 애플 계정에 묶여 있지만, 화면에 쓰는 캐시는 계정별로 다시 받아야 합니다.
        sharedDefaults.removeObject(forKey: UserDefaultKey.isPlusSubscriber)
        sharedDefaults.removeObject(forKey: UserDefaultKey.hasAnsweredUsageConsent)
        sharedDefaults.removeObject(forKey: UserDefaultKey.plusMembership)
        sharedDefaults.removeObject(forKey: UserDefaultKey.profileImageUrl)
        sharedDefaults.removeObject(forKey: legacyPasswordKey)
        sharedDefaults.set(false, forKey: UserDefaultKey.isFirstLogin)
    }

    /// 앱 시작 시 1회 호출합니다.
    ///
    /// 예전 버전이 기기에 남겨 둔 평문 비밀번호를 지웁니다.
    /// 로그아웃을 하지 않은 기존 사용자의 기기에는 아직 남아 있을 수 있어, 로그인 여부와 무관하게 지웁니다.
    public static func purgeLegacyCredentials() {
        sharedDefaults.removeObject(forKey: legacyPasswordKey)
    }
}

public struct UserDefaultKey {
    public static let accessToken = "accessToken"
    public static let refreshToken = "refreshToken"
    public static let deviceInfo = "deviceInfo"
    
    public static let email = "email"
    public static let isFirstLogin = "isFirstLogin"
    public static let tempNickname = "tempNickname"
    public static let gridColumnType = "gridColumnType"
    public static let userId = "userId"
    public static let profileImageUrl = "profileImageUrl"
    public static let isPlusSubscriber = "isPlusSubscriber"
    public static let hasAnsweredUsageConsent = "hasAnsweredUsageConsent"
    public static let plusMembership = "plusMembership"
}
