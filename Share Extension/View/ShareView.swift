//
//  ShareView.swift
//  Share Extension
//
//  Created by gomin on 8/25/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Combine
import Core

final class ShareView: UIView, LoadingPresentable {

    /// 시트 위쪽 모서리 곡률. 로딩뷰도 같은 값으로 잘라 내야 모서리가 각지지 않습니다.
    private static let sheetCornerRadius: CGFloat = 20
    /// 시트에서 둥글게 처리하는 모서리 (위쪽 좌/우)
    private static let sheetMaskedCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

    //MARK: - Views
    let itemImage = UIImageView().then{
        $0.backgroundColor = .black_10
        $0.clipsToBounds = true
        $0.layer.cornerRadius = 40
        $0.image = Image.logoIcon.withTintColor(.white_10)
        $0.contentMode = .scaleAspectFill
    }
    let backgroundView = UIView().then{
        $0.backgroundColor = .white
        $0.layer.cornerRadius = ShareView.sheetCornerRadius
        $0.layer.maskedCorners = ShareView.sheetMaskedCorners
    }
    /// 로딩뷰가 덮을 영역. 닫기(X) 버튼은 위로 올려 계속 누를 수 있게 둡니다.
    /// 하단 CTA 버튼은 로딩 중에도 보여야 해서 이 영역에 포함하지 않습니다.
    ///
    /// `backgroundView`의 둥근 위쪽 모서리까지 덮는데, `backgroundView`에는
    /// `clipsToBounds`가 없어 자식 뷰가 모서리 밖으로 그려지므로,
    /// 이 영역 자체를 같은 곡률로 잘라 로딩 중에도 모서리가 유지되도록 합니다.
    let loadingContainerView = UIView().then {
        $0.isUserInteractionEnabled = false
        $0.clipsToBounds = true
        $0.layer.cornerRadius = ShareView.sheetCornerRadius
        $0.layer.maskedCorners = ShareView.sheetMaskedCorners
    }
    lazy var quitButton = UIButton().then{
        $0.setImage(Image.quit, for: .normal)
    }
    let itemNameTextField = UITextField().then{
        $0.borderStyle = .none
        $0.font = TypoStyle.SuitD2.font
        $0.textAlignment = .center
        $0.placeholder = Placeholder.shareItemName
        $0.autocorrectionType = .no
        $0.textColor = .gray_700
        $0.spellCheckingType = .no
    }
    let itemPriceTextField = UITextField().then{
        $0.borderStyle = .none
        $0.font = TypoStyle.MontserratH3.font
        $0.keyboardType = .numberPad
        $0.textAlignment = .center
        $0.placeholder = Placeholder.shareItemPrice
        $0.autocorrectionType = .no
        $0.textColor = .gray_700
        $0.spellCheckingType = .no
    }
    private let notiButtonStack = UIStackView().then {
        $0.axis = .horizontal
        $0.spacing = 2
    }
    var setNotificationButton = UIButton().then {
        var config = UIButton.Configuration.plain()
        var attText: AttributedString!
        
        attText = AttributedString.init(Button.setNoti)
        attText.font = TypoStyle.SuitD3.font
        attText.foregroundColor = UIColor.gray_700
        config.attributedTitle = attText
        config.image = Image.noti
        config.imagePadding = 4
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        
        $0.configuration = config
    }
    let clearNotiButton = UIImageView().then {
        $0.image = Image.notiClear
        $0.isHidden = true
        $0.isUserInteractionEnabled = true
    }
    let addFolderButton = UIButton().then{
        $0.setImage(Image.addFolder, for: .normal)
        $0.adjustsImageWhenHighlighted = false
    }
    let completeButton = AnimatedButton().then {
        // 로그인 상태가 아닐 때
        if UserManager.accessToken == nil || UserManager.refreshToken == nil {
            $0.setTitle("로그인 후 이용해주세요", for: .normal)
        } else {
            $0.setTitle("위시리스트에 추가", for: .normal)
        }
        $0.layer.cornerRadius = 12
        $0.titleLabel?.font = TypoStyle.SuitH3.font
        $0.isEnabled = false
        $0.clipsToBounds = true
    }
    
    // MARK: - Properties
    private var viewModel: ShareViewModel?
    var folderCollectionView: UICollectionView!
    public var clearNotiAction: (() -> Void)?
    public var selectedFolderId: Int? {
        didSet {
            DispatchQueue.main.async {
                self.folderCollectionView.reloadData()
            }
        }
    }
    
    //MARK: - Life Cycles
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        self.setUpCollectionView(dataSourceDelegate: self)
        self.setUpView()
        self.setUpConstraint()
        self.setupTextFieldDelegates()
        self.addTargets()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    // MARK: - Functions
    private func setUpCollectionView(dataSourceDelegate: UICollectionViewDataSource & UICollectionViewDelegate) {
        folderCollectionView = UICollectionView(frame: .zero, collectionViewLayout: .init()).then{
            let flowLayout = UICollectionViewFlowLayout()
            flowLayout.minimumInteritemSpacing = 0
            flowLayout.minimumLineSpacing = 10
            flowLayout.itemSize = CGSize(width: 80, height: 80)
            flowLayout.scrollDirection = .horizontal
            flowLayout.sectionInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 16)
            
            $0.collectionViewLayout = flowLayout
            $0.dataSource = dataSourceDelegate
            $0.delegate = dataSourceDelegate
            $0.showsHorizontalScrollIndicator = false
            $0.backgroundColor = .white
            $0.register(FolderCollectionViewCell.self, forCellWithReuseIdentifier: FolderCollectionViewCell.reuseIdentifier)
        }
    }
    private func setUpView() {
        addSubview(backgroundView)
        
        backgroundView.addSubview(quitButton)
        backgroundView.addSubview(itemNameTextField)
        backgroundView.addSubview(itemPriceTextField)
        backgroundView.addSubview(notiButtonStack)
        notiButtonStack.addArrangedSubview(setNotificationButton)
        notiButtonStack.addArrangedSubview(clearNotiButton)
        backgroundView.addSubview(addFolderButton)
        backgroundView.addSubview(folderCollectionView)
        backgroundView.addSubview(completeButton)
        
        addSubview(itemImage)

        backgroundView.addSubview(loadingContainerView)
        // 로딩 중에도 공유 화면을 닫을 수 있도록 닫기 버튼만 로딩뷰 위에 둡니다.
        backgroundView.bringSubviewToFront(quitButton)
        
        itemNameTextField.attributedPlaceholder = NSAttributedString(
            string: Placeholder.shareItemName,
            attributes: [
                .foregroundColor: UIColor.gray_300,
                .font: TypoStyle.SuitD2.font
            ]
        )
        itemPriceTextField.attributedPlaceholder = NSAttributedString(
            string: Placeholder.shareItemPrice,
            attributes: [
                .foregroundColor: UIColor.gray_300,
                .font: TypoStyle.MontserratH3.font
            ]
        )
        
    }
    private func setUpConstraint() {
        backgroundView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(317)
        }
        itemImage.snp.makeConstraints { make in
            make.width.height.equalTo(80)
            make.centerX.equalToSuperview()
            make.centerY.equalTo(backgroundView.snp.top)
        }
        quitButton.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.trailing.equalToSuperview().offset(-16)
            make.top.equalToSuperview().offset(12)
        }
        itemNameTextField.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(16)
            make.top.equalTo(itemImage.snp.bottom).offset(16)
        }
        itemPriceTextField.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(itemNameTextField.snp.bottom).offset(6)
            make.height.equalTo(16)
        }
        notiButtonStack.snp.makeConstraints { make in
            make.height.equalTo(14)
            make.centerX.equalToSuperview()
            make.top.equalTo(itemPriceTextField.snp.bottom).offset(16)
            make.trailing.lessThanOrEqualToSuperview().offset(-16)
        }
        setNotificationButton.snp.makeConstraints { make in
            make.height.equalTo(14)
        }
        clearNotiButton.snp.makeConstraints { make in
            make.width.height.equalTo(14)
            make.centerY.equalTo(setNotificationButton)
        }
        addFolderButton.snp.makeConstraints { make in
            make.width.height.equalTo(80)
            make.leading.equalToSuperview().offset(16)
            make.top.equalTo(setNotificationButton.snp.bottom).offset(16)
        }
        folderCollectionView.snp.makeConstraints { make in
            make.leading.equalTo(addFolderButton.snp.trailing).offset(10)
            make.top.bottom.equalTo(addFolderButton)
            make.trailing.equalToSuperview()
        }
        completeButton.snp.makeConstraints { make in
            make.height.equalTo(50)
            make.leading.trailing.equalToSuperview().inset(16)
            make.top.equalTo(addFolderButton.snp.bottom).offset(16)
            make.bottom.equalToSuperview().offset(-34)
        }
        // 로딩 중에도 하단 CTA 버튼은 보여야 하므로, 버튼 위쪽까지만 덮습니다.
        loadingContainerView.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
            make.bottom.equalTo(completeButton.snp.top)
        }
    }
    
    private func addTargets() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(clearNotiButtonTapped))
        clearNotiButton.addGestureRecognizer(tapGesture)
        
        self.itemNameTextField.addTarget(self, action: #selector(itemNameTextFieldEditing(_:)), for: .editingChanged)
    }
    
    private func setupTextFieldDelegates() {
//        itemNameTextField.delegate = self
        itemPriceTextField.delegate = self
        
        // 초기 상태 확인
        updateCompleteButtonState()
    }
    
    /// Complete 버튼 상태를 업데이트하는 메서드
    public func updateCompleteButtonState() {
        // 로딩 중일 때
        // 로딩뷰가 버튼을 덮지 않으므로, 눌리지 않도록 여기서 비활성으로 둡니다.
        // 파싱 결과가 들어오면 이 메서드가 다시 불리는데, 그때 폴더 조회가 아직 돌고 있을 수
        // 있어 호출 횟수가 아니라 로딩뷰가 실제로 남아 있는지를 봅니다.
        guard loadingContainerView.subviews.isEmpty else {
            completeButton.isEnabled = false
            return
        }

        // 로그인 상태가 아닐 때
        if UserManager.accessToken == nil || UserManager.refreshToken == nil {
            completeButton.setTitle("로그인 후 이용해주세요", for: .normal)
            completeButton.isEnabled = false
            completeButton.titleLabel?.font = TypoStyle.SuitH3.font
            return
        }
        
        // CompleteBtn 활성화 조건: 아이템이름 + 아이템가격이 채워져있음
        let isItemNameFilled = !(itemNameTextField.text?.isEmpty ?? true)
        let isItemPriceFilled = !(itemPriceTextField.text?.isEmpty ?? true)
        let shouldEnableButton = isItemNameFilled && isItemPriceFilled
        
        completeButton.isEnabled = shouldEnableButton
        completeButton.titleLabel?.font = TypoStyle.SuitH3.font
    }
    
    // MARK: - Public Methods
    func configure(with viewModel: ShareViewModel) {
        self.viewModel = viewModel
        
        // 폴더 바인딩
        viewModel.$folders
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.folderCollectionView.reloadData()
            }
            .store(in: &cancellables)

        // 새로 추가한 폴더를 골라 주고, 가로 목록에서 보이도록 스크롤합니다.
        // 목록 바인딩과 같은 스케줄러를 써야 '목록 갱신 → 선택' 순서가 유지됩니다.
        viewModel.$addedFolderId
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] folderId in
                self?.focusFolder(id: folderId)
            }
            .store(in: &cancellables)
        
        folderCollectionView.dataSource = self
        
        // 아이템 파싱 바인딩
        viewModel.$item
            .receive(on: RunLoop.main)
            .sink { [weak self] item in
                self?.configureItemImg(url: item?.imageUrl, image: item?.image)
                self?.configureItemName(item?.name)
                self?.configureItemPrice(item?.price)
                
                self?.updateCompleteButtonState()
            }
            .store(in: &cancellables)
    }
    
    private var cancellables = Set<AnyCancellable>()

    /// 폴더를 선택 상태로 만들고, 가로 목록에서 보이도록 스크롤합니다.
    ///
    /// 폴더가 많으면 새로 만든 폴더가 화면 밖에 놓입니다. 선택만 하면 사용자는 아무 변화도 못 봅니다.
    private func focusFolder(id: Int) {
        selectedFolderId = id

        guard let index = viewModel?.folders.firstIndex(where: { $0.id == id }) else { return }

        // `selectedFolderId` 의 reloadData 가 끝나고 레이아웃이 잡힌 뒤에 스크롤해야 먹습니다.
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  index < self.folderCollectionView.numberOfItems(inSection: 0) else { return }
            self.folderCollectionView.scrollToItem(at: IndexPath(item: index, section: 0),
                                                   at: .centeredHorizontally,
                                                   animated: true)
        }
    }
    
    // UI Methods
    /// 서버가 준 이미지 주소, 또는 링크 미리보기로 이미 받아 둔 이미지를 보여 줍니다.
    private func configureItemImg(url: String?, image: UIImage?) {
        if let image = image {
            // 내려받을 주소가 없으므로 진행 중인 로드를 끊고 이미지를 바로 꽂아 줍니다.
            self.itemImage.cancelImageLoad()
            self.itemImage.image = image
            return
        }

        if let url = url {
            self.itemImage.loadImage(from: url, placeholder: Image.logoIcon.withTintColor(.white_10))
        }
    }
    
    private func configureItemName(_ name: String?) {
        self.itemNameTextField.text = name
    }
    
    private func configureItemPrice(_ price: String?) {
        if let price = price {
            let formatPrice = FormatManager.shared.strToPrice(numStr: price)
            self.itemPriceTextField.text = formatPrice
        } else {
            self.itemPriceTextField.text = nil
        }
    }
    
    /// 알람 선택 후 알람설정 버튼 텍스트 업데이트
    public func configureNotiDateButton(_ date: String) {
        if var config = setNotificationButton.configuration {
            var newTitle = AttributedString(date)
            newTitle.font = TypoStyle.SuitD3.font
            newTitle.foregroundColor = UIColor.gray_700
            config.attributedTitle = newTitle
            setNotificationButton.configuration = config
        }
        
        self.clearNotiButton.isHidden = (date == Button.setNoti)
    }
    
    @objc private func clearNotiButtonTapped() {
        self.clearNotiAction?()
    }
    
    @objc private func itemNameTextFieldEditing(_ sender: UITextField) {
        self.updateCompleteButtonState()
    }
}

// MARK: - CollecionView Delegate
extension ShareView: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel?.folders.count ?? 0
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: FolderCollectionViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? FolderCollectionViewCell,
              viewModel?.folders.indices.contains(indexPath.row) == true else {
            return dequeued
        }
        
        if let item = viewModel?.folders[indexPath.row] {
            cell.configure(with: item)
            if let selectedFolderId = selectedFolderId, let folderId = item.id, selectedFolderId == folderId {
                cell.configureSelectedState(isSelected: true)
            } else {
                cell.configureSelectedState(isSelected: false)
            }
        }
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        UIDevice.vibrate()
        self.endEditing(true)
        
        guard viewModel?.folders.indices.contains(indexPath.item) == true,
              let folderId = viewModel?.folders[indexPath.item].id else {return}
        
        // 폴더 선택/선택해제
        if self.selectedFolderId == folderId {
            self.selectedFolderId = nil
        } else {
            self.selectedFolderId = folderId
        }
    }
}

// MARK: - UITextField Delegate
extension ShareView: UITextFieldDelegate {
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        
        // 가격 텍스트필드 입력 시 숫자 포맷팅
        if textField == itemPriceTextField {
            guard let currentText = textField.text as NSString? else { return true }
            let newText = currentText.replacingCharacters(in: range, with: string)
            let filteredText = newText.filter { $0.isNumber }
            if filteredText.isEmpty {
                textField.text = nil
            } else {
                let formattedText = FormatManager.shared.strToPrice(numStr: filteredText)
                textField.text = formattedText
            }
            
            // 입력이 발생할 때마다 호출되며, 입력이 완료된 후 button 상태를 업데이트
            DispatchQueue.main.async { [weak self] in
                self?.updateCompleteButtonState()
            }
            return false
        }
        return true
    }
    
    func textFieldDidEndEditing(_ textField: UITextField) {
        // 편집이 종료될 때도 button 상태를 업데이트
        updateCompleteButtonState()
    }
}
