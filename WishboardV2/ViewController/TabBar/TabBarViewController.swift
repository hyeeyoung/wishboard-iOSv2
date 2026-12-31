//
//  TabBarViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/16/24.
//

import Foundation
import UIKit
import Core
import WBNetwork
import Kingfisher

class TabBarViewController: UITabBarController {
    let seperator = UIView().then{
        $0.backgroundColor = .gray_100
    }
    
    let wishListVC = HomeViewController()
    let folderVC = FolderViewController()
    let addVC = UIViewController()
    let myPageVC = MypageViewController()

    /// MY 탭에 실제로 꽂히는 컨트롤러. 탭 아이콘은 이쪽 `tabBarItem` 에 설정해야 반영됩니다.
    private var myPageNav: UINavigationController?

    override func viewDidLoad() {
        super.viewDidLoad()
        self.tabBar.backgroundColor = .white
        self.delegate = self
        
        self.tabBar.addSubview(seperator)
        seperator.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(0.5)
        }
        
        // 인스턴스화
        wishListVC.tabBarItem.image = TabIcon.framed(Image.wishlistTab)
        folderVC.tabBarItem.image = TabIcon.framed(Image.folderTab)
        addVC.tabBarItem.image = TabIcon.framed(Image.addTab)
        myPageVC.tabBarItem.image = TabIcon.framed(Image.profileTab)
        
        wishListVC.tabBarItem.title = "WISHLIST"
        folderVC.tabBarItem.title = "FOLDER"
        addVC.tabBarItem.title = "ADD"
        myPageVC.tabBarItem.title = "MY"
        
        self.tabBar.tintColor = .gray_700
        self.tabBar.unselectedItemTintColor = .gray_150
        let fontAttributes = [NSAttributedString.Key.font: TypoStyle.MontserratD1.font]
        UITabBarItem.appearance().setTitleTextAttributes(fontAttributes, for: .normal)
        // 아이콘과 제목 사이를 4 로 맞춥니다. UIKit 은 이 간격을 직접 정하게 해 주지 않아,
        // 기본값에서 **모자란 만큼만 제목을 내립니다.** 실기기에서 잰 기본 간격이 약 3 이라
        // 1 을 더합니다. (아이콘 24 · 제목 9pt Montserrat 기준)
        UITabBarItem.appearance().titlePositionAdjustment = TabIcon.titleAdjustment
        
       // navigationController의 root view 설정
        let nav1 = UINavigationController(rootViewController: wishListVC)
        let nav2 = UINavigationController(rootViewController: folderVC)
        let nav3 = UINavigationController(rootViewController: myPageVC)
        myPageNav = nav3
    
        setViewControllers([nav1, nav2, addVC, nav3], animated: false)
        
        setDelegates()

        // 저장해 둔 주소로 먼저 그려 두고, 조회가 끝나면 바뀐 경우에만 다시 그립니다.
        applyProfileTabIcon()
        observeProfileUpdates()
        refreshUserInfo()
    }

    /// 이번 실행에서 이용 기록 동의를 이미 물어봤는지.
    ///
    /// 저장하지 않는 값이라 앱을 껐다 켜면 다시 물어봅니다. 이게 맞습니다. 띄울지는
    /// 서버가 정하고, 이 값은 한 번 켠 동안 두 번 묻지 않기 위한 것뿐입니다.
    private static var hasCheckedUsageConsent = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 탭바가 올라오기 전에 도착한 딥링크를 여기서 이어서 처리합니다.
        DeeplinkRouter.flushPending()

        // 결제는 했는데 동의를 못 받은 채 앱을 나간 경우를 여기서 다시 묻습니다.
        //
        // Plus 를 써 본 적이 있는 사람에게만 묻습니다. 서버의 `needsConsent` 는
        // '아직 답하지 않았다' 는 뜻이라 결제도 체험도 한 적 없는 사람까지 true 로
        // 내려오고, 그것만 믿으면 모든 사람에게 뜹니다.
        // 결제 직후(PaywallViewController) 경로는 이 조건 없이 그대로 묻습니다.
        guard SubscriptionStore.shared.membership.hasUsedPlus else { return }
        guard !Self.hasCheckedUsageConsent else { return }
        Self.hasCheckedUsageConsent = true
        _Concurrency.Task { @MainActor in
            await UsageConsentBottomSheet.presentIfNeeded(from: self)
        }
    }

    /// 아이템 등록 화면을 띄웁니다. ADD 탭과 딥링크가 같이 씁니다.
    func presentAddItem() {
        let addViewController = AddViewController(type: .manual)
        addViewController.modalPresentationStyle = .fullScreen

        // 등록이 끝나면 위시리스트 탭으로 옮긴 뒤, 방금 등록한 아이템의 상세로 들어갑니다.
        addViewController.addCompletionAction = { [weak self] addedItem in
            guard let self = self else { return }

            self.selectedIndex = 0
            NotificationCenter.default.post(name: .ItemUpdated, object: nil)

            self.wishListVC.showItemDetail(for: addedItem)
        }

        present(addViewController, animated: true)
    }

    
    // MARK: - 프로필 탭 아이콘

    /// 앱이 켜질 때 유저 정보를 한 번 받아 둡니다.
    ///
    /// 프로필 사진뿐 아니라 구독 여부 판단도 이 응답을 기준으로 하게 되어 있어,
    /// 마이페이지에 들어가기 전에도 최신 값을 갖고 있어야 합니다.
    private func refreshUserInfo() {
        Task { @MainActor in
            do {
                let data = try await GetUserInfoUseCase().execute()

                // 구독 여부도 체험 이력도 **위시보드 계정**에 관한 사실이라 서버가 1순위입니다.
                // `plan` 이 FREE 가 아니면 구독 중입니다. 등급이 늘어날 수 있어서
                // "PLUS 인가" 가 아니라 "FREE 가 아닌가" 로 봅니다.
                // 구독한 적이 없으면 membership 이 통째로 안 내려와서 nil 이 넘어가고,
                // 그것도 "구독 아님" 입니다.
                //
                // 조회에 실패하면 catch 로 빠져서 안 부릅니다. 부르면 구독자를 미구독으로 떨어뜨려요.
                //
                // 아래 프로필 사진 비교에서 일찍 빠져나가므로 반드시 그 앞이어야 합니다.
                SubscriptionStore.shared.applyServerMembership(from: data.membership)

                guard UserManager.profileImageUrl != data.profileImgUrl else { return }
                UserManager.profileImageUrl = data.profileImgUrl
                applyProfileTabIcon()
            } catch {
                // 조회에 실패하면 저장해 둔 주소로 그린 아이콘을 그대로 둡니다.
            }
        }
    }

    private func observeProfileUpdates() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleProfileUpdated),
            name: .UserProfileUpdated,
            object: nil
        )
    }

    @objc private func handleProfileUpdated() {
        applyProfileTabIcon()
    }

    /// MY 탭 아이콘을 프로필 사진으로 바꿉니다. 사진이 없으면 기본 아이콘을 씁니다.
    private func applyProfileTabIcon() {
        guard let urlString = UserManager.profileImageUrl,
              !urlString.isEmpty,
              let url = URL(string: urlString) else {
            setMyPageTabImage(TabIcon.framed(Image.profileTab))
            return
        }

        // 공용 `loadImage` 는 상품 사진용이라 어둡게 덧칠하는 처리가 붙어 있어, 여기서는 직접 받습니다.
        KingfisherManager.shared.retrieveImage(
            with: url,
            options: [
                .processor(DownsamplingImageProcessor(size: ProfileTabIcon.circleSize)),
                .scaleFactor(UIScreen.main.scale),
            ]
        ) { [weak self] result in
            guard let self, case .success(let value) = result else { return }
            self.setMyPageTabImage(ProfileTabIcon.make(from: value.image, selected: false),
                                   selected: ProfileTabIcon.make(from: value.image, selected: true))
        }
    }

    /// - Parameters:
    ///   - image: 평소(선택되지 않은) 모양.
    ///   - selected: 선택됐을 때의 모양. 기본 아이콘은 탭바가 색을 입혀 주므로 nil 입니다.
    private func setMyPageTabImage(_ image: UIImage, selected: UIImage? = nil) {
        let item = (myPageNav ?? myPageVC).tabBarItem
        item?.image = image
        item?.selectedImage = selected
    }

    private func setDelegates() {
        self.delegate = self
        
        self.viewControllers?.forEach { vc in
            if let nav = vc as? UINavigationController {
                nav.delegate = self
            }
        }
    }
}

extension TabBarViewController: UITabBarControllerDelegate {
    // 탭바 아이템 선택 감지
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        guard let viewControllers = self.viewControllers else { return true }
        
        // 현재 선택된 탭을 다시 선택하면 최상단으로 이동
        if tabBarController.selectedViewController == viewController {
            if let navController = viewController as? UINavigationController {
                if let topVC = navController.topViewController as? HomeViewController {
                    topVC.scrollToTop()
                } else if let topVC = navController.topViewController as? FolderViewController {
                    topVC.scrollToTop()
                }
                return true
            }
        }
        
        // ADD 버튼을 누르면 새로운 화면 Present
        if viewController == viewControllers[2] { // 3번째 탭 (index 2)
            presentAddItem()
            return false // 탭바의 기본 동작을 막음
        }
        
        return true
    }
}

extension TabBarViewController: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        // 루트 VC라면 탭바를 보여주고, 아니라면 숨긴다
        let isRoot = navigationController.viewControllers.first == viewController
        self.tabBar.isHidden = !isRoot
    }
}

/// 탭바 아이콘이 차지하는 **자리**.
///
/// 그림 자체는 그대로 두고 둘레에 빈 자리를 둘러 24 로 맞춥니다. 네 탭이 모두 같은
/// 자리를 차지해야 아이콘이 서로 같은 높이에 서고, 제목까지의 간격도 하나로 맞습니다.
private enum TabIcon {

    static let frame = CGSize(width: 24, height: 24)

    /// 제목을 기본 자리에서 얼마나 더 내릴지.
    static let titleAdjustment = UIOffset(horizontal: 0, vertical: 1)

    /// 그림을 24 자리 **가운데**에 둔 아이콘을 만듭니다. 그림은 커지지 않습니다.
    ///
    /// 좌표를 정수로 반올림합니다. `folder` 만 세로가 19 라 가운데가 2.5 로 떨어지는데,
    /// 그대로 그리면 반 픽셀에 걸쳐 흐려집니다. 0.5 어긋나는 쪽이 눈에 덜 띕니다.
    static func framed(_ image: UIImage) -> UIImage {
        let rendered = UIGraphicsImageRenderer(size: frame).image { _ in
            let origin = CGPoint(x: ((frame.width - image.size.width) / 2).rounded(),
                                 y: ((frame.height - image.size.height) / 2).rounded())
            image.draw(in: CGRect(origin: origin, size: image.size))
        }
        // 탭바가 선택 여부에 따라 색을 입혀야 해서 원래 색을 버립니다.
        return rendered.withRenderingMode(.alwaysTemplate)
    }
}

/// 프로필 사진을 탭바 아이콘 모양으로 깎습니다.
private enum ProfileTabIcon {

    /// 사진이 들어갈 동그라미. 자리(24)보다 작아서 둘레에 1 씩 빈틈이 남습니다.
    static let circleSize = CGSize(width: 22, height: 22)
    static let borderWidth: CGFloat = 1

    /// 원형으로 자른 아이콘을 만듭니다.
    ///
    /// **테두리는 선택됐을 때만 두릅니다.** 두께만큼 안쪽으로 그려서, 테두리가 있든
    /// 없든 동그라미는 22 그대로입니다. 테두리가 붙었다고 커지면 안 됩니다.
    ///
    /// 탭바는 아이콘을 tintColor 로 덧칠하기 때문에, 사진은 `.alwaysOriginal` 로 돌려줘야
    /// 원래 색으로 보입니다. 기본 아이콘은 지금처럼 덧칠되는 편이 맞아 그대로 둡니다.
    static func make(from image: UIImage, selected: Bool) -> UIImage {
        let bounds = CGRect(origin: .zero, size: TabIcon.frame)
        let inset = (TabIcon.frame.width - circleSize.width) / 2
        let circle = bounds.insetBy(dx: inset, dy: inset)

        let rendered = UIGraphicsImageRenderer(size: TabIcon.frame).image { context in
            context.cgContext.saveGState()
            UIBezierPath(ovalIn: circle).addClip()
            image.draw(in: aspectFillRect(for: image.size, in: circle))
            context.cgContext.restoreGState()

            guard selected else { return }
            UIColor.black.setStroke()
            let border = UIBezierPath(ovalIn: circle.insetBy(dx: borderWidth / 2,
                                                             dy: borderWidth / 2))
            border.lineWidth = borderWidth
            border.stroke()
        }
        return rendered.withRenderingMode(.alwaysOriginal)
    }

    /// 정사각형이 아닌 사진이 찌그러지지 않도록, 짧은 쪽을 채우고 넘치는 부분은 잘라 냅니다.
    ///
    /// 프로필 편집에 1:1 자르기가 들어가 있어 새로 올린 사진은 정사각형이지만,
    /// 그 전에 올린 사진은 비율이 제각각입니다.
    private static func aspectFillRect(for imageSize: CGSize, in rect: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return rect }
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: rect.midX - size.width / 2,
            y: rect.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }
}
