//
//  SnackBarType.swift
//  Core
//
//  Created by gomin on 8/24/24.
//

import Foundation

/// 연관값이 있는 케이스(`custom`)가 생겨서 `Equatable` 을 직접 적어 줍니다.
/// 연관값이 하나도 없을 때는 자동으로 붙지만, 생기는 순간 선언해야 합성됩니다.
/// `SnackBar` 가 `type == .networkCheck` 와 `contains(type)` 을 쓰고 있어 없으면 안 됩니다.
public enum SnackBarType: Equatable {
    case login
    case networkCheck
    case addFolder
    case modifyFolder
    case deleteFolder
    case reorderFolder
    case addCollection
    case modifyCollection
    case deleteCollection
    case deleteCartItem
    case addItem
    case modifyItem
    case deleteItem
    case collectItem
    case removeCollectItem
    case convertToWishItem
    case convertToOwnedItem
    case removeItemFromFolder
    case modifyProfile
    case modifyPassword
    case deleteUser
    case shoppingLinkNotExist
    case failShoppingLink
    case emptyItemContent
    case selectPastTime
    case errorMessage
    case imageLimit
    case invalidUser
    case logoutByDeviceOverflow
    case otherUserModifying
    case refreshTokenFailed
    case invalidFcmToken
    case nonExistAccount
    case logout
    case serviceMaintenance
    case appUpdateRequired
    case agreeUsageData
    case declineUsageData
    /// 체험 없이 바로 결제된 경우.
    case subscriptionStarted
    /// 무료 체험으로 시작한 경우. 며칠인지 모르면 `nil` 을 넣어 숫자 없이 띄웁니다.
    case freeTrialStarted(days: Int?)
    case subscriptionCancelled
    case restoreSubscriptionSuccess
    case restoreSubscriptionEmpty
    case purchasePending
    case verifyRetrying
    case verifyConflict
    /// 서버가 내려준 문구를 그대로 띄웁니다.
    ///
    /// 사용자에게 보여도 되는 문구일 때만 쓰세요. 서버 메시지에는 "허용하지 않는
    /// User-Agent의 요청입니다" 처럼 내부용도 섞여 있습니다.
    case custom(String)
    case purchaseRestricted
    case cancelOnGooglePlay
    case cancelOnOtherStore
    
    public var message: String {
        switch self {
        case .login: return "아이디 또는 비밀번호를 다시 확인해 주세요."
        case .networkCheck: return "네트워크 연결 상태를 확인해 주세요."
        case .addFolder: return "폴더를 추가했어요!😉"
        case .modifyFolder: return "폴더명을 수정했어요!📁"
        case .deleteFolder: return "폴더를 삭제했어요!"
        case .reorderFolder: return "폴더 정렬 방식을 변경했어요 📁"
        case .addCollection: return "컬렉션을 추가했어요!😉"
        case .modifyCollection: return "컬렉션명을 수정했어요!📁"
        case .deleteCollection: return "컬렉션을 삭제했어요!"
        case .deleteCartItem: return "장바구니에서 아이템을 삭제했어요! 🗑"
        case .addItem: return "아이템을 위시리스트에 추가했어요!👜"
        case .modifyItem: return "아이템을 수정했어요!✍️️"
        case .deleteItem: return "아이템을 위시리스트에서 삭제했어요!"
        case .collectItem: return "소장템으로 바꿨어요! 👜"
        case .removeCollectItem: return "소장템에서 제거했어요!"
        case .convertToWishItem: return "위시템으로 전환했어요! ✨"
        case .convertToOwnedItem: return "소장템으로 전환했어요! 👜"
        case .removeItemFromFolder: return "아이템을 폴더에서 제거했어요!"
        case .modifyProfile: return "프로필이 수정되었어요!👩‍🎤"
        case .modifyPassword: return "비밀번호가 변경되었어요!👩‍🎤"
        case .deleteUser: return "탈퇴 완료되었어요. 이용해주셔서 감사합니다!☺️"
        case .shoppingLinkNotExist: return "쇼핑몰 링크를 등록해 주세요!🛍️️"
        case .failShoppingLink: return "앗, 아이템 정보를 불러오지 못했어요!"
        case .emptyItemContent: return "앗, 상품명과 가격을 입력해 주세요😁"
        case .selectPastTime: return "현재 시간 이후로만 선택할 수 있어요"
        case .errorMessage: return "예상하지 못한 오류가 발생했어요!\n잠시후 다시 시도해주세요."
        case .imageLimit: return "앗, 이미지는 최대 10장까지만 등록할 수 있어요!"
        case .invalidUser: return "앗, 이용할 수 없는 계정입니다!\n다시 로그인해 주세요."
        case .logoutByDeviceOverflow: return "최대 3대 기기에서만 로그인할 수 있어\n현재 기기에서 로그아웃되었어요."
        case .otherUserModifying: return "변경사항을 저장하지 못했어요!\n잠시 후 다시 시도해주세요."
        case .refreshTokenFailed: return "자동 로그인이 만료되었습니다."
        case .invalidFcmToken: return "앗, 알림 설정이 만료되었습니다.\n다시 로그인해 주세요."
        case .nonExistAccount: return "앗, 가입되지 않은 계정이에요!\n회원가입 후 이용해주세요."
        case .logout: return "로그아웃 되었어요."
        case .serviceMaintenance: return "현재 서비스 점검 중이에요. 잠시 후 다시 이용해주세요!"
        case .appUpdateRequired: return "앱 업데이트 후 이용해주세요!"
        case .agreeUsageData: return "이용 기록 제공에 동의했어요!"
        case .declineUsageData: return "이용 기록을 제공하지 않을게요!"
        case .subscriptionStarted: return "Plus 구독을 시작했어요!"
        case .freeTrialStarted(let days):
            guard let days = days else { return "무료 체험을 시작했어요! 🥳" }
            return "\(days)일 무료 체험을 시작했어요! 🥳"
        case .subscriptionCancelled: return "구독이 해지됐어요. 언제든 다시 시작할 수 있어요."
        case .restoreSubscriptionSuccess: return "구독을 복원했어요!"
        case .restoreSubscriptionEmpty: return "복원할 구독 내역이 없어요."
        case .purchasePending: return "구입 요청을 보냈어요. 승인되면 Plus가 적용돼요."
        case .verifyRetrying: return "결제를 확인하고 있어요. 잠시 후에도 Plus가 적용되지 않으면 구매 복원을 눌러 주세요."
        case .verifyConflict: return "다른 계정에서 이용 중인 구독이에요."
        case .custom(let message): return message
        case .purchaseRestricted: return "이 기기에서 인앱 구입이 제한돼 있어요. 설정 > 스크린 타임에서 확인해 주세요."
        case .cancelOnGooglePlay: return "Google Play에서 결제한 구독이에요. 결제한 Google 계정에서 해지해 주세요."
        case .cancelOnOtherStore: return "다른 스토어에서 결제한 구독이에요. 결제한 스토어에서 해지해 주세요."
        }
    }
}
