//
//  SubscriptionTestViewController.swift
//  WishboardV2
//
//  마이페이지 > 구독 상태 바꾸기.
//
//  시뮬레이터에서는 결제를 끝까지 할 수 없어, 구독한 뒤의 화면을 볼 방법이 없습니다.
//  여기서 상태를 골라 두면 결제 없이 그 화면들을 볼 수 있습니다.
//  디버그 빌드에서만 노출됩니다.
//

import Foundation
import UIKit
import Combine
import SnapKit
import Core

#if DEBUG
final class SubscriptionTestViewController: UIViewController, ToolBarDelegate {

    private let subscriptionTestView = SubscriptionTestView()
    private let store = SubscriptionStore.shared
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true

        setupView()
        bindStore()
        refresh()
    }

    // MARK: - 화면 구성

    private func setupView() {
        view.addSubview(subscriptionTestView)
        subscriptionTestView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.verticalEdges.equalTo(self.view.safeAreaLayoutGuide)
        }
        subscriptionTestView.setBackButtonAction(self)

        subscriptionTestView.onSelect = { [weak self] preset in
            guard let self = self else { return }
            self.store.applyDebugPreset(preset)
            self.refresh()
        }
    }

    /// 상태가 바뀌면 요약을 다시 그립니다.
    ///
    /// '끄기' 는 서버에 다시 물어보는 길이라 답이 늦게 옵니다. 그 답까지 반영하려면
    /// 누른 직후 한 번으로는 모자라서, 바뀌는 값들을 구독해 둡니다.
    private func bindStore() {
        Publishers.CombineLatest3(store.$membership, store.$isSubscribed, store.$currentExpiresAt)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _ in
                self?.refresh()
            }
            .store(in: &cancellables)
    }

    private func refresh() {
        subscriptionTestView.updateSummary(store.debugStateSummary)
        subscriptionTestView.updateSelection(store.debugPreset)
    }

    // MARK: - ToolBarDelegate

    func leftNaviItemTap() {
        self.navigationController?.popViewController(animated: true)
    }
}
#endif
