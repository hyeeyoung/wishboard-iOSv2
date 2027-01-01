//
//  PaymentHistoryViewController.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import UIKit
import SnapKit
import Then
import Combine
import Core

/// 마이페이지 > 결제 내역. (#228)
///
/// 맨 위에 지금 구독 상태를 알려 주는 카드를 두고, 그 아래로 결제·환불 내역을 월별로 봅니다.
/// 한 건을 누르면 상세로 들어갑니다.
///
/// 결제와 환불, 해지는 모두 스토어에서 이뤄집니다. 이 화면에서 할 수 있는 일은
/// 지난 일을 확인하는 것과, 스토어로 가는 길을 알려 주는 것뿐입니다.
final class PaymentHistoryViewController: UIViewController, ToolBarDelegate {

    private let viewModel = PaymentHistoryViewModel()
    private var cancellables = Set<AnyCancellable>()

    private let toolBar = ToolBar()

    private let tableView = UITableView(frame: .zero, style: .plain).then {
        $0.separatorStyle = .none
        $0.backgroundColor = .white
        $0.showsVerticalScrollIndicator = false
        $0.sectionHeaderTopPadding = 0
        // 내용이 화면보다 짧아도 당겨서 새로고침이 되도록 늘 튕기게 둡니다.
        $0.alwaysBounceVertical = true
    }
    private let summaryCard = PaymentSummaryCardView()

    /// 구독 카드와 아래 목록을 가르는 두꺼운 띠. 좌우 여백 없이 화면을 가로지릅니다.
    private let summaryDivider = UIView().then {
        $0.backgroundColor = .gray_50
    }

    private let refreshControl = UIRefreshControl()

    private let emptyLabel = UILabel().then {
        $0.text = """
        앗, 결제 내역이 없어요!
        Plus를 구독하면 결제와 환불 내역을
        여기서 한눈에 볼 수 있어요.
        """
        $0.textColor = .gray_200
        $0.textAlignment = .center
        $0.numberOfLines = 0
    }

    /// 하단 회색 안내 상자. 보여 줄 내역이 있을 때만 붙습니다.
    private let noticeLabel = UILabel().then { $0.numberOfLines = 0 }
    private let noticeBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }

    private let restoreButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let linkStack = UIStackView().then {
        $0.axis = .horizontal
        $0.spacing = 16
        $0.alignment = .center
    }
    private let linkRow = UIView()
    private let footerStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .fill
        $0.spacing = 16
    }

    /// 복원 요청이 끝나기 전에 다시 눌리는 것을 막습니다.
    private var isRestoring = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        navigationController?.navigationBar.isHidden = true

        toolBar.configure(title: "결제 내역")
        toolBar.delegate = self

        emptyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        emptyLabel.restoreTextAlignment(.center)
        setUnderlinedTitle(restoreButton, "구매 복원")
        setUnderlinedTitle(cancelButton, "구독 해지")

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PaymentHistoryCell.self,
                           forCellReuseIdentifier: PaymentHistoryCell.reuseIdentifier)
        tableView.register(PaymentHistorySectionHeaderView.self,
                           forHeaderFooterViewReuseIdentifier: PaymentHistorySectionHeaderView.reuseIdentifier)

        setupLayout()
        setupRefreshControl()
        bind()

        restoreButton.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 스토어에서 해지하고 돌아왔을 수 있어, 들어올 때마다 서버에 다시 묻습니다.
        viewModel.fetchMembership()
        viewModel.fetch(reset: true)
    }

    private func setupLayout() {
        noticeBox.addSubview(noticeLabel)
        noticeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        [restoreButton, cancelButton].forEach { linkStack.addArrangedSubview($0) }
        linkRow.addSubview(linkStack)
        linkStack.snp.makeConstraints { make in
            make.centerX.top.bottom.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview()
        }

        [noticeBox, linkRow].forEach { footerStack.addArrangedSubview($0) }

        [toolBar, tableView, emptyLabel, footerStack].forEach { view.addSubview($0) }

        toolBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.horizontalEdges.equalToSuperview()
            make.height.equalTo(42)
        }
        footerStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-20)
        }
        tableView.snp.makeConstraints { make in
            make.top.equalTo(toolBar.snp.bottom)
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalTo(footerStack.snp.top).offset(-12)
        }
        emptyLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalTo(tableView)
            make.horizontalEdges.equalToSuperview().inset(20)
        }
    }

    private func setupRefreshControl() {
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        tableView.refreshControl = refreshControl
    }

    @objc private func handleRefresh() {
        viewModel.refresh()
    }

    private func bind() {
        // 당겨서 새로고침이 끝나면 인디케이터를 내립니다. 성공·실패 모두 여기로 옵니다.
        viewModel.$isRefreshing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isRefreshing in
                guard !isRefreshing else { return }
                self?.refreshControl.endRefreshing()
            }
            .store(in: &cancellables)

        viewModel.$sections
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.tableView.reloadData()
                self.updateEmptyState()
            }
            .store(in: &cancellables)

        viewModel.$summary
            .receive(on: DispatchQueue.main)
            .sink { [weak self] model in self?.updateSummaryCard(model) }
            .store(in: &cancellables)

        viewModel.$canCancel
            .receive(on: DispatchQueue.main)
            .sink { [weak self] canCancel in self?.cancelButton.isHidden = !canCancel }
            .store(in: &cancellables)

        viewModel.$storeName
            .receive(on: DispatchQueue.main)
            .sink { [weak self] storeName in
                guard let self = self else { return }
                self.noticeLabel.text =
                    "결제와 환불은 \(storeName)에서 처리돼요. 환불은 \(storeName) 구매 내역에서 요청할 수 있어요."
                self.noticeLabel.textColor = .gray_300
                self.noticeLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
            }
            .store(in: &cancellables)

        viewModel.$isInitialLoading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                guard let container = self?.view else { return }
                if isLoading {
                    LoadingView.show(in: container)
                } else {
                    LoadingView.hide(in: container)
                }
            }
            .store(in: &cancellables)
    }

    /// 내역이 하나도 없으면 목록 대신 안내 문구를 보여 줍니다.
    ///
    /// 그때는 하단 회색 상자도 지웁니다. 아직 결제한 적이 없는 사람에게 환불 안내는
    /// 알려 줄 것이 못 됩니다. '구매 복원' 만 남겨 두면 됩니다.
    private func updateEmptyState() {
        let isEmpty = viewModel.isEmpty
        emptyLabel.isHidden = !isEmpty
        noticeBox.isHidden = isEmpty

        // 표는 숨기지 않습니다.
        //
        // 구독 요약 카드가 목록의 `tableHeaderView` 라 표를 숨기면 카드까지 사라지고,
        // 당겨서 새로고침도 못 하게 됩니다. 내역이 없을 때가 오히려 다시 받아 보고 싶은
        // 때입니다. 줄이 없는 표는 안내 문구에 가려 보이지도 않습니다.
        tableView.isHidden = false
    }

    /// 구독 중일 때만 목록 맨 위에 카드를 답니다.
    ///
    /// `tableHeaderView` 는 오토레이아웃으로 높이를 잡아 주지 않아, 직접 재어 넣습니다.
    /// 구독 카드와 목록 사이 띠의 두께.
    private static let summaryDividerHeight: CGFloat = 8
    /// 카드 아래부터 띠까지의 여백.
    private static let summaryDividerTopSpacing: CGFloat = 32

    private func updateSummaryCard(_ model: PaymentSummaryCardView.Model?) {
        guard let model = model else {
            tableView.tableHeaderView = nil
            updateEmptyState()
            return
        }

        summaryCard.configure(with: model)

        let container = UIView()
        container.addSubview(summaryCard)
        container.addSubview(summaryDivider)
        summaryCard.snp.remakeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.horizontalEdges.equalToSuperview().inset(20)
        }
        // 띠가 머리말의 맨 아래라, 여기서 `bottom` 을 잡아야 머리말 높이가 정해집니다.
        summaryDivider.snp.remakeConstraints { make in
            make.top.equalTo(summaryCard.snp.bottom).offset(Self.summaryDividerTopSpacing)
            make.horizontalEdges.bottom.equalToSuperview()
            make.height.equalTo(Self.summaryDividerHeight)
        }

        let width = tableView.bounds.width > 0 ? tableView.bounds.width : view.bounds.width
        container.frame = CGRect(x: 0, y: 0, width: width, height: 0)
        container.layoutIfNeeded()
        let height = container.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel).height
        container.frame = CGRect(x: 0, y: 0, width: width, height: height)

        tableView.tableHeaderView = container
        updateEmptyState()
    }

    /// 밑줄 친 글씨. `setTitle` 로는 밑줄을 못 넣어 속성 문자열을 씁니다.
    private func setUnderlinedTitle(_ button: UIButton, _ title: String) {
        button.setAttributedTitle(
            PaywallViewController.underlined(title, typo: .SuitB3, color: .gray_600), for: .normal)
    }

    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    // MARK: - 구매 복원

    /// 복원이 거절됐을 때 띄울 스낵바.
    private static func rejectionSnackBar(_ message: String?) -> SnackBarType {
        guard let message, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .verifyConflict
        }
        return .custom(message)
    }

    /// 구매 복원.
    ///
    /// 결제는 애플 계정에 남아 있어서, 기기를 바꾸거나 앱을 지웠다 깔아도 다시 불러올 수
    /// 있습니다. 불러온 거래는 `/verify` 로 서버에 보내 이 위시보드 계정에 붙입니다.
    @objc private func restoreTapped() {
        guard !isRestoring else { return }
        isRestoring = true
        restoreButton.isEnabled = false
        // App Store 에 묻는 동안 기다려야 합니다. 시스템 로그인 창이 뜨기까지도 한참
        // 걸려서, 아무 표시가 없으면 눌리지 않은 줄 알고 다시 누릅니다.
        LoadingView.show(in: view, background: .dimmed)

        _Concurrency.Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer {
                self.isRestoring = false
                self.restoreButton.isEnabled = true
                LoadingView.hide(in: self.view)
            }

            do {
                switch try await SubscriptionStore.shared.restore() {
                case .restored:
                    SnackBar.shared.show(type: .restoreSubscriptionSuccess)
                    // 복원으로 구독이 붙었으면 내역도 달라집니다.
                    self.viewModel.fetchMembership()
                    self.viewModel.fetch(reset: true)
                case .empty:
                    SnackBar.shared.show(type: .restoreSubscriptionEmpty)
                case .rejected(let message):
                    // 다른 위시보드 계정이 쓰고 있는 구독입니다. 서버가 문구를 주면 그대로,
                    // 안 주면 공통 문구를 띄웁니다. 결제 유도 화면과 같은 처리입니다.
                    SnackBar.shared.show(type: Self.rejectionSnackBar(message))
                case .cancelled:
                    // 로그인 창을 닫았습니다. 직접 그만둔 것이라 알릴 말이 없습니다.
                    break
                }
            } catch {
                SnackBar.shared.show(type: .errorMessage)
            }
        }
    }

    // MARK: - 구독 해지

    /// 해지는 결제한 스토어에서만 됩니다. 결제 유도 화면과 같은 처리입니다.
    @objc private func cancelTapped() {
        switch SubscriptionStore.shared.purchasedStore {
        case .none, .some(.apple):
            break
        case .some(.google):
            SnackBar.shared.show(type: .cancelOnGooglePlay)
            return
        case .some(.other):
            SnackBar.shared.show(type: .cancelOnOtherStore)
            return
        }

        let sheet = CancelSubscriptionBottomSheet()
        sheet.onConfirmCancel = { [weak self] in
            _Concurrency.Task { @MainActor in
                guard let self = self else { return }
                await SubscriptionStore.shared.openManageSubscriptions()

                // 시트가 닫힌 **뒤** 서버에 `/verify` 를 보내 DB 를 맞춥니다. 통신이라
                // 잠깐 걸리는데, 그동안 카드는 옛 값 그대로라 덮어 두지 않으면
                // 해지가 안 된 것처럼 보입니다.
                LoadingView.show(in: self.view)
                await SubscriptionStore.shared.syncServerAfterStoreChange()
                LoadingView.hide(in: self.view)

                // 해지해도 결제한 기간이 끝날 때까지는 구독 권한이 남습니다.
                // 그래서 권한이 아니라 자동 갱신이 꺼졌는지를 봅니다.
                guard await SubscriptionStore.shared.willAutoRenew() == false else { return }

                SnackBar.shared.show(type: .subscriptionCancelled)
                // 해지하면 카드의 '다음 결제일' 이 사라집니다. 서버에 다시 묻습니다.
                self.viewModel.fetchMembership()
            }
        }
        sheet.modalPresentationStyle = .overFullScreen
        present(sheet, animated: false)
    }
}

// MARK: - 목록

extension PaymentHistoryViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int {
        viewModel.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.sections[section].items.count
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let header = tableView.dequeueReusableHeaderFooterView(
            withIdentifier: PaymentHistorySectionHeaderView.reuseIdentifier)
        (header as? PaymentHistorySectionHeaderView)?.configure(title: viewModel.sections[section].title)
        return header
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: PaymentHistoryCell.reuseIdentifier, for: indexPath)
        if let cell = cell as? PaymentHistoryCell, let payment = viewModel.item(at: indexPath) {
            cell.configure(with: payment)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        viewModel.loadNextIfNeeded(indexPath: indexPath)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // 상세는 결제 건 번호로 다시 받아 옵니다. 번호가 없으면 들어갈 수 없습니다.
        guard let id = viewModel.item(at: indexPath)?.id else { return }
        navigationController?.pushViewController(PaymentDetailViewController(paymentId: id),
                                                 animated: true)
    }
}
