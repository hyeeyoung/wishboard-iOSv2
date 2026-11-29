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

class TabBarViewController: UITabBarController {
    let seperator = UIView().then{
        $0.backgroundColor = .gray_100
    }
    
    /// 같은 탭을 다시 눌렀을 때는 '복귀'가 아니므로 배너를 넘기지 않기 위해 들고 있습니다.
    private var lastSelectedIndex = 0

    let wishListVC = HomeViewController()
    let folderVC = FolderViewController()
    let addVC = UIViewController()
    let myPageVC = MypageViewController()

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
    
        setViewControllers([nav1, nav2, addVC, nav3], animated: false)
        
        setDelegates()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 탭바가 올라오기 전에 도착한 딥링크를 여기서 이어서 처리합니다.
        DeeplinkRouter.flushPending()
    }

    /// 아이템 등록 화면을 띄웁니다. ADD 탭과 딥링크가 같이 씁니다.
    func presentAddItem() {
        let addViewController = AddViewController(type: .manual)
        addViewController.modalPresentationStyle = .fullScreen

        // 등록이 끝나면 위시리스트 탭으로 옮긴 뒤, 방금 등록한 아이템의 상세로 들어갑니다.
        addViewController.addCompletionAction = { [weak self] addedItem in
            guard let self = self else { return }

            self.selectedIndex = 0
            self.syncLastSelectedIndex()
            NotificationCenter.default.post(name: .ItemUpdated, object: nil)

            self.wishListVC.showItemDetail(for: addedItem)
        }

        present(addViewController, animated: true)
    }

    /// 코드에서 탭을 바꾼 경우, 다음 사용자 탭 전환 판정이 어긋나지 않게 맞춰 둡니다.
    func syncLastSelectedIndex() {
        lastSelectedIndex = selectedIndex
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
    // 다른 탭에 갔다가 위시리스트 탭으로 돌아올 때마다 배너를 다음 것으로 넘깁니다. (자동 롤링 없음)
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        let index = tabBarController.selectedIndex
        defer { lastSelectedIndex = index }

        // 같은 탭을 다시 누른 경우는 최상단 이동이지 복귀가 아닙니다.
        guard lastSelectedIndex != index else { return }

        guard let nav = viewController as? UINavigationController,
              let homeVC = nav.viewControllers.first as? HomeViewController else { return }
        homeVC.showNextBannerIfNeeded()
    }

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
