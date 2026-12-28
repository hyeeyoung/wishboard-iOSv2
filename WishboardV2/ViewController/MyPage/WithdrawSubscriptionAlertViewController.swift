//
//  WithdrawSubscriptionAlertViewController.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import UIKit
import SnapKit
import Then
import Core

/// 탈퇴하기 전에 구독 상태를 알려 주는 알럿. (#221)
///
/// 위시보드 계정을 지워도 **스토어 구독은 그대로 남습니다.** 애플·구글은 계속 돈을
/// 받아 가기 때문에, 탈퇴를 누르면 먼저 이 창을 세웁니다.
///
/// 공용 `AlertViewController` 를 쓰지 않은 이유는 생김새가 다르기 때문입니다.
/// 공용 알럿은 버튼이 가로로 나뉘는데, 여기는 경고 뱃지와 회색 정보 상자가 있고
/// 버튼이 세로로 쌓입니다.
final class WithdrawSubscriptionAlertViewController: UIViewController {

    /// 검정 버튼을 눌렀을 때. 해지하러 보내거나 창만 닫습니다.
    var primaryAction: (() -> Void)?
    /// '그래도 탈퇴하기' 를 눌렀을 때.
    var withdrawAction: (() -> Void)?

    private let warning: SubscriptionStore.WithdrawWarning

    private let dimmedView = UIView().then {
        $0.backgroundColor = .black_4
    }
    private let card = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 16
        $0.clipsToBounds = true
    }
    private let badgeImageView = UIImageView().then {
        $0.image = Image.warningBadge
        $0.contentMode = .scaleAspectFit
    }
    private let titleLabel = UILabel().then {
        $0.textColor = .gray_700
        $0.textAlignment = .center
        $0.numberOfLines = 0
    }
    private let messageLabel = UILabel().then {
        $0.textColor = .gray_600
        $0.textAlignment = .center
        $0.numberOfLines = 0
    }
    /// 결제일·금액을 담는 회색 상자. 담을 게 없으면 통째로 숨깁니다.
    private let infoBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 8
    }
    private let infoStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 10
    }
    private let primaryButton = UIButton().then {
        $0.backgroundColor = .gray_700
        $0.layer.cornerRadius = 12
    }
    private let withdrawButton = UIButton()

    init(warning: SubscriptionStore.WithdrawWarning) {
        self.warning = warning
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        // 화면 전체가 한 번에 떠오릅니다.
        //
        // 전에는 이 전환(약 0.35초)이 끝난 **뒤에** 어두운 배경을 따로 0.2초 동안
        // 띄웠습니다. 둘이 이어 붙어 창이 늦게 뜨는 것처럼 보였고, 배경이 카드보다
        // 뒤늦게 깔렸습니다. 배경도 이 전환에 같이 태웁니다.
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        setupViews()
        setupConstraints()
        applyWarning()

        primaryButton.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)
        withdrawButton.addTarget(self, action: #selector(withdrawTapped), for: .touchUpInside)
    }

    private func setupViews() {
        view.addSubview(dimmedView)
        view.addSubview(card)
        [badgeImageView, titleLabel, messageLabel, infoBox, primaryButton, withdrawButton]
            .forEach { card.addSubview($0) }
        infoBox.addSubview(infoStack)
    }

    private func setupConstraints() {
        dimmedView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        card.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.horizontalEdges.equalToSuperview().inset(20)
        }
        badgeImageView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.centerX.equalToSuperview()
            make.size.equalTo(48)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(badgeImageView.snp.bottom).offset(12)
            make.horizontalEdges.equalToSuperview().inset(22)
        }
        messageLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.horizontalEdges.equalToSuperview().inset(22)
        }
        infoBox.snp.makeConstraints { make in
            make.top.equalTo(messageLabel.snp.bottom).offset(20)
            make.horizontalEdges.equalToSuperview().inset(22)
        }
        infoStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(14)
        }
        primaryButton.snp.makeConstraints { make in
            make.top.equalTo(infoBox.snp.bottom).offset(20)
            make.horizontalEdges.equalToSuperview().inset(22)
            make.height.equalTo(52)
        }
        withdrawButton.snp.makeConstraints { make in
            make.top.equalTo(primaryButton.snp.bottom).offset(8)
            make.horizontalEdges.equalToSuperview().inset(22)
            make.height.equalTo(44)
            make.bottom.equalToSuperview().offset(-12)
        }
    }

    private func applyWarning() {
        let title: String
        let message: String
        let primaryTitle: String
        var rows: [(String, String)] = []

        switch warning {
        case .autoRenewing(let storeName, let nextChargeDate, let price):
            title = "구독을 먼저 해지해 주세요"
            message = """
            탈퇴해도 \(storeName) 구독은 자동으로 해지되지 않아요. \
            해지하지 않으면 탈퇴 후에도 결제가 계속돼요.
            """
            primaryTitle = "구독 해지하러 가기"
            if let nextChargeDate { rows.append(("다음 결제일", nextChargeDate)) }
            if let price { rows.append(("결제 금액", price)) }

        case .freeTrial(let storeName, let firstChargeDate, let price):
            title = "무료 체험을 먼저 해지해 주세요"
            message = """
            탈퇴해도 \(storeName) 의 무료 체험은 자동으로 해지되지 않아요. \
            해지하지 않으면 체험이 끝난 뒤 결제가 시작돼요.
            """
            primaryTitle = "체험 해지하러 가기"
            if let firstChargeDate { rows.append(("첫 결제일", firstChargeDate)) }
            if let price { rows.append(("결제 금액", price)) }

        case .cancelled(let usableUntil):
            title = "남은 Plus 기간이 함께 사라져요"
            message = """
            구독은 이미 해지되어 더 결제되지 않아요. \
            다만 탈퇴하면 남은 기간의 Plus 혜택도 바로 쓸 수 없어요.
            """
            primaryTitle = "계속 이용하기"
            if let usableUntil { rows.append(("Plus 이용 가능", "\(usableUntil)까지")) }
        }

        titleLabel.text = title
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)
        titleLabel.restoreTextAlignment(.center)
        messageLabel.text = message
        messageLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD1)
        messageLabel.restoreTextAlignment(.center)

        setTitle(primaryButton, primaryTitle, color: .white, typo: .SuitH3)
        setTitle(withdrawButton, "그래도 탈퇴하기", color: .gray_300, typo: .SuitB1)

        rows.forEach { infoStack.addArrangedSubview(Self.infoRow(label: $0.0, value: $0.1)) }

        // 서버가 만료일도 주기도 못 알려 주면 담을 게 없습니다. 빈 상자를 띄우지 않습니다.
        infoBox.isHidden = rows.isEmpty
        if rows.isEmpty {
            primaryButton.snp.remakeConstraints { make in
                make.top.equalTo(messageLabel.snp.bottom).offset(20)
                make.horizontalEdges.equalToSuperview().inset(22)
                make.height.equalTo(52)
            }
        }
    }

    /// `다음 결제일        2027.01.12` 한 줄.
    private static func infoRow(label: String, value: String) -> UIView {
        let row = UIView()
        let labelView = UILabel().then {
            $0.text = label
            $0.setTypoStyleWithSingleLine(typoStyle: .SuitD2)
            $0.textColor = .gray_300
        }
        let valueView = UILabel().then {
            $0.text = value
            $0.setTypoStyleWithSingleLine(typoStyle: .SuitB2)
            $0.textColor = .gray_700
            $0.textAlignment = .right
        }
        row.addSubview(labelView)
        row.addSubview(valueView)
        labelView.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
        }
        valueView.snp.makeConstraints { make in
            make.trailing.top.bottom.equalToSuperview()
            make.leading.greaterThanOrEqualTo(labelView.snp.trailing).offset(8)
        }
        labelView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return row
    }

    private func setTitle(_ button: UIButton, _ title: String, color: UIColor, typo: TypoStyle) {
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: typo.font as Any,
            .foregroundColor: color,
        ]), for: .normal)
    }

    @objc private func primaryTapped() {
        primaryAction?()
    }

    @objc private func withdrawTapped() {
        withdrawAction?()
    }
}
