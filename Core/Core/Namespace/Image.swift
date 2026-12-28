//
//  Image.swift
//  Wishboard
//
//  Created by gomin on 2023/02/23.
//

import Foundation
import UIKit

public enum Image{
    
    // MARK: - Icons
    // folder
    public static let addFolder = UIImage(named: "addFolder")!  // at Share Extension
    public static let newFolder = UIImage(named: "ic_new_folder")!  // at app
    public static let reorderFolder = UIImage(named: "folder_reorder")!
    public static let arrowRetry = UIImage(named: "arrow-retry")!
    public static let drag = UIImage(named: "drag")!
    
    // arrow
    public static let arrowRight = UIImage(named: "arrow_right")!
    public static let arrowDown = UIImage(named: "ic_arrow_down")!
    /// 폴더 선택 시트에서 컬렉션을 접을 때 쓰는 24x24 셰브론입니다.
    /// 기존 `arrowDown`(9x5) 과는 크기도 두께도 달라 서로 대신 쓸 수 없습니다.
    public static let chevronUp24 = UIImage(named: "ic_chevron_up")!
    /// 폴더 선택 시트에서 컬렉션을 펼칠 때 쓰는 24x24 셰브론입니다.
    public static let chevronDown24 = UIImage(named: "ic_chevron_down")!
    
    // camera
    public static let cameraGray = UIImage(named: "camera_gray")!
    public static let cameraGreen = UIImage(named: "camera_green")!
    
    // check
    /// 자물쇠. 한 가지 색으로만 그려진 그림이라 템플릿으로 넣어 두고, 쓰는 곳에서 색을 입힙니다.
    public static let lockAlt = UIImage(named: "ic_lock_alt")!
    public static let checkWhite = UIImage(named: "check_white")!
    public static let checkGreen = UIImage(named: "check")!
    /// 선택된 상태의 체크 아이콘
    public static let checkGreenCircle18 = UIImage(named: "ic_check_green_circle18")!
    public static let checkGreenCircle24 = UIImage(named: "ic_check_green_circle24")!
    /// 폴더 대표 사진 선택 - 선택됨 / 선택 안 됨
    public static let checkCircle = UIImage(named: "ic_check_circle")!
    public static let whiteCircle = UIImage(named: "ic_white_circle")!
    /// 선택되지 않은 상태의 빈 원
    public static let circle18 = UIImage(named: "ic_circle18")!
    public static let circle24 = UIImage(named: "ic_circle24")!
    
    // 더 보기 메뉴
    /// '소장템으로 전환'
    public static let menuShoppingBag = UIImage(named: "akar-icons_shopping-bag")!
    /// '폴더에서 제거'
    public static let menuFolder = UIImage(named: "akar-icons_folder")!

    // Alarm
    public static let notice = UIImage(named: "notice")!
    
    // 소장템 제외
    public static let ownedCircle = UIImage(named: "owned_circle")!
    public static let ownedCircleCheck = UIImage(named: "owned_circle_check")!
    
    // 그리드 Grid
    public static let grid1 = UIImage(named: "ic_grid1")!
    public static let grid2 = UIImage(named: "ic_grid2")!
    public static let grid3 = UIImage(named: "ic_grid3")!
    
    // cart
    public static let cartIcon = UIImage(named: "cart")!
    public static let cartPlus = UIImage(named: "ic_cart_plus")!
    public static let cartMinus = UIImage(named: "ic_cart_minus")!
    
    public static let goBack = UIImage(named: "goBack")!
    public static let calender = UIImage(named: "ic_calendar")!
    
    // menu
    public static let menu = UIImage(named: "ic_menu")!
    public static let more = UIImage(named: "ic_more")!
    public static let tabBarCheck = UIImage(named: "tabbar_check")!
    
    
    // noti
    public static let noti = UIImage(named: "ic_noti")!
    public static let notiLarge = UIImage(named: "noti_large")!
    public static let notiClear = UIImage(named: "noti_clear")!
    
    public static let imageBackground = UIImage(named: "image_background")!
    
    // register
    public static let locked = UIImage(named: "locked")!
    public static let loveLetter = UIImage(named: "love-letter")!
    public static let wavingHand = UIImage(named: "twemoji_waving-hand")!
    
    public static let pencil = UIImage(named: "pencil")!
    public static let trash = UIImage(named: "trash")!
    public static let quit = UIImage(named: "x")!
    
    public static let whiteQuit = UIImage(named: "white_x")!
    public static let xCircle = UIImage(named: "image_x_circle")!
    
    // profile
    public static let defaultProfile = UIImage(named: "defaultProfile")!
    
    // MARK: - How to Images
    public static let how1 = UIImage(named: "how_1")!
    public static let how2 = UIImage(named: "how_2")!
    public static let how3 = UIImage(named: "how_3")!
    
    // MARK: - Logo
    public static let appLogo = UIImage(named: "appLogo")!
    // 로고 신규 버전 (GUI 3.0.0)
    public static let homeLogo = UIImage(named: "home_logo")!
    public static let splashLogo = UIImage(named: "splash_logo")!
    public static let onboardingLogo = UIImage(named: "onboarding_logo")!
    public static let logoIcon = UIImage(named: "logo_icon")!
    public static let wishboardLogoIcon = UIImage(named: "wishboard_logo_icon")!
    
    // MARK: - Tab Bar Icons
    public static let addTab = UIImage(named: "add")!
    public static let folderTab = UIImage(named: "folder")!
    public static let profileTab = UIImage(named: "profile")!
    public static let wishlistTab = UIImage(named: "wishlist")!

    // MARK: Wish Board Plus
    public static let plusCarousel1 = UIImage(named: "plus_carousel_1")!
    public static let plusCarousel2 = UIImage(named: "plus_carousel_2")!
    public static let plusCarousel3 = UIImage(named: "plus_carousel_3")!
    public static let plusTotalPrice = UIImage(named: "plus_total_price")!

    /// 컬렉션과 폴더 차이 안내 시트의 트리 아이콘.
    public static let collectionBlack = UIImage(named: "collection_black")!
    public static let folderBlack = UIImage(named: "folder_black")!
    public static let folderGray = UIImage(named: "folder_gray")!

    /// '컬렉션과 폴더, 어떻게 다른가요' 옆의 물음표.
    public static let questionCircle = UIImage(named: "question_circle")!
    /// 탈퇴 알럿 맨 위의 분홍 경고 뱃지. 48x48 입니다.
    public static let warningBadge = UIImage(named: "warning_badge")!

    /// '새 폴더/컬렉션 추가' 시트의 선택지 아이콘.
    ///
    /// 연한 회색 둥근 사각형 배경까지 svg 안에 들어 있어 36x36 그대로 씁니다.
    /// 트리 안내 시트의 `folderBlack` / `collectionBlack` 과는 다른 리소스입니다.
    ///
    /// 고른 쪽과 안 고른 쪽의 색이 다릅니다. **배경 사각형까지 그림 안에 있어
    /// `tintColor` 로는 못 바꿉니다.** 배경째 칠해지기 때문에, 색이 다른 그림을
    /// 두 벌 두고 갈아 끼웁니다.
    /// - 고른 쪽은 gray_700: `folderIcon` / `collectionIconOn`
    /// - 안 고른 쪽은 gray_300: `folderIconOff` / `collectionIcon`
    public static let folderIcon = UIImage(named: "folder_icon")!
    public static let folderIconOff = UIImage(named: "folder_icon_off")!
    public static let collectionIcon = UIImage(named: "collection_icon")!
    public static let collectionIconOn = UIImage(named: "collection_icon_on")!

    /// 결제 내역 상세의 '주문 번호 복사' 아이콘. 16x18 입니다.
    public static let copyIcon = UIImage(named: "ic_copy")!

    /// 폴더 정렬 화면에서 컬렉션임을 알리는 작은 뱃지. 15x14 입니다.
    ///
    /// 폴더 탭의 `collectionIcon`(36x36 선택지 아이콘) 과는 다른 리소스입니다.
    public static let collectionBadge = UIImage(named: "ic_collection_badge")!
}
