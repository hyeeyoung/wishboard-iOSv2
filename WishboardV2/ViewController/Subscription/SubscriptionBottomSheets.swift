//
//  SubscriptionBottomSheets.swift
//  WishboardV2
//
//  구독 관련 바텀시트 세 종류와 그 공통 틀.
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

// MARK: - 공통 틀

/// 어두워진 배경 위로 아래에서 올라오는 시트.
///
/// 내용은 `contentView` 에 담고, 높이는 그 안의 제약으로 정해집니다.
class DimmedBottomSheetViewController: UIViewController {

    /// 시트가 내려가 있을 때의 위치. 어떤 높이에서도 가려지도록 넉넉히 둡니다.
    private static let hiddenOffset: CGFloat = 1000

    private let dimView = UIView().then {
        $0.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        $0.alpha = 0
    }

    let sheetView = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 20
        $0.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    }

    /// 내용을 담는 영역. 아래쪽은 홈 인디케이터만큼 더 띄웁니다.
    let contentView = UIView()

    /// 내용과 시트 아래 끝 사이의 간격. 홈 인디케이터가 있는 기기에서는 그만큼 늘어납니다.
    private var contentBottomInset: CGFloat = 16

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        view.addSubview(dimView)
        view.addSubview(sheetView)
        sheetView.addSubview(contentView)

        dimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        sheetView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalToSuperview().offset(Self.hiddenOffset)
        }

        // 아래쪽을 화면이 아니라 시트에 묶어야 시트를 내릴 때 내용도 같이 내려갑니다.
        contentView.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
            make.bottom.equalToSuperview().offset(-contentBottomInset)
        }

        dimView.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(dimTapped))
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIView.animate(withDuration: 0.3) {
            self.dimView.alpha = 1
            self.sheetView.snp.updateConstraints { make in
                make.bottom.equalToSuperview().offset(0)
            }
            self.view.layoutIfNeeded()
        }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()

        let inset = 16 + view.safeAreaInsets.bottom
        guard inset != contentBottomInset else { return }
        contentBottomInset = inset

        contentView.snp.updateConstraints { make in
            make.bottom.equalToSuperview().offset(-inset)
        }
    }

    /// 배경을 눌러 닫았을 때. 하위 클래스가 필요하면 가로챕니다.
    @objc func dimTapped() {
        closeSheet()
    }

    func closeSheet(completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.3, animations: {
            self.dimView.alpha = 0
            self.sheetView.snp.updateConstraints { make in
                make.bottom.equalToSuperview().offset(Self.hiddenOffset)
            }
            self.view.layoutIfNeeded()
        }) { _ in
            self.dismiss(animated: false, completion: completion)
        }
    }

    // MARK: 자주 쓰는 조각

    /// 검정 배경의 주 버튼.
    static func primaryButton(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.backgroundColor = .gray_700
        button.layer.cornerRadius = 12
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: TypoStyle.SuitH4.font as Any,
            .foregroundColor: UIColor.white,
        ]), for: .normal)
        return button
    }

    /// 테두리만 있는 보조 버튼.
    static func secondaryButton(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.backgroundColor = .white
        button.layer.cornerRadius = 12
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.gray_100.cgColor
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: TypoStyle.SuitH4.font as Any,
            .foregroundColor: UIColor.gray_700,
        ]), for: .normal)
        return button
    }

    static func closeButton() -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(Image.quit, for: .normal)
        button.tintColor = .gray_700
        return button
    }
}

// MARK: - 이용 기록 제공 동의

/// 결제를 마친 직후 한 번만 띄우는 시트.
final class UsageConsentBottomSheet: DimmedBottomSheetViewController {

    private let titleLabel = UILabel().then { $0.numberOfLines = 0 }
    private let bodyLabel = UILabel().then { $0.numberOfLines = 0 }
    private let infoBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }
    private let footnoteLabel = UILabel().then { $0.numberOfLines = 0 }
    private let declineButton = DimmedBottomSheetViewController.secondaryButton("동의 안 함")
    private let agreeButton = DimmedBottomSheetViewController.primaryButton("동의하기")

    override func viewDidLoad() {
        super.viewDidLoad()

        // 어떤 방법으로 닫더라도 다시 띄우지 않습니다.
        UserManager.hasAnsweredUsageConsent = true

        titleLabel.text = "Plus 이용 기록 제공에\n동의해 주세요"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)

        bodyLabel.text = "구독 환불을 요청하면 Apple이 환불 심사를 위해 이용 기록을 요청할 수 있어요. 동의하시면 아래 정보를 Apple에 제공해요."
        bodyLabel.textColor = .gray_600
        bodyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        footnoteLabel.text = "동의하지 않아도 Plus 혜택은 그대로 이용할 수 있어요."
        footnoteLabel.textColor = .gray_200
        footnoteLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)

        let itemStack = UIStackView(arrangedSubviews: [
            Self.checkRow("Plus 기능을 얼마나 사용했는지"),
            Self.checkRow("Plus 기능이 정상적으로 제공됐는지"),
        ]).then {
            $0.axis = .vertical
            $0.spacing = 12
        }
        infoBox.addSubview(itemStack)
        itemStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        let buttonStack = UIStackView(arrangedSubviews: [declineButton, agreeButton]).then {
            $0.axis = .horizontal
            $0.spacing = 8
            $0.distribution = .fillEqually
        }

        [titleLabel, bodyLabel, infoBox, footnoteLabel, buttonStack].forEach { contentView.addSubview($0) }

        titleLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalToSuperview().offset(28)
        }
        bodyLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
        }
        infoBox.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(bodyLabel.snp.bottom).offset(20)
        }
        footnoteLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(infoBox.snp.bottom).offset(12)
        }
        buttonStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(footnoteLabel.snp.bottom).offset(24)
            make.height.equalTo(52)
            make.bottom.equalToSuperview()
        }

        declineButton.addTarget(self, action: #selector(declineTapped), for: .touchUpInside)
        agreeButton.addTarget(self, action: #selector(agreeTapped), for: .touchUpInside)
    }

    @objc private func declineTapped() {
        closeSheet { SnackBar.shared.show(type: .declineUsageData) }
    }

    @objc private func agreeTapped() {
        // TODO: 동의 결과를 서버에 저장하는 API 가 아직 없습니다. 스펙이 나오면 여기서 보냅니다.
        closeSheet { SnackBar.shared.show(type: .agreeUsageData) }
    }

    private static func checkRow(_ text: String) -> UIView {
        let container = UIView()
        let icon = UIImageView(image: Image.checkCircle).then { $0.contentMode = .scaleAspectFit }
        let label = UILabel().then {
            $0.text = text
            $0.textColor = .gray_700
            $0.numberOfLines = 0
        }
        label.setTypoStyleWithMultiLine(typoStyle: .SuitB3)

        container.addSubview(icon)
        container.addSubview(label)
        icon.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalTo(label.snp.firstBaseline).offset(-5)
            make.width.height.equalTo(18)
        }
        label.snp.makeConstraints { make in
            make.leading.equalTo(icon.snp.trailing).offset(10)
            make.trailing.top.bottom.equalToSuperview()
        }
        return container
    }
}

// MARK: - 구독 해지

/// 해지 버튼을 눌렀을 때 먼저 보여 주는 시트.
final class CancelSubscriptionBottomSheet: DimmedBottomSheetViewController {

    /// '그래도 해지하기' 를 눌렀을 때. 애플 구독 관리 시트로 보냅니다.
    var onConfirmCancel: (() -> Void)?

    private let titleLabel = UILabel().then { $0.numberOfLines = 0 }
    private let noticeBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }
    private let noticeLabel = UILabel().then { $0.numberOfLines = 0 }
    private let confirmButton = DimmedBottomSheetViewController.secondaryButton("그래도 해지하기")
    private let keepButton = DimmedBottomSheetViewController.primaryButton("Plus 혜택 유지하기")
    private let closeBtn = DimmedBottomSheetViewController.closeButton()

    override func viewDidLoad() {
        super.viewDidLoad()

        titleLabel.text = "구독이 끝나면 Plus 혜택이 사라져요"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)

        noticeLabel.text = "해지해도 이미 결제한 기간이 끝날 때까지 Plus를 쓸 수 있어요. 다음 결제를 막으려면 결제일 24시간 전까지 해지해 주세요."
        noticeLabel.textColor = .gray_200
        noticeLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        noticeBox.addSubview(noticeLabel)
        noticeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        let rowStack = UIStackView(arrangedSubviews: SubscriptionAfterEndRow.allRows.map {
            SubscriptionAfterEndRow.makeView($0)
        }).then {
            $0.axis = .vertical
            $0.spacing = 20
        }

        let buttonStack = UIStackView(arrangedSubviews: [confirmButton, keepButton]).then {
            $0.axis = .horizontal
            $0.spacing = 8
            $0.distribution = .fillEqually
        }

        [closeBtn, titleLabel, rowStack, noticeBox, buttonStack].forEach { contentView.addSubview($0) }

        closeBtn.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.top.equalToSuperview().offset(20)
            make.width.height.equalTo(24)
        }
        titleLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(closeBtn.snp.bottom).offset(16)
        }
        rowStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
        }
        noticeBox.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(rowStack.snp.bottom).offset(24)
        }
        buttonStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(noticeBox.snp.bottom).offset(20)
            make.height.equalTo(52)
            make.bottom.equalToSuperview()
        }

        closeBtn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        keepButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
    }

    @objc private func closeTapped() {
        closeSheet()
    }

    @objc private func confirmTapped() {
        closeSheet { [weak self] in self?.onConfirmCancel?() }
    }
}

// MARK: - 구독이 끝나면

/// '그대로 / 보관 / 제한 / 다시 노출' 한 줄. 해지 시트와 유의사항 화면이 같이 씁니다.
enum SubscriptionAfterEndRow {

    struct Item {
        let label: String
        let labelColor: UIColor
        let description: String
    }

    static let allRows: [Item] = [
        Item(label: "그대로", labelColor: .green_700,
             description: "기본 폴더와 아이템은 지금처럼 모두 쓸 수 있어요."),
        Item(label: "보관", labelColor: .green_700,
             description: "컬렉션과 그 안의 폴더, 아이템은 지우지 않고 보관해요. 조회, 삭제, 아이템 정보 수정은 그대로 할 수 있고, 아이템을 컬렉션 밖 폴더로 옮길 수도 있어요."),
        Item(label: "제한", labelColor: .pink_700,
             description: "컬렉션 새로 만들기와 이름 바꾸기, 컬렉션 내 폴더 추가, 컬렉션 내 폴더에 아이템 담기, 폴더별 총 가격 확인은 이용이 제한돼요."),
        Item(label: "다시 노출", labelColor: .pink_700,
             description: "아이템 저장 후 광고가 노출돼요."),
    ]

    /// 라벨 열의 너비. '다시 노출' 이 들어갈 만큼 잡습니다.
    static let labelWidth: CGFloat = 72

    static func makeView(_ item: Item) -> UIView {
        let container = UIView()

        let label = UILabel().then {
            $0.text = item.label
            $0.font = TypoStyle.SuitH4.font
            $0.textColor = item.labelColor
        }

        let description = UILabel().then {
            $0.text = item.description
            $0.textColor = .gray_600
            $0.numberOfLines = 0
        }
        description.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        container.addSubview(label)
        container.addSubview(description)

        // 왼쪽 라벨은 설명 첫 줄의 밑선에 맞춥니다. 위를 맞추면 줄 상자 높이가 달라 한 줄 떠 보입니다.
        label.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.width.equalTo(labelWidth)
            make.firstBaseline.equalTo(description.snp.firstBaseline)
        }
        description.snp.makeConstraints { make in
            make.leading.equalTo(label.snp.trailing).offset(8)
            make.trailing.top.bottom.equalToSuperview()
        }
        return container
    }
}
