//
//  FolderBottomSheet.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Combine

import Core
import WBNetwork

final class FolderBottomSheet: UIView {
    
    // MARK: - UI Components
    private let titleLabel = UILabel().then {
        $0.text = "Title"
        $0.font = TypoStyle.SuitH3.font
        $0.textAlignment = .center
    }
    private let closeButton = UIButton(type: .system).then {
        $0.setImage(Image.quit, for: .normal)
        $0.tintColor = .gray_700
    }
    private let textField = UITextField().then {
        $0.placeholder = "폴더명을 입력해주세요."
        $0.font = TypoStyle.SuitD1.font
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
    public let actionButton = AnimatedButton().then {
        $0.setTitle(Button.add, for: .normal)
        $0.backgroundColor = .gray_100
        $0.setTitleColor(.gray_300, for: .normal)
        $0.titleLabel?.font = TypoStyle.SuitH3.font
        $0.layer.cornerRadius = 12
        $0.clipsToBounds = true
    }
    
    // MARK: - Properties
    private var maxTextLength = 20
    private var cancellables = Set<AnyCancellable>()
    
    var onClose: (() -> Void)?
    var onActionButtonTap: ((String, FolderListResponse?) -> Void)?
    private var folder: FolderListResponse?
    /// 시트 높이 제약을 이미 걸었는지. 같은 제약이 쌓이지 않게 합니다.
    private var hasAppliedSheetHeight = false
    
    // MARK: - Initializer
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        setupConstraints()
        setupTextField()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// 키보드 뒤를 덮는 배경의 높이. 어떤 기기의 키보드보다도 크게 잡아 둡니다.
    private static let keyboardBackdropHeight: CGFloat = 400

    /// 키보드가 올라와 시트가 위로 밀렸을 때, 시트 아래쪽 영역을 시트와 같은 색으로 덮습니다.
    ///
    /// 시트 하단이 키보드 상단에서 딱 끊기는데 키보드의 위쪽 모서리가 둥글어,
    /// 그 모서리 틈으로 뒤에 깔린 딤뷰가 비쳐 좌우 상단이 회색으로 보입니다.
    /// 키보드 뒤로 흰 배경을 이어 두어 그 틈에 시트 색이 보이도록 합니다.
    /// 시트 바깥으로 나가는 뷰라 터치는 받지 않습니다.
    private let keyboardBackdropView = UIView().then {
        $0.backgroundColor = .white
        $0.isUserInteractionEnabled = false
    }

    // MARK: - Setup View
    private func setupView() {
        backgroundColor = .white
        layer.cornerRadius = 20
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        
        addSubview(keyboardBackdropView)
        addSubview(titleLabel)
        addSubview(closeButton)
        addSubview(textField)
        addSubview(textCountLabel)
        addSubview(errorMessageLabel)
        addSubview(actionButton)
        
        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
        actionButton.addTarget(self, action: #selector(actionButtonTapped), for: .touchUpInside)
    }
    
    private func setupConstraints() {

        // 화면 밖으로 넘치는 부분은 보이지 않으므로 넉넉하게 내려 둡니다.
        keyboardBackdropView.snp.makeConstraints { make in
            make.top.equalTo(self.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(FolderBottomSheet.keyboardBackdropHeight)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.centerX.equalToSuperview()
        }
        
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().offset(-16)
        }
        
        actionButton.snp.makeConstraints { make in
            make.bottom.equalToSuperview().offset(-34)
            make.leading.trailing.equalToSuperview().inset(16)
            make.height.equalTo(50)
        }
        
        textField.snp.makeConstraints { make in
            make.bottom.equalTo(actionButton.snp.top).offset(-80)
            make.leading.trailing.equalToSuperview().inset(16)
            make.height.equalTo(42)
        }
        
        textCountLabel.snp.makeConstraints { make in
            make.top.equalTo(textField.snp.bottom).offset(6)
            make.trailing.equalTo(textField)
        }
        
        errorMessageLabel.snp.makeConstraints { make in
            make.top.equalTo(textField.snp.bottom).offset(6)
            make.leading.equalTo(textField)
            make.trailing.equalTo(textCountLabel.snp.leading)
        }
    }
    
    private func setupTextField() {
        // 텍스트 필드와 기타 UI 요소 설정
        textField.delegate = self
        textField.addTarget(self, action: #selector(textFieldEditingChanged(_:)), for: .editingChanged)
        
        textField.attributedPlaceholder = NSAttributedString(
            string: "폴더명을 입력해주세요.",
            attributes: [
                .foregroundColor: UIColor.gray_300
            ]
        )
    }
    
    // MARK: - Actions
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
        updateActionButtonState(isEnabled: limitedText.count >= 1 && limitedText.count <= maxTextLength)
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

    
    @objc private func closeButtonTapped() {
        onClose?()
    }
    
    @objc private func actionButtonTapped() {
        guard let text = textField.text, !text.isEmpty else {
            displayErrorMessage("폴더명을 입력해주세요.")
            return
        }
        onActionButtonTap?(text, folder)
    }
    
    @objc func dismissKeyboard() {
        self.endEditing(true)
    }
    
    private func updateActionButtonState(isEnabled: Bool) {
        actionButton.isEnabled = isEnabled
    }
    
    // MARK: - Public Methods
    func displayErrorMessage(_ message: String) {
        DispatchQueue.main.async {
            self.errorMessageLabel.text = message
            self.errorMessageLabel.isHidden = false
        }
    }
    
    func initView() {
        self.setUpObservers()
        self.isHidden = false
        
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        self.addGestureRecognizer(tapGesture)
    }
    
    func resetView() {
        textField.text = ""
        textCountLabel.text = "(0/\(maxTextLength))자"
        errorMessageLabel.isHidden = true
        self.updateActionButtonState(isEnabled: false)
        self.removeObservers()
        self.isHidden = true
    }
    
    func configure(with folder: FolderListResponse?) {
        applySheetHeight()
        
        self.folder = folder
        if let folder = folder {
            titleLabel.text = Title.modifyFolder
            textField.text = folder.folderName
            actionButton.setTitle(Button.modify, for: .normal)
            self.updateActionButtonState(isEnabled: true)
        } else {
            titleLabel.text = Title.addFolder
            textField.text = ""
            actionButton.setTitle(Button.add, for: .normal)
            self.updateActionButtonState(isEnabled: false)
        }
        applyPlaceholder("폴더명을 입력해주세요.")
        textCountLabel.text = "(\(textField.text?.count ?? 0)/\(maxTextLength))자"
        errorMessageLabel.isHidden = true
        actionButton.stopAnimation()
    }

    /// 폴더가 아닌 대상(컬렉션)의 이름을 다룰 때 씁니다. (#222)
    ///
    /// 폴더용 `configure(with:)` 와 달리 `onActionButtonTap` 의 두 번째 인자는 늘 nil 입니다.
    /// 무엇을 고치는 중인지는 이 시트를 띄운 화면이 들고 있어야 합니다.
    func configure(title: String, name: String, actionTitle: String, placeholder: String) {
        applySheetHeight()

        self.folder = nil
        titleLabel.text = title
        textField.text = name
        actionButton.setTitle(actionTitle, for: .normal)
        applyPlaceholder(placeholder)
        self.updateActionButtonState(isEnabled: !name.isEmpty)
        textCountLabel.text = "(\(name.count)/\(maxTextLength))자"
        errorMessageLabel.isHidden = true
        actionButton.stopAnimation()
    }

    /// 시트 높이는 한 번만 겁니다.
    ///
    /// 시트는 닫았다 다시 열리므로 `configure` 가 여러 번 불립니다. 그때마다
    /// 같은 제약을 새로 걸면 똑같은 제약이 계속 쌓입니다.
    private func applySheetHeight() {
        guard !hasAppliedSheetHeight else { return }
        hasAppliedSheetHeight = true
        self.snp.makeConstraints { make in
            make.height.equalToSuperview().multipliedBy(0.4)
        }
    }

    private func applyPlaceholder(_ placeholder: String) {
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: UIColor.gray_300
            ]
        )
    }
}

// MARK: - TextField Delegate
extension FolderBottomSheet: UITextFieldDelegate {
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        // 조합 중에는 막지 않습니다. 합쳐지면 한 글자가 되는데, 합쳐지기 전 길이로
        // 막으면 20자째에 받침을 붙일 수 없습니다. 넘치는 만큼은 조합이 끝난 뒤
        // `textFieldEditingChanged` 에서 잘라 냅니다.
        if textField.markedTextRange != nil { return true }

        let currentText = textField.text ?? ""
        let newText = (currentText as NSString).replacingCharacters(in: range, with: string)
        return newText.count <= maxTextLength // 글자 수 제한
    }
}
// MARK: - Keyboard Event
extension FolderBottomSheet {
    
    // Keyboard Observers
    private func setUpObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
    }
    
    private func removeObservers() {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func keyboardWillShow(notification: NSNotification) {
        if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
            let keyboardHeight = keyboardFrame.height
            UIView.animate(withDuration: 0.3) {
                self.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(-keyboardHeight)
                }
                self.layoutIfNeeded()
            }
        }
    }

    @objc private func keyboardWillHide(notification: NSNotification) {
        UIView.animate(withDuration: 0.3) {
            self.snp.updateConstraints { make in
                make.bottom.equalToSuperview()
            }
            self.layoutIfNeeded()
        }
    }
}
