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
import WBNetwork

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

/// 환불 심사용 이용 기록 제공 동의를 받는 시트.
///
/// 띄울지 말지는 **서버가 정합니다**. 앱이 기억해 둔 값으로 정하면, 기기를 바꾸거나
/// 지웠다 깔았을 때 이미 답한 사람에게 다시 묻게 됩니다. `presentIfNeeded(from:)` 를 쓰세요.
final class UsageConsentBottomSheet: DimmedBottomSheetViewController {

    /// 시트에 보여 준 콜아웃 버전. 답을 보낼 때 그대로 돌려줍니다.
    private let version: String

    /// 콜아웃에 한 줄씩 보여 줄 문구들. 서버가 내려 줍니다.
    private let calloutMessages: [String]

    init(version: String, calloutMessages: [String]) {
        self.version = version
        self.calloutMessages = calloutMessages
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private let titleLabel = UILabel().then { $0.numberOfLines = 0 }
    private let bodyLabel = UILabel().then { $0.numberOfLines = 0 }
    private let infoBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }
    private let footnoteLabel = UILabel().then { $0.numberOfLines = 0 }
    private static let declineTitle = "동의 안 함"
    private static let agreeTitle = "동의하기"

    private let declineButton = DimmedBottomSheetViewController
        .secondaryButton(UsageConsentBottomSheet.declineTitle)
    private let agreeButton = DimmedBottomSheetViewController
        .primaryButton(UsageConsentBottomSheet.agreeTitle)

    override func viewDidLoad() {
        super.viewDidLoad()

        titleLabel.text = "Plus 이용 기록 제공에\n동의해 주세요"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)

        bodyLabel.text = "구독 환불을 요청하면 Apple이 환불 심사를 위해 이용 기록을 요청할 수 있어요. 동의하시면 아래 정보를 Apple에 제공해요."
        bodyLabel.textColor = .gray_600
        bodyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        footnoteLabel.text = "동의하지 않아도 Plus 혜택은 그대로 이용할 수 있어요."
        footnoteLabel.textColor = .gray_200
        footnoteLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        // 콜아웃 문구는 서버가 내려 줍니다. 개수가 정해져 있지 않아 하나일 수도,
        // 여러 개일 수도 있습니다. 비어 있으면 상자째로 감춥니다.
        let itemStack = UIStackView(arrangedSubviews: calloutMessages.map(Self.checkRow)).then {
            $0.axis = .vertical
            $0.spacing = 12
        }
        infoBox.addSubview(itemStack)
        itemStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }
        infoBox.isHidden = calloutMessages.isEmpty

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

        // 공용 버튼의 글자는 SuitH4 인데, 이 시트의 목업은 아이템 상세의
        // '쇼핑몰로 이동하기' 와 같은 SuitH3 입니다. 공용 버튼을 건드리면 구독 해지
        // 시트까지 따라 바뀌므로, 여기서만 글자를 다시 입힙니다.
        Self.restyleTitle(declineButton, Self.declineTitle, color: .gray_700)
        Self.restyleTitle(agreeButton, Self.agreeTitle, color: .white)

        declineButton.addTarget(self, action: #selector(declineTapped), for: .touchUpInside)
        agreeButton.addTarget(self, action: #selector(agreeTapped), for: .touchUpInside)
    }

    /// 배경을 눌러도 닫히지 않습니다.
    ///
    /// 두 버튼 중 하나를 눌러야 끝납니다. 배경 탭으로 닫으면 답을 받지 못한 채 창만
    /// 사라져서, 동의도 미동의도 아닌 상태로 남습니다.
    override func dimTapped() {}

    @objc private func declineTapped() {
        answer(agreed: false)
    }

    @objc private func agreeTapped() {
        answer(agreed: true)
    }

    /// 답을 서버에 보내고 시트를 내립니다.
    ///
    /// 서버 응답을 기다리지 않고 바로 내립니다. 사용자가 버튼을 누른 순간 답은 정해졌고,
    /// 저장이 늦는다고 화면을 붙잡아 둘 이유가 없습니다. 저장에 실패하면 서버의
    /// `needsConsent` 가 계속 `true` 라 다음에 다시 묻게 됩니다.
    private func answer(agreed: Bool) {
        let version = self.version
        // 프로젝트에 `Task` 모델 타입이 따로 있어 동시성 쪽을 명시합니다.
        _Concurrency.Task {
            _ = try? await UpdateRefundDataSharingConsentUseCase()
                .execute(agreed: agreed, version: version)
        }

        // 이 시트는 탭바 위에 겹쳐 뜨기 때문에, 내려가도 아래 화면의 `viewWillAppear`
        // 가 다시 돌지 않습니다. 마이페이지 토글이 바로 따라오도록 알려 줍니다.
        NotificationCenter.default.post(name: .UsageConsentAnswered,
                                        object: nil,
                                        userInfo: ["agreed": agreed])

        closeSheet {
            SnackBar.shared.show(type: agreed ? .agreeUsageData : .declineUsageData)
        }
    }

    /// 서버에 물어보고, 동의가 필요할 때만 띄웁니다.
    ///
    /// 띄울지는 서버의 `needsConsent` 하나로 정합니다. '동의 안 함' 을 고른 사람도
    /// `agreed` 가 `false` 라 아직 안 고른 사람과 구분되지 않기 때문입니다.
    ///
    /// 못 물어보면 이번에는 띄우지 않고 넘어갑니다. 서버가 계속 `needsConsent` 를
    /// 내려 주므로 다음 기회에 다시 묻게 됩니다.
    @MainActor
    static func presentIfNeeded(from presenter: UIViewController) async {
        guard UserManager.accessToken != nil else { return }
        guard let consent = try? await GetRefundDataSharingConsentUseCase().execute(),
              consent.needsConsent == true,
              let version = consent.version else { return }

        // 이미 무언가 떠 있으면 덮지 않습니다. 다음 기회에 다시 묻습니다.
        //
        // 서버를 다녀오는 사이에 사용자가 다른 화면을 열었을 수 있습니다. 특히 결제
        // 유도 화면은 결제 시트를 띄우기 전에 서버를 한두 번 다녀오는데, 그 틈에
        // 이 시트가 끼면 **결제 시트가 올라올 자리를 뺏습니다.**
        guard !isAnythingPresented(from: presenter) else { return }

        let sheet = UsageConsentBottomSheet(version: version,
                                            calloutMessages: consent.calloutMessages ?? [])
        sheet.modalPresentationStyle = .overFullScreen
        presenter.present(sheet, animated: false)
    }

    /// 화면에 모달이 떠 있는지.
    ///
    /// `presentedViewController` 만 보면 **자기 자신과 조상이 띄운 것**밖에 보이지
    /// 않습니다. 탭바에서 물으면 탭 안의 화면이 띄운 결제 유도 화면이 보이지 않아,
    /// 아무것도 없는 줄 알고 그 위에 덮어 버립니다. 그래서 탭과 네비게이션을 타고
    /// 내려가며 봅니다.
    private static func isAnythingPresented(from root: UIViewController) -> Bool {
        var current: UIViewController? = root
        while let viewController = current {
            if viewController.presentedViewController != nil { return true }

            if let nav = viewController as? UINavigationController {
                current = nav.topViewController
            } else if let tab = viewController as? UITabBarController {
                current = tab.selectedViewController
            } else {
                return false
            }
        }
        return false
    }

    /// 공용 버튼의 글자만 이 시트 기준으로 바꿔 답니다.
    ///
    /// 배경·모서리·테두리는 공용 버튼 그대로 두고 글자만 다시 답니다.
    /// `setAttributedTitle` 로 넣은 글자는 `titleLabel.font` 로 못 바꿉니다.
    private static func restyleTitle(_ button: UIButton, _ title: String, color: UIColor) {
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: TypoStyle.SuitH3.font as Any,
            .foregroundColor: color,
        ]), for: .normal)
    }

    private static func checkRow(_ text: String) -> UIView {
        let container = UIView()
        // 동그라미 없는 **체크 모양만** 입니다. (`check.svg`, 초록 `#7CF885`)
        //
        // 비슷한 이름이 여럿이라 헷갈리기 쉽습니다. 다음 둘은 이 자리에 쓰면 안 됩니다.
        // - `Image.checkGreenCircle18` : 초록 **동그라미** 안의 흰 체크
        // - `Image.checkCircle`        : 아이템을 고를 때 쓰는 **검정** 체크
        let icon = UIImageView(image: Image.checkGreen).then { $0.contentMode = .scaleAspectFit }
        let label = UILabel().then {
            $0.text = text
            $0.textColor = .gray_700
            $0.numberOfLines = 0
        }
        label.setTypoStyleWithMultiLine(typoStyle: .SuitD1)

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
        $0.layer.cornerRadius = 10
    }
    private let noticeLabel = UILabel().then { $0.numberOfLines = 0 }
    private let confirmButton = DimmedBottomSheetViewController.secondaryButton("그래도 해지하기")
    private let keepButton = DimmedBottomSheetViewController.primaryButton("Plus 혜택 유지하기")

    /// 안내 문구의 바탕 색.
    private static let noticeColor: UIColor = .gray_300
    /// 그중 날짜만 조금 진하게 씁니다.
    private static let noticeDateColor: UIColor = .gray_600
    private let closeBtn = DimmedBottomSheetViewController.closeButton()

    override func viewDidLoad() {
        super.viewDidLoad()

        titleLabel.text = "구독이 끝나면 Plus 혜택이 사라져요"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)

        applyNoticeText()

        // 공용 버튼은 SuitH4 입니다. 이 시트만 SuitH3 라, 여기서 덮어씁니다.
        // 공용 쪽을 고치면 이용 기록 동의 시트까지 같이 바뀝니다.
        confirmButton.setAttributedTitle(NSAttributedString(string: "그래도 해지하기", attributes: [
            .font: TypoStyle.SuitH3.font as Any,
            .foregroundColor: UIColor.gray_700,
        ]), for: .normal)
        keepButton.setAttributedTitle(NSAttributedString(string: "Plus 혜택 유지하기", attributes: [
            .font: TypoStyle.SuitH3.font as Any,
            .foregroundColor: UIColor.white,
        ]), for: .normal)

        noticeBox.addSubview(noticeLabel)
        noticeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        let rowStack = UIStackView(arrangedSubviews: SubscriptionAfterEndRow.allRows.map {
            SubscriptionAfterEndRow.makeView($0)
        }).then {
            $0.axis = .vertical
            $0.spacing = 6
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

    /// 아래 안내 상자의 문구. 날짜만 조금 진하게 씁니다.
    ///
    /// 날짜는 **서버가 알려 준 구독 만료일**(`currentExpiresAt`) 입니다. StoreKit 의
    /// 만료일을 쓰지 않는 이유는, 다른 Apple 계정이나 안드로이드에서 결제한 구독까지
    /// 서버만 알고 있기 때문입니다.
    private func applyNoticeText() {
        let dateText = SubscriptionStore.shared.currentExpiresAt.map(PaymentFormat.sentenceDate)

        let body: String
        if let dateText {
            body = "지금 Plus를 해지해도 \(dateText)까지 계속 이용하실 수 있습니다. 해당 날짜 이후로는 요금이 청구되지 않습니다."
        } else {
            // 서버가 만료일을 주지 못하는 경우가 있습니다. 날짜 없이도 뜻이 통하게 적습니다.
            body = "지금 Plus를 해지해도 이미 결제한 기간이 끝날 때까지 계속 이용하실 수 있습니다. 해당 날짜 이후로는 요금이 청구되지 않습니다."
        }

        noticeLabel.text = body
        noticeLabel.textColor = Self.noticeColor
        noticeLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        // 날짜만 덮어씁니다. **순서가 중요합니다.** 줄 간격을 입히는 쪽이 글꼴을
        // 문장 전체에 다시 깔아서, 먼저 진하게 해 두면 그때 지워집니다.
        guard let dateText,
              let range = body.range(of: dateText),
              let styled = noticeLabel.attributedText else { return }

        let emphasized = NSMutableAttributedString(attributedString: styled)
        emphasized.addAttributes([
            .font: TypoStyle.SuitB2.font as Any,
            .foregroundColor: Self.noticeDateColor,
        ], range: NSRange(range, in: body))
        noticeLabel.attributedText = emphasized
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
