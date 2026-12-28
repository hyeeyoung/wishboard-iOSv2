//
//  SubscriptionTestView.swift
//  WishboardV2
//
//  마이페이지 > 구독 상태 바꾸기.
//
//  디버그 빌드에서만 쓰는 화면입니다.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

#if DEBUG
final class SubscriptionTestView: UIView {

    // MARK: - Output

    /// 상태를 고를 때. nil 이면 '끄기' 입니다.
    var onSelect: ((SubscriptionStore.DebugMembershipPreset?) -> Void)?

    // MARK: - Views

    private let toolbar = ToolBar()

    private let summaryTitleLabel = UILabel().then {
        $0.text = "지금 상태"
        $0.font = TypoStyle.SuitH5.font
        $0.textColor = .gray_300
    }

    private let summaryLabel = UILabel().then {
        $0.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        $0.textColor = .gray_700
        $0.numberOfLines = 0
    }

    private let summaryContainer = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }

    private let scrollView = UIScrollView().then {
        $0.showsVerticalScrollIndicator = true
    }

    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 8
    }

    /// 프리셋별 버튼. 고른 것에 표시를 하려고 들고 있습니다.
    private var presetButtons: [SubscriptionStore.DebugMembershipPreset: UIButton] = [:]
    private var offButton: UIButton?

    // MARK: - Initializer

    init() {
        super.init(frame: .zero)
        self.backgroundColor = .white
        setupViews()
        setupConstraints()
        buildButtons()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 화면 구성

    private func setupViews() {
        addSubview(toolbar)
        toolbar.configure(title: "구독 상태 바꾸기")

        summaryContainer.addSubview(summaryTitleLabel)
        summaryContainer.addSubview(summaryLabel)
        addSubview(summaryContainer)

        scrollView.addSubview(contentStack)
        addSubview(scrollView)
    }

    private func setupConstraints() {
        // 상단바 제약은 `ToolBar.configure(title:)` 가 직접 겁니다.
        // 여기서 또 걸면 서로 어긋나 레이아웃이 깨집니다.
        summaryContainer.snp.makeConstraints { make in
            make.top.equalTo(toolbar.snp.bottom).offset(12)
            make.horizontalEdges.equalToSuperview().inset(16)
        }
        summaryTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.horizontalEdges.equalToSuperview().inset(14)
        }
        summaryLabel.snp.makeConstraints { make in
            make.top.equalTo(summaryTitleLabel.snp.bottom).offset(6)
            make.horizontalEdges.equalToSuperview().inset(14)
            make.bottom.equalToSuperview().offset(-12)
        }

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(summaryContainer.snp.bottom).offset(16)
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalToSuperview()
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 0, left: 16, bottom: 24, right: 16))
            make.width.equalTo(scrollView).offset(-32)
        }
    }

    // MARK: - 버튼 구성

    private func buildButtons() {
        addCaption("결제 없이 구독 상태만 바꿔 화면을 봅니다. 서버가 내려줄 법한 응답을 그대로 만들어 넣기 때문에, 고른 상태가 앱 전체에 바로 반영되고 앱을 껐다 켜도 유지됩니다.\n\n켜져 있는 동안에는 서버 응답을 받아도 덮어쓰지 않습니다. 결제 내역 목록만은 서버에서 받아오는 자료라 빈 화면으로 남습니다.")

        for preset in SubscriptionStore.DebugMembershipPreset.allCases {
            let button = makeButton(preset.title, isPrimary: true)
            button.addAction(UIAction { [weak self] _ in
                self?.onSelect?(preset)
            }, for: .touchUpInside)
            presetButtons[preset] = button
            contentStack.addArrangedSubview(button)
        }

        let spacer = UIView()
        spacer.snp.makeConstraints { $0.height.equalTo(10) }
        contentStack.addArrangedSubview(spacer)

        let off = makeButton("끄기 (서버 값으로 되돌리기)", isPrimary: false)
        off.addAction(UIAction { [weak self] _ in
            self?.onSelect?(nil)
        }, for: .touchUpInside)
        offButton = off
        contentStack.addArrangedSubview(off)
    }

    private func addCaption(_ text: String) {
        let label = UILabel().then {
            $0.text = text
            $0.font = TypoStyle.SuitD3.font
            $0.textColor = .gray_300
            $0.numberOfLines = 0
        }
        contentStack.addArrangedSubview(label)

        let spacer = UIView()
        spacer.snp.makeConstraints { $0.height.equalTo(6) }
        contentStack.addArrangedSubview(spacer)
    }

    private func makeButton(_ title: String, isPrimary: Bool) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.title = title
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        config.background.cornerRadius = 8
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = TypoStyle.SuitB2.font
            return outgoing
        }
        config.background.backgroundColor = isPrimary ? .green_500 : .gray_50
        config.baseForegroundColor = isPrimary ? .gray_700 : .gray_600

        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .leading
        button.snp.makeConstraints { $0.height.equalTo(44) }
        return button
    }

    // MARK: - 외부 갱신

    func setBackButtonAction(_ delegate: ToolBarDelegate) {
        toolbar.delegate = delegate
    }

    func updateSummary(_ text: String) {
        summaryLabel.text = text
    }

    /// 지금 고른 것에만 표시를 남깁니다.
    func updateSelection(_ selected: SubscriptionStore.DebugMembershipPreset?) {
        for (preset, button) in presetButtons {
            let isOn = preset == selected
            button.configuration?.title = isOn ? "✓ \(preset.title)" : preset.title
            button.configuration?.background.backgroundColor = isOn ? .green_500 : .gray_50
            button.configuration?.baseForegroundColor = isOn ? .gray_700 : .gray_600
        }
        let isOff = selected == nil
        offButton?.configuration?.title = isOff ? "✓ 끄기 (서버 값을 따르는 중)" : "끄기 (서버 값으로 되돌리기)"
    }
}
#endif
