//
//  SubscriptionTestViewController.swift
//  WishboardV2
//
//  마이페이지 > 구독 결제 테스트.
//
//  서버 담당자가 인앱결제 연동을 확인할 수 있게 StoreKit 동작을 버튼으로 하나씩 쪼개 둔 화면입니다.
//  정식 구독 기능이 아니라 디버그 빌드에서만 노출됩니다.
//

import Foundation
import UIKit
import Combine
import SnapKit
import Core

final class SubscriptionTestViewController: UIViewController, ToolBarDelegate {

    // MARK: - Views
    private let subscriptionTestView = SubscriptionTestView()

    // MARK: - ViewModel
    private let viewModel = SubscriptionTestViewModel()
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true

        setupView()
        bindViewModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.tabBarController?.tabBar.isHidden = true
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        self.view.endEditing(true)
    }

    // MARK: - Setup

    private func setupView() {
        view.addSubview(subscriptionTestView)
        subscriptionTestView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.verticalEdges.equalTo(self.view.safeAreaLayoutGuide)
        }
        subscriptionTestView.setBackButtonAction(self)
        subscriptionTestView.onAction = { [weak self] action in
            self?.handle(action)
        }
    }

    private func bindViewModel() {
        viewModel.$logText
            .receive(on: DispatchQueue.main)
            .sink { [weak self] text in
                self?.subscriptionTestView.updateLog(text)
            }
            .store(in: &cancellables)

        viewModel.$summary
            .receive(on: DispatchQueue.main)
            .sink { [weak self] text in
                self?.subscriptionTestView.updateSummary(text)
            }
            .store(in: &cancellables)

        viewModel.$isBusy
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isBusy in
                self?.subscriptionTestView.updateBusy(isBusy)
            }
            .store(in: &cancellables)
    }

    // MARK: - Actions

    private func handle(_ action: SubscriptionTestAction) {
        view.endEditing(true)

        switch action {
        #if DEBUG
        case .debugPreset(let preset):
            SubscriptionStore.shared.applyDebugPreset(preset)
            let name = preset?.title ?? "끔 (서버 값)"
            viewModel.log("🎚️ 화면 상태 → \(name)")
        #endif

        case .loadProducts:
            viewModel.loadProducts()
        case .purchaseMonthly:
            viewModel.purchase(productId: SubscriptionProduct.monthly)
        case .purchaseYearly:
            viewModel.purchase(productId: SubscriptionProduct.yearly)
        case .sendToken:
            viewModel.sendTokenToServer()
        case .finishTransaction:
            viewModel.finishLastTransaction()
        case .serverStatus:
            viewModel.fetchServerStatus()
        case .currentEntitlements:
            viewModel.checkCurrentEntitlements()
        case .subscriptionStatus:
            viewModel.checkSubscriptionStatus()
        case .latestTransaction:
            viewModel.checkLatestTransaction()
        case .allTransactions:
            viewModel.checkAllTransactions()
        case .appTransaction:
            viewModel.checkAppTransaction()
        case .restore:
            viewModel.restorePurchases()
        case .manageSubscriptions:
            guard let scene = currentWindowScene() else { return }
            viewModel.openManageSubscriptions(in: scene)
        case .refund:
            guard let scene = currentWindowScene() else { return }
            viewModel.requestRefund(in: scene)
        case .copyJWS:
            _ = viewModel.copyJWS()
        case .decodeJWS:
            viewModel.decodeJWS()
        case .copyLog:
            viewModel.copyLog()
        case .clearLog:
            viewModel.clearLog()
        }
    }


    /// 구독 관리·환불 시트는 UIWindowScene 이 있어야 띄울 수 있습니다.
    private func currentWindowScene() -> UIWindowScene? {
        if let scene = view.window?.windowScene { return scene }
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    // MARK: - ToolBarDelegate

    func leftNaviItemTap() {
        self.navigationController?.popViewController(animated: true)
    }
}
