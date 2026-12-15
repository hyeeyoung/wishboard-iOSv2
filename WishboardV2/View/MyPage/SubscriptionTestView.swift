//
//  SubscriptionTestView.swift
//  WishboardV2
//
//  구독 결제 테스트 화면의 UI 입니다. 디버그 전용이라 디자인 시스템은 최소한만 따릅니다.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

/// 테스트 화면에서 누를 수 있는 동작들.
enum SubscriptionTestAction {
    case loadProducts
    case purchaseMonthly
    case purchaseYearly
    case sendToken
    case finishTransaction
    case serverStatus
    case currentEntitlements
    case subscriptionStatus
    case latestTransaction
    case allTransactions
    case appTransaction
    case restore
    case manageSubscriptions
    case refund
    case copyJWS
    case decodeJWS
    case saveServerSettings
    case copyLog
    case clearLog
}

final class SubscriptionTestView: UIView {

    // MARK: - Output

    var onAction: ((SubscriptionTestAction) -> Void)?

    // MARK: - Views

    private let toolbar = ToolBar()

    private let summaryLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_600
        $0.numberOfLines = 0
        $0.text = "상품을 먼저 불러와 주세요."
    }

    private let summaryContainer = UIView().then {
        $0.backgroundColor = .gray_50
    }

    private let loadingIndicator = UIActivityIndicatorView(style: .medium).then {
        $0.hidesWhenStopped = true
        $0.color = .gray_300
    }

    private let scrollView = UIScrollView().then {
        $0.showsVerticalScrollIndicator = true
        $0.keyboardDismissMode = .onDrag
    }

    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 8
    }

    // 서버 설정 입력
    let apiVersionControl = UISegmentedControl(items: ["v2", "v3"])

    let verifyPathField = UITextField().then {
        $0.placeholder = "/user/membership/verify"
        $0.backgroundColor = .gray_50
        $0.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        $0.textColor = .gray_700
        $0.layer.cornerRadius = 6
        $0.setLeftPaddingPoints(10)
        $0.autocapitalizationType = .none
        $0.autocorrectionType = .no
        $0.spellCheckingType = .no
        $0.clearButtonMode = .whileEditing
    }

    let statusPathField = UITextField().then {
        $0.placeholder = "/user/membership"
        $0.backgroundColor = .gray_50
        $0.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        $0.textColor = .gray_700
        $0.layer.cornerRadius = 6
        $0.setLeftPaddingPoints(10)
        $0.autocapitalizationType = .none
        $0.autocorrectionType = .no
        $0.spellCheckingType = .no
        $0.clearButtonMode = .whileEditing
    }

    // 로그
    private let logHeader = UIView().then {
        $0.backgroundColor = .gray_50
    }

    private let logTitleLabel = UILabel().then {
        $0.text = "로그"
        $0.font = TypoStyle.SuitH5.font
        $0.textColor = .gray_600
    }

    private let logCopyButton = UIButton().then {
        $0.setTitle("복사", for: .normal)
        $0.setTitleColor(.gray_600, for: .normal)
        $0.titleLabel?.font = TypoStyle.SuitH5.font
    }

    private let logClearButton = UIButton().then {
        $0.setTitle("지우기", for: .normal)
        $0.setTitleColor(.gray_600, for: .normal)
        $0.titleLabel?.font = TypoStyle.SuitH5.font
    }

    private let logTextView = UITextView().then {
        $0.isEditable = false
        $0.font = UIFont.monospacedSystemFont(ofSize: 10.5, weight: .regular)
        $0.textColor = .gray_700
        $0.backgroundColor = .white
        $0.textContainerInset = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        $0.alwaysBounceVertical = true
    }

    // MARK: - Initializer

    init() {
        super.init(frame: .zero)
        self.backgroundColor = .white
        setupViews()
        setupConstraints()
        buildButtons()
        setupActions()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        addSubview(toolbar)
        toolbar.configure(title: "구독 결제 테스트")

        summaryContainer.addSubview(summaryLabel)
        summaryContainer.addSubview(loadingIndicator)
        addSubview(summaryContainer)

        scrollView.addSubview(contentStack)
        addSubview(scrollView)

        logHeader.addSubview(logTitleLabel)
        logHeader.addSubview(logClearButton)
        logHeader.addSubview(logCopyButton)
        addSubview(logHeader)
        addSubview(logTextView)
    }

    private func setupConstraints() {
        summaryContainer.snp.makeConstraints { make in
            make.top.equalTo(toolbar.snp.bottom)
            make.horizontalEdges.equalToSuperview()
        }

        summaryLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.trailing.equalTo(loadingIndicator.snp.leading).offset(-8)
            make.verticalEdges.equalToSuperview().inset(10)
        }

        loadingIndicator.snp.makeConstraints { make in
            make.width.equalTo(20)
            make.trailing.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
        }

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(summaryContainer.snp.bottom)
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalTo(logHeader.snp.top)
        }

        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 12, left: 16, bottom: 20, right: 16))
            make.width.equalTo(scrollView).offset(-32)
        }

        logHeader.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.height.equalTo(34)
            make.bottom.equalTo(logTextView.snp.top)
        }

        logTitleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
        }

        logCopyButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
        }

        logClearButton.snp.makeConstraints { make in
            make.trailing.equalTo(logCopyButton.snp.leading).offset(-16)
            make.centerY.equalToSuperview()
        }

        logTextView.snp.makeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.height.equalTo(self).multipliedBy(0.36)
        }
    }

    private func setupActions() {
        logCopyButton.addTarget(self, action: #selector(didTapLogCopy), for: .touchUpInside)
        logClearButton.addTarget(self, action: #selector(didTapLogClear), for: .touchUpInside)
    }

    @objc private func didTapLogCopy() { onAction?(.copyLog) }
    @objc private func didTapLogClear() { onAction?(.clearLog) }

    // MARK: - 버튼 구성

    private func buildButtons() {
        addSection("① 애플 세팅 확인", caption: "여기서 상품이 0개면 결제 자체가 불가능합니다.")
        addButton("구독 상품 정보 불러오기", action: .loadProducts, style: .primary)

        addSection("② 결제", caption: "구매 → 구매 확인(verify) → 서버 200 확인 → 완료 처리 순서입니다. 구독 중에 다른 요금제를 사면 스토어가 변경으로 처리합니다.")
        addButton("월간 구독 구매 (1,900원)", action: .purchaseMonthly, style: .primary)
        addButton("연간 구독 구매 (19,000원)", action: .purchaseYearly, style: .primary)
        addButton("구매 확인 (결제·복원 공통) — POST verify", action: .sendToken, style: .primary)
        addButton("거래 완료 처리 (finish)", action: .finishTransaction)

        addSection("③ 상태 조회", caption: "서버 구독 상태는 GET /user 응답의 membership 필드입니다.")
        addButton("서버 구독 상태 조회 — GET /user", action: .serverStatus, style: .primary)
        addButton("현재 구독 권한 (로컬)", action: .currentEntitlements)
        addButton("구독 상태 상세 (자동 갱신·유예 기간)", action: .subscriptionStatus)
        addButton("최신 거래 조회", action: .latestTransaction)
        addButton("전체 거래 내역", action: .allTransactions)
        addButton("앱 영수증 (AppTransaction)", action: .appTransaction)

        addSection("④ 복원 · 해지 · 환불", caption: "복원용 API 는 따로 없습니다. 복원한 거래를 결제 때와 같은 verify 로 보냅니다. 해지는 애플 시트에서만 가능하고 남은 기간까지는 유지됩니다.")
        addButton("구매 복원 (AppStore.sync)", action: .restore)
        addButton("구독 관리 열기 (해지)", action: .manageSubscriptions)
        addButton("환불 요청", action: .refund)

        addSection("⑤ JWS", caption: "서버는 transactionId 만 받습니다. 아래는 값 대조용 디버그 기능입니다.")
        addButton("JWS 클립보드 복사", action: .copyJWS)
        addButton("JWS 내용 펼쳐 보기", action: .decodeJWS)

        addSection("⑥ 서버 설정", caption: "경로를 고치면 기기에 저장됩니다. 앞의 /v2 는 빼고 적어 주세요 (붙여 적어도 걸러냅니다).")
        addServerSettings()
    }

    private enum ButtonStyle {
        case primary
        case normal
    }

    private func addSection(_ title: String, caption: String? = nil) {
        if !contentStack.arrangedSubviews.isEmpty {
            let spacer = UIView()
            spacer.snp.makeConstraints { $0.height.equalTo(10) }
            contentStack.addArrangedSubview(spacer)
        }

        let label = UILabel().then {
            $0.text = title
            $0.font = TypoStyle.SuitH4.font
            $0.textColor = .gray_700
        }
        contentStack.addArrangedSubview(label)

        if let caption = caption {
            let captionLabel = UILabel().then {
                $0.text = caption
                $0.font = TypoStyle.SuitD3.font
                $0.textColor = .gray_300
                $0.numberOfLines = 0
            }
            contentStack.addArrangedSubview(captionLabel)
        }
    }

    private func addButton(_ title: String, action: SubscriptionTestAction, style: ButtonStyle = .normal) {
        var config = UIButton.Configuration.plain()
        config.title = title
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        config.background.cornerRadius = 8
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = TypoStyle.SuitB2.font
            return outgoing
        }

        switch style {
        case .primary:
            config.background.backgroundColor = .green_500
            config.baseForegroundColor = .gray_700
        case .normal:
            config.background.backgroundColor = .gray_50
            config.baseForegroundColor = .gray_600
        }

        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .leading
        button.snp.makeConstraints { $0.height.equalTo(44) }
        button.addAction(UIAction { [weak self] _ in
            self?.onAction?(action)
        }, for: .touchUpInside)

        contentStack.addArrangedSubview(button)
    }

    private func addServerSettings() {
        apiVersionControl.selectedSegmentIndex = 0
        contentStack.addArrangedSubview(apiVersionControl)

        contentStack.addArrangedSubview(fieldLabel("검증 (POST)"))
        verifyPathField.snp.makeConstraints { $0.height.equalTo(40) }
        contentStack.addArrangedSubview(verifyPathField)

        contentStack.addArrangedSubview(fieldLabel("상태 조회 (GET)"))
        statusPathField.snp.makeConstraints { $0.height.equalTo(40) }
        contentStack.addArrangedSubview(statusPathField)

        addButton("서버 설정 저장", action: .saveServerSettings)
    }

    private func fieldLabel(_ text: String) -> UILabel {
        UILabel().then {
            $0.text = text
            $0.font = TypoStyle.SuitD3.font
            $0.textColor = .gray_300
        }
    }

    // MARK: - 외부 갱신

    func setBackButtonAction(_ delegate: ToolBarDelegate) {
        toolbar.delegate = delegate
    }

    func updateSummary(_ text: String) {
        summaryLabel.text = text
    }

    func updateBusy(_ isBusy: Bool) {
        isBusy ? loadingIndicator.startAnimating() : loadingIndicator.stopAnimating()
    }

    func updateLog(_ text: String) {
        logTextView.text = text
        scrollLogToBottom()
    }

    func configureServerSettings(apiVersion: Int, verifyPath: String, statusPath: String) {
        apiVersionControl.selectedSegmentIndex = apiVersion == 3 ? 1 : 0
        verifyPathField.text = verifyPath
        statusPathField.text = statusPath
    }

    private func scrollLogToBottom() {
        guard logTextView.text.count > 0 else { return }
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }
}
