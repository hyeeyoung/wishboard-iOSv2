//
//  ShareNewFolderOrCollectionBottomSheet.swift
//  Share Extension
//
//  링크 공유에서 '새 폴더 추가' 를 눌렀을 때 뜨는 '새 폴더/컬렉션 추가' 바텀시트.
//
//  Created by gomin on 12/27/26.
//

import Foundation
import UIKit
import SnapKit
import Then

import Core

/// 이 시트에서 무엇을 만들지.
enum ShareNewFolderKind {
    case folder
    case collection
}

/// 링크 공유의 '새 폴더/컬렉션 추가' 바텀시트.
///
/// 앱 폴더 탭의 `NewFolderOrCollectionBottomSheet` 과 같은 화면이지만 **다른 뷰** 입니다.
/// 앱에서는 구독하지 않은 사람도 컬렉션을 고를 수 있고, '추가' 를 누르면 그때 결제 유도
/// 화면으로 보냅니다. 익스텐션은 앱의 결제 유도 화면을 띄울 수 없어 보낼 곳이 없으므로,
/// 이슈 목업대로 **컬렉션을 아예 고르지 못하게** 잠가 두고 어디서 구독하는지만 알려 줍니다.
final class ShareNewFolderOrCollectionBottomSheet: UIView {

    // MARK: - 바깥으로 알리는 것

    var onClose: (() -> Void)?
    /// '추가' 를 눌렀을 때. 무엇을 만들지와 입력한 이름을 넘깁니다.
    var onActionButtonTap: ((ShareNewFolderKind, String) -> Void)?
    /// '컬렉션과 폴더, 어떻게 다른가요' 를 눌렀을 때.
    var onGuideTapped: (() -> Void)?

    // MARK: - 치수
    //
    // 목업(375x812 기준)에서 잰 값입니다. 시트 높이가 고정이라 상수로 둡니다.

    private static let horizontalInset: CGFloat = 16
    private static let cardHeight: CGFloat = 72
    /// 잠긴 컬렉션 카드는 안내 문구가 두 줄이라 그만큼 높습니다.
    private static let lockedCardExtraHeight: CGFloat = 22
    private static let baseSheetHeight: CGFloat = 473

    private var maxTextLength = 20

    /// 컬렉션을 만들 수 없는 상태인지.
    ///
    /// 익스텐션에서는 구독을 시작할 수 없으므로 시트가 떠 있는 동안 값이 바뀔 일이 없습니다.
    /// 그래서 만들 때 한 번만 읽습니다.
    private let isCollectionLocked = !UserManager.isPlusSubscriber

    /// 시트 높이. 잠긴 상태인지에 따라 달라져 띄우는 쪽이 이 값을 씁니다.
    let sheetHeight: CGFloat

    private(set) var selectedKind: ShareNewFolderKind = .folder

    // MARK: - UI

    private let titleLabel = UILabel().then {
        $0.text = "새 폴더 · 컬렉션 추가"
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
        $0.textAlignment = .center
    }

    private let closeButton = UIButton(type: .system).then {
        $0.setImage(Image.quit, for: .normal)
        $0.tintColor = .gray_700
    }

    private let folderCard = ShareNewFolderOptionCard(
        icon: Image.folderIconOff,
        selectedIcon: Image.folderIcon,
        title: "폴더",
        description: "위시템을 직접 담아 정리하는 공간"
    )

    private let collectionCard: ShareNewFolderOptionCard

    /// '컬렉션과 폴더, 어떻게 다른가요 ?' 묶음.
    ///
    /// 버튼의 이미지 여백 API 가 사용 중단돼 라벨과 아이콘을 직접 놓고 탭 제스처를 겁니다.
    private let guideContainer = UIView()
    private let guideLabel = UILabel()
    private let guideIcon = UIImageView(image: Image.questionCircle).then {
        $0.contentMode = .scaleAspectFit
    }

    private let textField = UITextField().then {
        $0.font = TypoStyle.SuitD1.font
        $0.textColor = .gray_700
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 6
        $0.setLeftPaddingPoints(12)
        $0.clipsToBounds = true
        $0.autocorrectionType = .no
        $0.autocapitalizationType = .none
        $0.clearButtonMode = .always
        $0.spellCheckingType = .no
    }

    private let textCountLabel = UILabel().then {
        $0.text = "(0/20)자"
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_200
        $0.textAlignment = .right
    }

    private let errorMessageLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .pink_700
        $0.isHidden = true
    }

    let actionButton = AnimatedButton().then {
        $0.setTitle(Button.add, for: .normal)
        $0.backgroundColor = .gray_100
        $0.setTitleColor(.gray_300, for: .normal)
        $0.titleLabel?.font = TypoStyle.SuitH3.font
        $0.layer.cornerRadius = 12
        $0.clipsToBounds = true
    }

    /// 키보드 뒤를 덮는 배경의 높이. 어떤 기기의 키보드보다도 크게 잡아 둡니다.
    private static let keyboardBackdropHeight: CGFloat = 400

    /// 키보드가 올라와 시트가 위로 밀렸을 때, 시트 아래쪽을 시트와 같은 색으로 덮습니다.
    ///
    /// 키보드의 위쪽 모서리가 둥글어 그 틈으로 뒤에 깔린 딤뷰가 비칩니다.
    /// 시트 바깥으로 나가는 뷰라 터치는 받지 않습니다.
    private let keyboardBackdropView = UIView().then {
        $0.backgroundColor = .white
        $0.isUserInteractionEnabled = false
    }

    // MARK: - 생성

    override init(frame: CGRect) {
        let locked = !UserManager.isPlusSubscriber
        collectionCard = ShareNewFolderOptionCard(
            icon: Image.collectionIcon,
            selectedIcon: Image.collectionIconOn,
            title: "컬렉션",
            description: locked
                ? "여러 폴더를 하나로 모아 관리하는 공간 (Plus 구독은 앱 내 마이페이지에서 진행할 수 있어요!)"
                : "여러 폴더를 하나로 모아 관리하는 공간",
            badgeText: locked ? "Plus 구독 전용" : nil
        )
        sheetHeight = locked
            ? Self.baseSheetHeight + Self.lockedCardExtraHeight
            : Self.baseSheetHeight

        super.init(frame: frame)

        setupView()
        setupConstraints()
        setupTextField()
        applySelection()
        // `AnimatedButton` 은 `isEnabled` 의 didSet 에서 색을 바꿉니다.
        // UIButton 의 기본값이 true 라 한 번 내려 주지 않으면 눌리는 상태로 시작합니다.
        actionButton.isEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 뷰 구성

    private func setupView() {
        backgroundColor = .white
        layer.cornerRadius = 20
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        guideLabel.attributedText = NSAttributedString(
            string: "컬렉션과 폴더, 어떻게 다른가요",
            attributes: [
                .font: TypoStyle.SuitD3.font as Any,
                .foregroundColor: UIColor.gray_300,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ]
        )

        addSubview(keyboardBackdropView)
        addSubview(titleLabel)
        addSubview(closeButton)
        addSubview(folderCard)
        addSubview(collectionCard)
        guideContainer.addSubview(guideLabel)
        guideContainer.addSubview(guideIcon)
        addSubview(guideContainer)
        addSubview(textField)
        addSubview(textCountLabel)
        addSubview(errorMessageLabel)
        addSubview(actionButton)

        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
        actionButton.addTarget(self, action: #selector(actionButtonTapped), for: .touchUpInside)
        folderCard.addTarget(self, action: #selector(folderCardTapped), for: .touchUpInside)
        collectionCard.addTarget(self, action: #selector(collectionCardTapped), for: .touchUpInside)
        guideContainer.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(guideTapped))
        )
        // 시트의 빈 곳을 누르면 키보드를 내립니다.
        //
        // `cancelsTouchesInView` 를 꼭 꺼야 합니다. 켜져 있으면(기본값) 이 제스처가
        // 탭을 알아보는 순간 아래에 깔린 뷰에 touchesCancelled 가 가서, 선택지 카드가
        // `.touchUpInside` 를 못 받습니다. UIButton 은 UIKit 이 따로 봐 주지만
        // 카드처럼 직접 만든 UIControl 은 그대로 막힙니다.
        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        dismissTap.delegate = self
        addGestureRecognizer(dismissTap)
    }

    private func setupConstraints() {
        let inset = Self.horizontalInset

        // 화면 밖으로 넘치는 부분은 보이지 않으므로 넉넉하게 내려 둡니다.
        keyboardBackdropView.snp.makeConstraints { make in
            make.top.equalTo(self.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(Self.keyboardBackdropHeight)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.centerX.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().offset(-inset)
        }

        // 카드는 시트 위쪽에서 잰 값으로 고정합니다. 제목 글자 높이에 따라
        // 밀리면 아래 입력란까지 전부 틀어져서, 기준을 시트 자체로 잡았습니다.
        folderCard.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(73)
            make.leading.trailing.equalToSuperview().inset(inset)
            make.height.equalTo(Self.cardHeight)
        }

        collectionCard.snp.makeConstraints { make in
            make.top.equalTo(folderCard.snp.bottom).offset(12)
            make.leading.trailing.equalTo(folderCard)
            make.height.equalTo(isCollectionLocked
                                ? Self.cardHeight + Self.lockedCardExtraHeight
                                : Self.cardHeight)
        }

        guideLabel.snp.makeConstraints { make in
            make.leading.centerY.equalToSuperview()
        }

        guideIcon.snp.makeConstraints { make in
            make.leading.equalTo(guideLabel.snp.trailing).offset(6)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(12)
            make.trailing.equalToSuperview()
        }

        guideContainer.snp.makeConstraints { make in
            make.top.equalTo(collectionCard.snp.bottom).offset(8)
            make.trailing.equalToSuperview().offset(-inset)
            make.height.equalTo(22)
        }

        textField.snp.makeConstraints { make in
            make.top.equalTo(guideContainer.snp.bottom).offset(32)
            make.leading.trailing.equalToSuperview().inset(inset)
            make.height.equalTo(46)
        }

        actionButton.snp.makeConstraints { make in
            make.bottom.equalToSuperview().offset(-34)
            make.leading.trailing.equalToSuperview().inset(inset)
            make.height.equalTo(50)
        }

        // 글자 수는 입력란이 아니라 **버튼에서 거꾸로** 띄웁니다.
        //
        // 디자인이 정한 값은 '(0/20)자 아래와 추가 버튼 위 사이 36' 입니다.
        // 입력란에 매달아 아래로 쌓으면 이 36이 글꼴 줄높이에 따라 달라집니다.
        textCountLabel.snp.makeConstraints { make in
            make.bottom.equalTo(actionButton.snp.top).offset(-36)
            make.trailing.equalTo(textField)
        }

        errorMessageLabel.snp.makeConstraints { make in
            make.centerY.equalTo(textCountLabel)
            make.leading.equalTo(textField)
            make.trailing.equalTo(textCountLabel.snp.leading)
        }
    }

    private func setupTextField() {
        textField.delegate = self
        textField.addTarget(self, action: #selector(textFieldEditingChanged(_:)), for: .editingChanged)
    }

    // MARK: - 선택 상태

    private func applySelection() {
        folderCard.isOn = (selectedKind == .folder)
        collectionCard.isOn = (selectedKind == .collection)

        let placeholder = selectedKind == .folder
            ? "폴더명을 입력해 주세요."
            : "컬렉션명을 입력해 주세요."
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor.gray_300]
        )
    }

    private func select(_ kind: ShareNewFolderKind) {
        // 구독이 없으면 컬렉션은 고를 수 없습니다. 보낼 결제 화면이 익스텐션에는 없습니다.
        if kind == .collection, isCollectionLocked { return }
        guard selectedKind != kind else { return }
        selectedKind = kind
        // 폴더에 쓰려던 이름을 컬렉션에 그대로 쓰는 경우도 있어 입력값은 두고,
        // 이전 선택에서 받은 오류 문구만 지웁니다.
        errorMessageLabel.isHidden = true
        applySelection()
    }

    // MARK: - 동작

    @objc private func folderCardTapped() { select(.folder) }

    @objc private func collectionCardTapped() { select(.collection) }

    @objc private func guideTapped() { onGuideTapped?() }

    @objc private func closeButtonTapped() { onClose?() }

    @objc private func actionButtonTapped() {
        guard let text = textField.text, !text.isEmpty else {
            displayErrorMessage(selectedKind == .folder
                                ? "폴더명을 입력해 주세요."
                                : "컬렉션명을 입력해 주세요.")
            return
        }

        // 보내기 전에 키보드를 내립니다.
        //
        // 서버가 오류를 주면 토스트가 화면 아래쪽에 뜨는데, 키보드가 올라와 있으면
        // 그 뒤에 가려 보이지 않습니다. 이름이 빈 경우는 시트 안에 글씨로 알려 주고
        // 이어서 입력해야 하므로, 그때는 내리지 않습니다.
        dismissKeyboard()
        onActionButtonTap?(selectedKind, text)
    }

    @objc private func textFieldEditingChanged(_ textField: UITextField) {
        guard let text = textField.text else { return }

        // 한글은 자음·모음을 모아 한 글자를 만듭니다. 20자째가 '시' 일 때 ㅂ 을 치면
        // 잠깐 '시' + 'ㅂ' 로 늘었다가 '십' 한 글자로 합쳐집니다. 이때 늘어난 길이를 보고
        // 잘라 버리면 만들던 글자가 날아가서, 20자를 다 쓰지 못합니다.
        // 그래서 조합이 끝난 글자만 세어, 그게 넘칠 때만 잘라 냅니다.
        let limitedText = committedCount(of: textField) > maxTextLength
            ? String(text.prefix(maxTextLength))
            : text
        if limitedText != text {
            textField.text = limitedText
        }

        textCountLabel.text = "(\(limitedText.count)/\(maxTextLength))자"
        errorMessageLabel.isHidden = true
        actionButton.isEnabled = (1...maxTextLength).contains(limitedText.count)
    }

    /// 조합이 끝난 글자 수.
    ///
    /// 한글은 자음·모음을 모아 한 글자를 만듭니다. 만드는 중인 글자(`markedTextRange`)는
    /// 아직 몇 글자가 될지 모르므로 빼고 셉니다.
    private func committedCount(of textField: UITextField) -> Int {
        guard let text = textField.text else { return 0 }
        guard let marked = textField.markedTextRange else { return text.count }
        let markedLength = textField.offset(from: marked.start, to: marked.end)
        return max(0, text.count - markedLength)
    }

    @objc func dismissKeyboard() {
        self.endEditing(true)
    }

    // MARK: - 바깥에서 부르는 것

    func displayErrorMessage(_ message: String) {
        DispatchQueue.main.async {
            self.errorMessageLabel.text = message
            self.errorMessageLabel.isHidden = false
        }
    }

    /// 시트를 띄우기 직전에 부릅니다.
    func initView() {
        self.setUpObservers()
        self.isHidden = false
    }

    /// 항상 '폴더' 가 골라진 빈 상태로 되돌립니다.
    func resetView() {
        selectedKind = .folder
        applySelection()
        textField.text = ""
        textCountLabel.text = "(0/\(maxTextLength))자"
        errorMessageLabel.isHidden = true
        actionButton.isEnabled = false
        actionButton.stopAnimation()
        self.removeObservers()
        self.isHidden = true
    }
}

// MARK: - 제스처

extension ShareNewFolderOrCollectionBottomSheet: UIGestureRecognizerDelegate {

    /// 눌러서 반응해야 하는 것(카드, 안내 링크, 버튼) 위에서는 이 제스처를 아예 받지 않습니다.
    ///
    /// 받아도 동작은 하지만, 선택지를 바꾸려고 카드를 누를 때마다 키보드가 같이 내려가
    /// 이름을 다시 눌러 입력해야 합니다.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        guard let touched = touch.view else { return true }
        var view: UIView? = touched
        while let current = view, current !== self {
            if current is UIControl || current === guideContainer { return false }
            view = current.superview
        }
        return true
    }
}

// MARK: - TextField Delegate

extension ShareNewFolderOrCollectionBottomSheet: UITextFieldDelegate {
    func textField(_ textField: UITextField,
                   shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        // 조합 중에는 막지 않습니다. 합쳐지면 한 글자가 되는데, 합쳐지기 전 길이로
        // 막으면 20자째에 받침을 붙일 수 없습니다. 넘치는 만큼은 조합이 끝난 뒤
        // `textFieldEditingChanged` 에서 잘라 냅니다.
        if textField.markedTextRange != nil { return true }

        let currentText = textField.text ?? ""
        let newText = (currentText as NSString).replacingCharacters(in: range, with: string)
        return newText.count <= maxTextLength
    }
}

// MARK: - 키보드

extension ShareNewFolderOrCollectionBottomSheet {

    private func setUpObservers() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(keyboardWillShow),
                                               name: UIResponder.keyboardWillShowNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(keyboardWillHide),
                                               name: UIResponder.keyboardWillHideNotification,
                                               object: nil)
    }

    private func removeObservers() {
        NotificationCenter.default.removeObserver(self,
                                                  name: UIResponder.keyboardWillShowNotification,
                                                  object: nil)
        NotificationCenter.default.removeObserver(self,
                                                  name: UIResponder.keyboardWillHideNotification,
                                                  object: nil)
    }

    @objc private func keyboardWillShow(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let keyboardFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }

        // 키보드 높이만큼 그대로 올려, 시트 아랫변이 키보드 윗변에 맞닿게 합니다.
        //
        // 전에는 여기서 홈 인디케이터 높이를 빼고 올렸습니다. 그러면 시트 아랫부분이
        // 그만큼 키보드에 가리는데, 하필 그 자리가 '추가' 버튼 아래 여백(34)이라
        // 버튼이 키보드에 딱 붙어 보였습니다. (앱 쪽 시트와 같은 수정입니다)
        UIView.animate(withDuration: 0.3) {
            self.transform = CGAffineTransform(translationX: 0, y: -keyboardFrame.height)
        }
    }

    @objc private func keyboardWillHide(notification: Notification) {
        UIView.animate(withDuration: 0.3) {
            self.transform = .identity
        }
    }
}

// MARK: - 선택지 카드

/// '폴더' / '컬렉션' 중 하나를 고르는 카드.
///
/// 고른 쪽은 테두리가 진해지고 오른쪽에 검정 체크가 붙습니다.
/// `badgeText` 를 주면 고를 수 없는 카드로 보고, 체크 자리 대신 제목 옆에 딱지를 답니다.
final class ShareNewFolderOptionCard: UIControl {

    var isOn: Bool = false {
        didSet { applyState() }
    }

    /// 고를 수 없는 카드인지. 딱지를 단 카드가 곧 잠긴 카드입니다.
    private let isLocked: Bool

    /// 상태에 따라 갈아 끼울 두 그림.
    ///
    /// 배경 사각형까지 그림 안에 있어 `tintColor` 로는 색을 못 바꿉니다.
    private let icon: UIImage
    private let selectedIcon: UIImage

    private let iconView = UIImageView().then {
        $0.contentMode = .scaleAspectFit
    }

    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH4.font
        $0.textColor = .gray_700
    }

    private let descriptionLabel = UILabel().then {
        $0.textColor = .gray_300
    }

    private let checkView = UIImageView(image: Image.checkCircle).then {
        $0.contentMode = .scaleAspectFit
        $0.isHidden = true
    }

    /// - Parameters:
    ///   - icon: 안 고른 상태의 그림 (gray_300)
    ///   - selectedIcon: 고른 상태의 그림 (gray_700)
    init(icon: UIImage, selectedIcon: UIImage, title: String, description: String, badgeText: String? = nil) {
        isLocked = (badgeText != nil)
        self.icon = icon
        self.selectedIcon = selectedIcon
        super.init(frame: .zero)

        titleLabel.text = title

        descriptionLabel.text = description
        descriptionLabel.textColor = .gray_300
        // 잠긴 카드는 안내가 길어 두 줄로 흐릅니다.
        descriptionLabel.numberOfLines = isLocked ? 2 : 1
        if isLocked {
            descriptionLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        } else {
            descriptionLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD3)
        }

        backgroundColor = .white
        layer.cornerRadius = 12
        layer.borderWidth = 1
        clipsToBounds = true

        // 제목과 딱지는 한 줄에 붙여 두고, 안내는 그 아래에 둡니다.
        let titleRow = UIStackView(arrangedSubviews: [titleLabel]).then {
            $0.axis = .horizontal
            $0.alignment = .center
            $0.spacing = 6
        }
        if let badgeText = badgeText {
            titleRow.addArrangedSubview(ShareNewFolderOptionCard.makeBadge(text: badgeText))
        }

        let textStack = UIStackView(arrangedSubviews: [titleRow, descriptionLabel]).then {
            $0.axis = .vertical
            $0.spacing = 3
            $0.alignment = .leading
            // 카드 전체가 하나의 버튼이라 글자가 탭을 가로채면 안 됩니다.
            $0.isUserInteractionEnabled = false
        }

        addSubview(iconView)
        addSubview(textStack)
        addSubview(checkView)

        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(36)
        }

        textStack.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(12)
            make.centerY.equalToSuperview()
            // 잠긴 카드는 체크가 없어 글이 오른쪽 끝까지 흐를 수 있습니다.
            if isLocked {
                make.trailing.equalToSuperview().offset(-16)
            } else {
                make.trailing.lessThanOrEqualTo(checkView.snp.leading).offset(-8)
            }
        }

        checkView.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        applyState()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func applyState() {
        layer.borderColor = (isOn ? UIColor.gray_700 : UIColor.gray_100).cgColor
        checkView.isHidden = isLocked || !isOn
        iconView.image = isOn ? selectedIcon : icon
    }

    /// 'Plus 구독 전용' 딱지.
    private static func makeBadge(text: String) -> UIView {
        let container = UIView().then {
            $0.backgroundColor = .gray_100
            $0.layer.cornerRadius = 10
            $0.clipsToBounds = true
        }

        let lockView = UIImageView().then {
            $0.image = Image.lockAlt
            $0.tintColor = .gray_200
            $0.contentMode = .scaleAspectFit
        }

        let label = UILabel().then {
            $0.text = text
            $0.font = TypoStyle.SuitD3.font
            $0.textColor = .gray_300
        }

        container.addSubview(lockView)
        container.addSubview(label)

        container.snp.makeConstraints { make in
            make.height.equalTo(20)
        }
        lockView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(8)
            make.centerY.equalToSuperview()
            make.width.equalTo(9)
            make.height.equalTo(12)
        }
        label.snp.makeConstraints { make in
            make.leading.equalTo(lockView.snp.trailing).offset(7)
            make.trailing.equalToSuperview().offset(-8)
            make.centerY.equalToSuperview()
        }

        return container
    }
}
