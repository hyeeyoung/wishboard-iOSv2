//
//  WithdrawFeedbackViewController.swift
//  WishboardV2
//
//  Created by gomin on 10/8/26.
//

import Foundation
import UIKit
import Combine
import Core
import ApplicationLibrary

/// 마이페이지 > 회원 탈퇴.
///
/// 탈퇴 전에 아쉬웠던 점을 한 가지 고르게 하고, 직접 입력이 필요한 사유에서만 내용을 받습니다.
final class WithdrawFeedbackViewController: UIViewController, ToolBarDelegate {

    // MARK: - Views
    private let withdrawFeedbackView = WithdrawFeedbackView()

    // MARK: - Properties
    private let viewModel = WithdrawFeedbackViewModel()
    private var cancellables = Set<AnyCancellable>()
    /// 탈퇴 요청이 끝나기 전에 버튼이 다시 눌리는 것을 막습니다.
    private var isWithdrawing = false

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true

        setupView()
        setupActions()
        setupBindings()

        fetchReasons()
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
        view.addSubview(withdrawFeedbackView)
        withdrawFeedbackView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.verticalEdges.equalTo(self.view.safeAreaLayoutGuide)
        }
        withdrawFeedbackView.toolBar.delegate = self
    }

    private func setupActions() {
        withdrawFeedbackView.onWithdrawTap = { [weak self] in
            self?.requestWithdraw()
        }
    }

    private func setupBindings() {
        viewModel.$reasons
            .receive(on: RunLoop.main)
            .sink { [weak self] reasons in
                self?.withdrawFeedbackView.updateReasons(reasons)
            }
            .store(in: &cancellables)

        viewModel.$isLoading
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] isLoading in
                self?.withdrawFeedbackView.setLoading(isLoading)
            }
            .store(in: &cancellables)
    }

    /// 탈퇴 사유 목록 조회
    private func fetchReasons() {
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                try await self.viewModel.fetchReasons()
            } catch {
                // 실패 토스트는 ErrorPlugin에서 공통 처리합니다.
                // 목록이 없으면 고를 것이 없어 이전 화면으로 돌아갑니다.
                self.navigationController?.popViewController(animated: true)
            }
        }
    }

    // MARK: - Actions
    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    /// '탈퇴하기' 탭
    ///
    /// 피드백을 먼저 남기고 탈퇴합니다. 피드백이 실패해도 탈퇴는 그대로 진행합니다.
    private func requestWithdraw() {
        guard !isWithdrawing else { return }
        guard let reason = withdrawFeedbackView.selectedReason else { return }

        view.endEditing(true)

        // 구독 상태를 서버에서 다시 받아 오는 동안 버튼이 한 번 더 눌리지 않게 막습니다.
        // 네트워크를 타는 구간이라 열어 두면 탈퇴 요청이 두 번 나갈 수 있습니다.
        isWithdrawing = true
        withdrawFeedbackView.showLoading()

        // 위시보드 계정을 지워도 **스토어 구독은 그대로 남습니다.** 애플·구글은 계속
        // 돈을 받아 가기 때문에, 구독 중이면 탈퇴하기 전에 한 번 알려 줍니다.
        Task { @MainActor [weak self] in
            guard let self = self else { return }

            let warning = await SubscriptionStore.shared.withdrawWarning()

            // 실제 탈퇴는 `performWithdraw` 가 로딩과 플래그를 다시 세웁니다.
            self.withdrawFeedbackView.hideLoading()
            self.isWithdrawing = false

            guard let warning = warning else {
                self.performWithdraw(reason: reason)
                return
            }
            self.presentWithdrawWarning(warning, reason: reason)
        }
    }

    /// 탈퇴 전 구독 안내 알럿을 세웁니다. (#221)
    private func presentWithdrawWarning(_ warning: SubscriptionStore.WithdrawWarning,
                                        reason: WithdrawReason) {
        let alert = WithdrawSubscriptionAlertViewController(warning: warning)

        alert.primaryAction = { [weak self, weak alert] in
            switch warning {
            case .cancelled, .freeTrial:
                // '계속 이용하기' — 남은 기간을 쓰겠다는 뜻이라 창만 닫습니다.
                // 체험도 여기입니다. 더 나갈 돈이 없어 해지하러 보낼 이유가 없습니다.
                alert?.dismiss(animated: true)
            case .autoRenewing:
                alert?.dismiss(animated: true) {
                    self?.openManageSubscriptions()
                }
            }
        }

        alert.withdrawAction = { [weak self, weak alert] in
            alert?.dismiss(animated: true) {
                self?.performWithdraw(reason: reason)
            }
        }

        present(alert, animated: true)
    }

    /// 결제한 스토어의 구독 관리로 보냅니다.
    ///
    /// 해지는 **결제한 스토어에서만** 됩니다. 구글에서 산 구독을 애플 구독 관리 화면으로
    /// 보내면 빈 화면만 보게 돼서, 결제 유도 화면과 같은 방식으로 안내만 합니다.
    private func openManageSubscriptions() {
        switch SubscriptionStore.shared.purchasedStore {
        case .some(.google):
            SnackBar.shared.show(type: .cancelOnGooglePlay)
        case .some(.other):
            SnackBar.shared.show(type: .cancelOnOtherStore)
        case .none, .some(.apple):
            Task { @MainActor in
                // 해지하고 돌아오면 구독 상태를 다시 확인합니다.
                // 탈퇴를 다시 누르면 그 값으로 알럿이 새로 정해집니다.
                await SubscriptionStore.shared.openManageSubscriptions()

                // 서버 DB 까지 맞춰야 알럿이 해지된 상태로 뜹니다.
                LoadingView.show(in: self.view)
                await SubscriptionStore.shared.syncServerAfterStoreChange()
                LoadingView.hide(in: self.view)
            }
        }
    }

    /// 실제 탈퇴 요청. 피드백을 먼저 남기고 탈퇴합니다.
    private func performWithdraw(reason: WithdrawReason) {
        guard !isWithdrawing else { return }
        isWithdrawing = true

        let detail = withdrawFeedbackView.detailText()
        withdrawFeedbackView.showLoading()

        Task { @MainActor [weak self] in
            guard let self = self else { return }

            do {
                try await self.viewModel.withdraw(reason: reason, detail: detail)

                self.withdrawFeedbackView.hideLoading()
                self.isWithdrawing = false
                self.completeWithdraw()
            } catch {
                self.withdrawFeedbackView.hideLoading()
                self.isWithdrawing = false
                // 실패 토스트는 ErrorPlugin에서 공통 처리합니다.
                // 선택 상태는 그대로 두어 다시 시도할 수 있게 합니다.
            }
        }
    }

    /// 탈퇴 성공 후 처리. 기존 탈퇴 흐름과 같습니다.
    private func completeWithdraw() {
        NotificationCenter.default.post(name: .SignOut, object: nil)
        DispatchQueue.main.async {
            SnackBar.shared.show(type: .deleteUser)
        }

        AnalyticsManager.shared.log(.withdraw)
        AnalyticsManager.shared.setUserID(nil)
    }
}
