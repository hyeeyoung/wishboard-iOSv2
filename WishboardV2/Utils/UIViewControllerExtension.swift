//
//  UIViewControllerExtension.swift
//  WishboardV2
//
//  Created by gomin on 11/7/26.
//

import UIKit

extension UIViewController {

    /// 상세 화면을 띄워도 되는 상태인지.
    ///
    /// 셀을 빠르게 연타하면 상세 화면이 여러 번 쌓입니다. 같은 아이템 화면이 중복으로 떠서
    /// 각자 조회를 돌리고, 그 사이 뒤로 가기가 겹치면 비정상 종료로 이어질 수 있습니다.
    ///
    /// `pushViewController` 는 호출 즉시 `viewControllers` 에 반영되므로, 화면 전환
    /// 애니메이션이 끝나기 전이라도 두 번째 탭은 여기서 걸러집니다.
    var canPushDetail: Bool {
        guard let navigationController = navigationController else { return false }
        // 이미 다른 화면이 올라갔거나, 전환이 진행 중이면 무시합니다.
        return navigationController.topViewController === self
            && transitionCoordinator == nil
    }

    /// 로그인·회원가입 성공 후 메인 화면으로 교체합니다.
    ///
    /// 예전에는 `popViewController` 로 자기 자신을 화면에서 떼어 낸 뒤 그 상태에서
    /// `present` 를 불렀습니다. UIKit 이 "detached view controller 에서 present 하지 말라"
    /// 고 경고했고, 안전 영역이 어긋나거나 루트 표시가 깨집니다. 앞으로는 예외가 됩니다.
    /// 로그아웃이 온보딩으로 돌아갈 때와 똑같이 윈도우 루트를 바꿉니다.
    func setRootToMain() {
        guard let window = view.window ?? UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?
            .windows.first(where: { $0.isKeyWindow }) else { return }

        window.rootViewController = TabBarViewController()
        window.makeKeyAndVisible()
        UIView.transition(with: window,
                          duration: 0.3,
                          options: [.transitionCrossDissolve],
                          animations: nil)

        // 새 윈도우 루트에 다시 붙도록 스낵바를 갈아 끼웁니다.
        SnackBar.shared = SnackBar()
    }
}
