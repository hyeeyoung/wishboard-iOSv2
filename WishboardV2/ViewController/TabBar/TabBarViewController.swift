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
        wishListVC.tabBarItem.image = Image.wishlistTab
        folderVC.tabBarItem.image = Image.folderTab
        addVC.tabBarItem.image = Image.addTab
        myPageVC.tabBarItem.image = Image.profileTab
        
        wishListVC.tabBarItem.title = "WISHLIST"
        folderVC.tabBarItem.title = "FOLDER"
        addVC.tabBarItem.title = "ADD"
        myPageVC.tabBarItem.title = "MY"
        
        self.tabBar.tintColor = .gray_700
        self.tabBar.unselectedItemTintColor = .gray_150
        let fontAttributes = [NSAttributedString.Key.font: TypoStyle.MontserratD1.font]
        UITabBarItem.appearance().setTitleTextAttributes(fontAttributes, for: .normal)
        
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

                // 구독 여부는 **위시보드 계정**에 관한 사실이라 서버가 1순위입니다.
                // `membership.plan` 이 "PLUS" 여야 구독 중입니다. 구독한 적이 없으면
                // membership 이 통째로 안 내려와서 nil 이 넘어가고, 그것도 "구독 아님" 입니다.
                //
                // 조회에 실패하면 catch 로 빠져서 안 부릅니다. 부르면 구독자를 미구독으로 떨어뜨려요.
                //
                // 아래 프로필 사진 비교에서 일찍 빠져나가므로 반드시 그 앞이어야 합니다.
                SubscriptionStore.shared.applyServerMembership(
                    plan: data.membership?.plan,
                    store: data.membership?.store,
                    appAccountToken: data.membership?.appAccountToken)

                // TODO: 체험 관련(`membership.freeTrial`)은 홀딩입니다.
                // 판단에 필요한 플래그가 두 개인데(지금 체험 중인가 / 써 본 적 있는가)
                // 서버는 하나만 주고, 그게 어느 쪽인지도 확정 전입니다. 서버 작업이 끝나면
                // `SubscriptionStore.applyServerTrialInfo(_:)` 로 여기서 같이 넘기면 됩니다.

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
            setMyPageTabImage(Image.profileTab)
            return
        }

        // 공용 `loadImage` 는 상품 사진용이라 어둡게 덧칠하는 처리가 붙어 있어, 여기서는 직접 받습니다.
        KingfisherManager.shared.retrieveImage(
            with: url,
            options: [
                .processor(DownsamplingImageProcessor(size: ProfileTabIcon.size)),
                .scaleFactor(UIScreen.main.scale),
            ]
        ) { [weak self] result in
            guard let self, case .success(let value) = result else { return }
            self.setMyPageTabImage(ProfileTabIcon.make(from: value.image))
        }
    }

    private func setMyPageTabImage(_ image: UIImage) {
        (myPageNav ?? myPageVC).tabBarItem.image = image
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

/// 프로필 사진을 탭바 아이콘 모양으로 깎습니다.
private enum ProfileTabIcon {
    static let size = CGSize(width: 24, height: 24)
    static let borderWidth: CGFloat = 1

    /// 원형으로 자르고 `gray_150` 테두리를 두른 아이콘을 만듭니다.
    ///
    /// 탭바는 아이콘을 tintColor 로 덧칠하기 때문에, 사진은 `.alwaysOriginal` 로 돌려줘야
    /// 원래 색으로 보입니다. 기본 아이콘은 지금처럼 덧칠되는 편이 맞아 그대로 둡니다.
    static func make(from image: UIImage) -> UIImage {
        let bounds = CGRect(origin: .zero, size: size)
        // 테두리가 사진 위를 덮지 않도록 사진은 테두리 안쪽에만 그립니다.
        let imageRect = bounds.insetBy(dx: borderWidth, dy: borderWidth)

        let rendered = UIGraphicsImageRenderer(size: size).image { context in
            context.cgContext.saveGState()
            UIBezierPath(ovalIn: imageRect).addClip()
            image.draw(in: aspectFillRect(for: image.size, in: imageRect))
            context.cgContext.restoreGState()

            UIColor.gray_150.setStroke()
            let border = UIBezierPath(ovalIn: bounds.insetBy(dx: borderWidth / 2, dy: borderWidth / 2))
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
