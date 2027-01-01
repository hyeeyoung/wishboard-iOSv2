//
//  PaymentDetailViewController.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import UIKit
import SnapKit
import Then
import Combine
import MessageUI
import Core

/// 결제 내역 상세. (#228)
///
/// 결제 한 건이 어떻게 처리됐는지 보여 주고, 환불이 필요하면 어디로 가야 하는지 알려 줍니다.
/// 환불과 해지는 모두 스토어에서 이뤄져서, 이 화면에서 할 수 있는 일은 없습니다.
final class PaymentDetailViewController: UIViewController, ToolBarDelegate {

    private let viewModel: PaymentDetailViewModel
    private var cancellables = Set<AnyCancellable>()

    private let toolBar = ToolBar()
    private let scrollView = UIScrollView().then {
        $0.alwaysBounceVertical = true
        $0.showsVerticalScrollIndicator = false
    }
    private let contentView = UIView()

    /// 딱지·금액·상품명이 들어가는 맨 위 묶음.
    private let headerStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .center
        $0.spacing = 8
    }
    private let badgeHolder = UIView()
    private let priceLabel = UILabel().then { $0.textAlignment = .center }
    private let productLabel = UILabel().then { $0.textAlignment = .center }

    /// 상단과 정보 영역을 가르는 회색 띠.
    private let separator = UIView().then { $0.backgroundColor = .gray_50 }

    private let rowStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 24
    }

    private let calloutView = PaymentDetailCalloutView()

    init(paymentId: Int) {
        self.viewModel = PaymentDetailViewModel(paymentId: paymentId)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        navigationController?.navigationBar.isHidden = true

        // 상세는 제목 없이 뒤로가기만 둡니다.
        toolBar.configure(title: "")
        toolBar.delegate = self

        setupLayout()
        bind()

        calloutView.onStoreTap = { [weak self] in self?.storeTapped() }
        calloutView.onContactTap = { [weak self] in self?.contactTapped() }

        viewModel.fetch()
    }

    private func setupLayout() {
        view.addSubview(toolBar)
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)

        headerStack.addArrangedSubview(badgeHolder)
        headerStack.addArrangedSubview(priceLabel)
        headerStack.addArrangedSubview(productLabel)
        headerStack.setCustomSpacing(12, after: badgeHolder)
        headerStack.setCustomSpacing(8, after: priceLabel)

        [headerStack, separator, rowStack, calloutView].forEach { contentView.addSubview($0) }

        toolBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.horizontalEdges.equalToSuperview()
            make.height.equalTo(42)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(toolBar.snp.bottom)
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
            // 내용이 짧아도 콜아웃을 아래쪽에 두기 위해 화면 높이만큼은 차지하게 둡니다.
            make.height.greaterThanOrEqualTo(scrollView.frameLayoutGuide)
            // 내용이 짧을 때 높이를 화면에 딱 맞춥니다.
            //
            // 이 줄이 없으면 높이가 하나로 정해지지 않습니다. 콜아웃이 아래에 붙어 있어
            // 내용만으로는 '여기까지' 가 안 나오기 때문입니다. **이 자리에서 끊어 줘야**
            // 콜아웃이 제 높이를 지킨 채 내려갑니다. 콜아웃 쪽에서 끊으면 상자가 늘어납니다.
            make.height.equalTo(scrollView.frameLayoutGuide).priority(.low)
        }

        headerStack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(32)
            make.horizontalEdges.equalToSuperview().inset(20)
        }
        separator.snp.makeConstraints { make in
            make.top.equalTo(headerStack.snp.bottom).offset(32)
            make.horizontalEdges.equalToSuperview()
            make.height.equalTo(8)
        }
        rowStack.snp.makeConstraints { make in
            make.top.equalTo(separator.snp.bottom).offset(28)
            make.horizontalEdges.equalToSuperview().inset(20)
        }
        // 콜아웃은 내용에서 32 이상 떨어뜨리고, 자리가 남으면 아래쪽으로 내려 붙입니다. (이슈 #228)
        //
        // 높이는 건드리지 않습니다. 위아래를 모두 잡아 두면 상자가 제 내용보다 길게
        // **늘어나서**, 글과 링크 사이에 빈 공간이 생깁니다.
        calloutView.snp.makeConstraints { make in
            make.top.greaterThanOrEqualTo(rowStack.snp.bottom).offset(32)
            make.horizontalEdges.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().offset(-64)
        }
    }

    private func bind() {
        viewModel.$detail
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.render() }
            .store(in: &cancellables)

        viewModel.$isLoading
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

        viewModel.$didFail
            .receive(on: DispatchQueue.main)
            .sink { [weak self] didFail in
                guard didFail else { return }
                SnackBar.shared.show(type: .errorMessage)
                self?.navigationController?.popViewController(animated: true)
            }
            .store(in: &cancellables)
    }

    private func render() {
        guard viewModel.detail != nil else { return }
        let status = viewModel.status

        // 딱지는 글씨가 정해진 뷰라 그릴 때마다 새로 답니다.
        badgeHolder.subviews.forEach { $0.removeFromSuperview() }
        badgeHolder.isHidden = status == nil
        if let status = status {
            // 환불된 건만 분홍이고 나머지는 회색입니다. (이슈 #228 에서 바뀐 부분)
            // 반경을 주지 않아 높이의 절반으로 둥글려집니다. (알약)
            let pill = PillLabel(text: status.badgeLabel,
                                 typo: .SuitB3,
                                 textColor: status.isRefunded ? .pink_700 : .gray_600,
                                 backgroundColor: status.isRefunded ? .pink_200 : .gray_50)
            badgeHolder.addSubview(pill)
            pill.snp.makeConstraints { make in make.edges.equalToSuperview() }
        }

        priceLabel.text = viewModel.priceText ?? "-"
        priceLabel.textColor = .gray_700
        // 디자인 시스템에 32pt 가 없어 폰트를 직접 지정합니다.
        priceLabel.font = UIFont.Suit(size: 32, family: .Bold)

        productLabel.text = viewModel.productTitle
        productLabel.textColor = .gray_300
        productLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD1)

        rowStack.arrangedSubviews.forEach {
            rowStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        viewModel.rows.forEach { row in
            let rowView = PaymentDetailRowView()
            rowView.configure(with: row)
            if row.isCopyable {
                rowView.onCopyTap = { [weak self] in self?.copyOrderId() }
            }
            rowStack.addArrangedSubview(rowView)
        }

        calloutView.configure(for: status, store: viewModel.detail?.store)
    }

    // MARK: - 동작

    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    private func copyOrderId() {
        guard let orderId = viewModel.orderId else { return }
        UIPasteboard.general.string = orderId
        SnackBar.shared.show(type: .custom("주문 번호를 복사했어요."))
    }

    /// 스토어로 보냅니다.
    ///
    /// 체험 중이면 해지하러 가는 길이라 구독 관리 화면으로 보냅니다. 그 밖에는 환불을
    /// 넣는 길이라, 될 수 있으면 **앱 안에서** 애플 환불 요청 시트를 띄웁니다.
    ///
    /// 앱 안에서 띄우려면 그 거래가 이 기기에 있어야 합니다. 안드로이드에서 결제했거나
    /// 다른 Apple 계정으로 결제한 구독은 찾을 수 없어서, 그때는 전처럼 애플 환불 요청
    /// 페이지로 보냅니다.
    /// 이 결제 건을 **어느 스토어에서** 했는지.
    ///
    /// 지금 구독 상태의 스토어가 아니라 **이 건**의 스토어입니다. 예전에 구글에서
    /// 결제한 건을 보고 있을 수 있어, 둘이 다를 수 있습니다.
    private var isGooglePurchase: Bool {
        viewModel.detail?.store?.uppercased() == "GOOGLE"
    }

    private func storeTapped() {
        if viewModel.status == .trialInProgress {
            // 구글에서 결제한 건은 애플 구독 관리 시트에 나오지 않습니다.
            // 띄워 봐야 빈 화면만 보게 되어, 구글 구독 관리로 보냅니다.
            if isGooglePurchase {
                open(Self.googlePlaySubscriptionsURL)
                return
            }

            _Concurrency.Task { @MainActor in
                // 돌아온 뒤 서버에 `/verify` 를 보내 DB 를 맞춥니다. 그 응답을 받고 나서
                // 이 화면을 다시 조회해야 **해지가 반영된 값**이 보입니다.
                // 전에는 돌아와도 다시 조회하지 않아 옛 값이 그대로 남았습니다.
                await SubscriptionStore.shared.openManageSubscriptions()
                LoadingView.show(in: self.view)
                await SubscriptionStore.shared.syncServerAfterStoreChange()
                LoadingView.hide(in: self.view)
                self.viewModel.fetch()
            }
            return
        }

        // 구글에서 결제한 건은 구글에서만 환불받을 수 있습니다. 애플 환불 페이지로
        // 보내면 그 계정에는 이 결제가 없어 찾지 못합니다.
        if isGooglePurchase {
            open(Self.googlePlayOrderHistoryURL)
            return
        }

        // 애플 건인데 주문 번호를 모르면 앱 안에서 환불을 넣을 수 없습니다.
        // 애플 환불 페이지로 보냅니다.
        guard let orderId = viewModel.orderId else {
            open(Self.appleRefundURL)
            return
        }

        _Concurrency.Task { @MainActor in
            // 기기에 쌓인 거래를 훑는 동안 잠깐 멈출 수 있어 로딩을 덮습니다.
            LoadingView.show(in: view)
            let outcome = await SubscriptionStore.shared.requestRefund(orderId: orderId)
            LoadingView.hide(in: view)

            switch outcome {
            case .submitted:
                // **토스트를 띄우지 않습니다.**
                //
                // StoreKit 이 주는 `.success` 는 *App Store 가 요청을 받았다* 는 뜻일 뿐,
                // 환불이 됐다는 뜻이 아닙니다. 애플 문서도 "요청의 상태이지 환불 자체의
                // 상태가 아니다" 라고 못박습니다. 게다가 시트 안에서 로그인이 안 돼
                // 아무것도 보내지 못한 채 닫아도 이 값이 돌아옵니다. 그 자리에서
                // '보냈어요' 라고 하면 사실과 다른 말을 하게 됩니다.
                //
                // 환불 여부는 애플이 며칠에 걸쳐 심사하고 **서버가 알림으로** 받습니다.
                // 그래서 서버에 다시 물어, 서버가 아는 만큼만 보여 줍니다.
                viewModel.fetch()
            case .cancelled:
                break
            case .notOnThisDevice, .failed:
                // 이 기기에서 처리할 수 없으면 전처럼 애플 페이지로 보냅니다.
                // 여기까지 온 건 애플 결제 건뿐이라 그대로 둡니다.
                open(Self.appleRefundURL)
            }
        }
    }

    /// 애플 환불 요청 페이지.
    private static let appleRefundURL = "https://reportaproblem.apple.com"

    /// 구글 구매 내역. 환불은 여기서 넣습니다.
    private static let googlePlayOrderHistoryURL = "https://play.google.com/store/account/orderhistory"

    /// 구글 구독 관리.
    private static let googlePlaySubscriptionsURL = "https://play.google.com/store/account/subscriptions"

    private func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - 문의하기

extension PaymentDetailViewController: MFMailComposeViewControllerDelegate {

    /// 마이페이지의 문의 메일과 같은 형식으로 띄웁니다.
    private func contactTapped() {
        guard MFMailComposeViewController.canSendMail() else {
            let alert = UIAlertController(title: "메일을 전송 실패",
                                          message: "아이폰 이메일 설정을 확인하고 다시 시도해주세요.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "확인", style: .default))
            present(alert, animated: true)
            return
        }

        let composeVC = MFMailComposeViewController()
        composeVC.mailComposeDelegate = self

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let accountEmail = UserManager.email ?? "unknown"

        let messageBody = """
                        안녕하세요. 위시보드 입니다. 🔫
                        문의 내용을 하단에 작성해 주세요.
                        답변은 전송주신 메일로 회신드리겠습니다. 💌
                        감사합니다. 😉
                        -------------




                        -------------
                        Account: \(accountEmail)
                        Device: \(UIDevice.current.modelName)
                        App version: \(appVersion)
                        OS Version: \(UIDevice.current.systemVersion)
                        """

        composeVC.setToRecipients(["wishboard2022@gmail.com"])
        composeVC.setSubject("위시보드에게 문의하기")
        composeVC.setMessageBody(messageBody, isHTML: false)
        present(composeVC, animated: true)
    }

    func mailComposeController(_ controller: MFMailComposeViewController,
                               didFinishWith result: MFMailComposeResult,
                               error: Error?) {
        controller.dismiss(animated: true)
    }
}

// MARK: - 정보 한 줄

/// `결제일        2026.12.12 14:32` 처럼 왼쪽에 이름, 오른쪽에 값이 오는 줄.
final class PaymentDetailRowView: UIView {

    var onCopyTap: (() -> Void)?

    private let titleLabel = UILabel()
    private let valueLabel = UILabel().then { $0.textAlignment = .right }
    private let copyButton = UIButton(type: .system).then {
        $0.setImage(Image.copyIcon.withRenderingMode(.alwaysOriginal), for: .normal)
        $0.isHidden = true
        // 복사한 뒤 체크로 바꿔 끼우는데 그림 크기가 서로 다릅니다(16x18 / 24x24).
        // 버튼이 그림을 제 크기로 그려서, 맞춰 줄이도록 해 둡니다.
        $0.imageView?.contentMode = .scaleAspectFit
        $0.contentHorizontalAlignment = .fill
        $0.contentVerticalAlignment = .fill
    }

    /// 체크를 보여 주는 시간.
    private static let copiedDuration: TimeInterval = 1.2
    /// 걸어 둔 되돌리기. 연달아 누르면 앞의 것을 취소하고 다시 겁니다.
    private var revertWork: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)

        [titleLabel, valueLabel, copyButton].forEach { addSubview($0) }

        // 값이 길어지면 값이 줄어듭니다. 이름은 짧아서 줄일 것이 없습니다.
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        titleLabel.snp.makeConstraints { make in
            make.leading.verticalEdges.equalToSuperview()
        }
        copyButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview()
            make.centerY.equalTo(titleLabel)
            make.width.equalTo(16)
            make.height.equalTo(18)
        }
        valueLabel.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(titleLabel.snp.trailing).offset(12)
            make.centerY.equalTo(titleLabel)
        }

        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(with row: PaymentDetailViewModel.Row) {
        titleLabel.text = row.title
        titleLabel.textColor = .gray_300
        titleLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD2)

        valueLabel.text = row.value
        valueLabel.textColor = .gray_700
        valueLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD2)

        // 줄을 다시 그릴 때 체크가 남아 있으면 안 됩니다.
        revertWork?.cancel()
        copyButton.setImage(Image.copyIcon.withRenderingMode(.alwaysOriginal), for: .normal)
        copyButton.isHidden = !row.isCopyable
        // 복사 버튼이 있으면 값이 버튼에 닿지 않게 자리를 비워 둡니다.
        valueLabel.snp.remakeConstraints { make in
            make.leading.greaterThanOrEqualTo(titleLabel.snp.trailing).offset(12)
            make.centerY.equalTo(titleLabel)
            if row.isCopyable {
                make.trailing.equalTo(copyButton.snp.leading).offset(-6)
            } else {
                make.trailing.equalToSuperview()
            }
        }
    }

    @objc private func copyTapped() {
        onCopyTap?()
        showCopied()
    }

    /// 복사한 걸 아이콘으로도 알려 줍니다. 잠시 뒤 원래대로 돌아옵니다.
    private func showCopied() {
        // 연달아 누르면 앞서 걸어 둔 되돌리기를 취소하고 시간을 다시 잽니다.
        // 안 그러면 두 번째 체크가 첫 번째 시간에 맞춰 일찍 사라집니다.
        revertWork?.cancel()
        setIcon(Image.checkGreen)

        let work = DispatchWorkItem { [weak self] in self?.setIcon(Image.copyIcon) }
        revertWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.copiedDuration, execute: work)
    }

    private func setIcon(_ image: UIImage) {
        let apply = {
            self.copyButton.setImage(image.withRenderingMode(.alwaysOriginal), for: .normal)
        }
        guard !UIAccessibility.isReduceMotionEnabled else {
            apply()
            return
        }
        UIView.transition(with: copyButton, duration: 0.15,
                          options: [.transitionCrossDissolve, .allowUserInteraction],
                          animations: apply)
    }
}

// MARK: - 하단 안내 콜아웃

/// 환불이나 해지를 어디서 하는지 알려 주는 회색 상자.
///
/// **체험이 끝난 건에는 이 상자가 없습니다.** 환불할 돈도, 해지할 것도 없기 때문입니다.
final class PaymentDetailCalloutView: UIView {

    var onStoreTap: (() -> Void)?
    var onContactTap: (() -> Void)?

    private let titleLabel = UILabel().then { $0.numberOfLines = 0 }
    private let bodyLabel = UILabel().then { $0.numberOfLines = 0 }
    private let storeButton = UIButton(type: .system)
    private let contactButton = UIButton(type: .system)
    private let buttonStack = UIStackView().then {
        $0.axis = .horizontal
        $0.spacing = 24
        $0.alignment = .center
    }
    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .leading
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = .gray_50
        layer.cornerRadius = 12

        [storeButton, contactButton].forEach { buttonStack.addArrangedSubview($0) }
        [titleLabel, bodyLabel, buttonStack].forEach { contentStack.addArrangedSubview($0) }
        contentStack.setCustomSpacing(16, after: titleLabel)
        contentStack.setCustomSpacing(16, after: bodyLabel)

        addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(Self.padding(hasTitle: true))
        }

        storeButton.setAttributedTitle(
            PaywallViewController.underlined("스토어로 이동하기", typo: .SuitB3, color: .gray_600), for: .normal)
        contactButton.setAttributedTitle(
            PaywallViewController.underlined("문의하기", typo: .SuitB3, color: .gray_600), for: .normal)

        storeButton.addTarget(self, action: #selector(storeTapped), for: .touchUpInside)
        contactButton.addTarget(self, action: #selector(contactTapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 상자 안쪽 여백.
    ///
    /// 제목이 있으면 상하 14, 없으면 사방 16 입니다. 좌우는 둘 다 16 입니다.
    private static func padding(hasTitle: Bool) -> UIEdgeInsets {
        let vertical: CGFloat = hasTitle ? 14 : 16
        return UIEdgeInsets(top: vertical, left: 16, bottom: vertical, right: 16)
    }

    /// 제목 유무에 맞춰 여백을 다시 잡습니다.
    ///
    /// `updateConstraints` 로 숫자만 바꿉니다. `remakeConstraints` 를 쓰면 SnapKit 이
    /// 이 뷰에 걸어 둔 제약을 모두 지워, 여기서 다시 걸지 않은 것까지 날아갑니다.
    private func applyPadding(hasTitle: Bool) {
        contentStack.snp.updateConstraints { make in
            make.edges.equalToSuperview().inset(Self.padding(hasTitle: hasTitle))
        }
    }

    func configure(for status: PaymentStatus?, store: String?) {
        // **돈이 실제로 오간 건에만 둡니다.** 남은 하나는 환불 안내입니다.
        //
        // 체험 중인 건은 아직 낸 돈이 없어 돌려받을 것도 없고, '해지하면 결제되지
        // 않는다' 는 안내도 가만히 두면 결제된다는 뜻이라 사실과 다릅니다. 체험이
        // 끝난 건도 마찬가지로 환불할 돈이 없고, 환불된 건은 이미 끝난 일이라
        // '환불이 필요하신가요?' 를 띄우면 아직 안 된 것처럼 읽힙니다.
        guard status == .paid else {
            isHidden = true
            return
        }
        isHidden = false

        titleLabel.isHidden = false
        applyPadding(hasTitle: true)
        titleLabel.text = "환불이 필요하신가요?"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH4)

        bodyLabel.text = "\(PaymentFormat.storeName(store)) 구매 내역에서 직접 요청할 수 있어요. 해결이 안 되면 문의해 주세요."
        bodyLabel.textColor = .gray_300
        bodyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
    }

    @objc private func storeTapped() { onStoreTap?() }
    @objc private func contactTapped() { onContactTap?() }
}
