//
//  DeeplinkRouter.swift
//  WishboardV2
//
//  Created by gomin on 11/29/26.
//

import UIKit

/// 배너가 가리키는 앱 내 화면.
///
/// 서버는 `wish-item/123` 처럼 경로 문자열만 내려줍니다.
/// 모르는 값으로는 만들어지지 않으며(`nil`), 호출하는 쪽은 아무 동작도 하지 않습니다.
///
/// 푸시 알림 탭에서도 같은 경로 규약을 쓸 수 있게, 파싱과 이동을 화면에서 떼어 두었습니다.
enum DeeplinkRoute: Equatable {
    /// 위시리스트 탭
    case wishlist
    /// 폴더 탭
    case folder
    /// 마이 탭
    case my
    /// 알림 화면
    case noti
    /// 캘린더 화면
    case calendar
    /// 아이템 등록 화면
    case upload
    /// 위시리스트 한 번에 등록하기(CSV) 화면
    case bulkRegister
    /// 위시 아이템 상세
    case wishItem(id: Int)

    init?(value: String?) {
        guard var path = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else { return nil }

        // 나중에 `wishboard://wishlist` 처럼 스킴이 붙어 와도 받아들입니다.
        if let scheme = path.range(of: "://") {
            path = String(path[scheme.upperBound...])
        }
        if let query = path.firstIndex(of: "?") {
            path = String(path[..<query])
        }

        let parts = path.split(separator: "/").map { String($0).lowercased() }

        switch parts.first {
        case "wishlist":      self = .wishlist
        case "folder":        self = .folder
        case "my":            self = .my
        case "noti":          self = .noti
        case "calendar":      self = .calendar
        case "upload":        self = .upload
        case "bulk-register": self = .bulkRegister
        case "wish-item":
            guard parts.count == 2, let id = Int(parts[1]) else { return nil }
            self = .wishItem(id: id)
        default:
            return nil
        }
    }
}

/// 딥링크를 실제 화면 이동으로 옮깁니다.
enum DeeplinkRouter {

    /// 탭바가 아직 없을 때 도착한 딥링크. 탭바가 올라오면 이어서 처리합니다.
    ///
    /// 스플래시·온보딩·로그인 중에 들어온 딥링크가 그냥 사라지지 않게 하기 위한 것입니다.
    private static var pendingRoute: DeeplinkRoute?

    static func handle(_ route: DeeplinkRoute) {
        guard let tabBar = activeTabBarController else {
            pendingRoute = route
            return
        }
        move(to: route, on: tabBar)
    }

    /// 탭바가 화면에 올라온 직후 호출합니다.
    static func flushPending() {
        guard let route = pendingRoute else { return }
        pendingRoute = nil
        handle(route)
    }

    // MARK: - 이동

    private static var activeTabBarController: TabBarViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController as? TabBarViewController
    }

    private static func move(to route: DeeplinkRoute, on tabBar: TabBarViewController) {
        // 모달이 떠 있으면 먼저 내립니다. 그대로 두면 이동한 화면이 가려집니다.
        guard tabBar.presentedViewController == nil else {
            tabBar.dismiss(animated: false) { perform(route, on: tabBar) }
            return
        }
        perform(route, on: tabBar)
    }

    private static func perform(_ route: DeeplinkRoute, on tabBar: TabBarViewController) {
        switch route {
        case .wishlist:
            selectTab(.wishlist, on: tabBar)

        case .folder:
            selectTab(.folder, on: tabBar)

        case .my:
            selectTab(.my, on: tabBar)

        case .noti:
            guard let nav = selectTab(.wishlist, on: tabBar) else { return }
            let alarmViewController = AlarmListViewController()
            alarmViewController.hidesBottomBarWhenPushed = true
            nav.pushViewController(alarmViewController, animated: true)

        case .calendar:
            let calendar = UINavigationController(rootViewController: CalendarViewController())
            calendar.modalPresentationStyle = .fullScreen
            tabBar.present(calendar, animated: true)

        case .upload:
            tabBar.presentAddItem()

        case .bulkRegister:
            // 로그인 토큰을 주입하는 전용 웹뷰입니다. 주소도 이 화면이 직접 들고 있습니다.
            let bulkRegister = BulkRegisterWebViewController()
            bulkRegister.modalPresentationStyle = .fullScreen
            tabBar.present(bulkRegister, animated: true)

        case .wishItem(let id):
            guard selectTab(.wishlist, on: tabBar) != nil else { return }
            // 상세에서의 수정·삭제를 목록에 반영하는 연결까지 같이 걸립니다.
            tabBar.wishListVC.showItemDetail(id: id)
        }
    }

    @discardableResult
    private static func selectTab(_ tab: Tab, on tabBar: TabBarViewController) -> UINavigationController? {
        let controllers = tabBar.viewControllers ?? []
        guard tab.rawValue < controllers.count,
              let nav = controllers[tab.rawValue] as? UINavigationController else { return nil }

        tabBar.selectedIndex = tab.rawValue
        // 코드로 탭을 바꾼 것은 사용자의 탭 전환이 아니므로, 다음 전환 판정이 어긋나지 않게 맞춰 둡니다.
        tabBar.syncLastSelectedIndex()

        nav.popToRootViewController(animated: false)
        return nav
    }

    private enum Tab: Int {
        case wishlist = 0
        case folder = 1
        case my = 3
    }
}
