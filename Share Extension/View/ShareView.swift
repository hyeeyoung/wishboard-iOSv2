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
    /// '새 폴더 추가' 칸. 폴더 칸과 같은 모양이라 사진 자리와 이름 자리를 똑같이 맞춥니다.
    let addFolderButton = ShareAddFolderButton()
    /// 컬렉션 안에 들어갔을 때만 보이는 '← {컬렉션명} · 폴더 n개' 줄.
    ///
    /// 자리는 늘 잡아 둡니다. 들어갔다 나올 때마다 시트 높이가 바뀌면 화면이 들썩입니다.
    let collectionHeaderView = ShareCollectionHeaderView().then {
        $0.isHidden = true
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

    /// 지금 고른 폴더. 컬렉션 자체는 아이템을 담을 수 없어 여기 들어오지 않습니다.
    private var selectedFolder: ShareFolder? {
        didSet { refreshFolderList() }
    }

    /// 컬렉션 머리글이 없을 때(최상위)의 시트 높이. 머리글이 서면 그만큼 늘어납니다.
    private static let baseSheetHeight: CGFloat = 351
    private static let collectionHeaderHeight: CGFloat = 24
    private static let collectionHeaderGap: CGFloat = 8

    /// 제약을 건 뒤에만 높이를 고칠 수 있어서 둡니다.
    private var didSetupConstraints = false

    /// 지금 들어가 있는 컬렉션 id. nil 이면 최상위 목록입니다.
    ///
    /// 목록을 다시 받으면 컬렉션 객체는 새로 만들어지므로, 객체가 아니라 id 를 들고 있다가
    /// 그때그때 찾아 씁니다.
    public private(set) var openedCollectionId: Int?

    /// 아이템을 담을 폴더 id. 컬렉션 안의 폴더도 폴더 id 그대로 보냅니다.
    public var selectedFolderId: Int? { selectedFolder?.id }

    /// 지금 들어가 있는 컬렉션
    private var openedCollection: ShareCollection? {
        guard let openedCollectionId = openedCollectionId else { return nil }
        return viewModel?.entries.compactMap { entry -> ShareCollection? in
            if case .collection(let collection) = entry { return collection }
            return nil
        }.first { $0.id == openedCollectionId }
    }

    /// 지금 목록에 그릴 칸들
    private var rows: [ShareFolderEntry] {
        if let openedCollection = openedCollection {
            // 컬렉션 안에서는 그 안의 폴더만 보여 줍니다.
            return openedCollection.folders.map { .folder($0) }
        }
        return viewModel?.entries ?? []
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
            flowLayout.itemSize = FolderCollectionViewCell.itemSize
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
        backgroundView.addSubview(collectionHeaderView)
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
            make.height.equalTo(Self.baseSheetHeight)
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
        collectionHeaderView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.top.equalTo(setNotificationButton.snp.bottom).offset(16)
            make.height.equalTo(0)
        }
        addFolderButton.snp.makeConstraints { make in
            make.width.equalTo(FolderCollectionViewCell.itemSize.width)
            make.height.equalTo(FolderCollectionViewCell.itemSize.height)
            make.leading.equalToSuperview().offset(16)
            make.top.equalTo(collectionHeaderView.snp.bottom).offset(0)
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

        didSetupConstraints = true
        applyCollectionHeaderLayout(visible: openedCollection != nil)
    }

    /// 컬렉션 머리글은 보일 때만 자리를 차지합니다.
    ///
    /// 늘 자리를 잡아 두면 최상위에서도 '상품 알림 설정하기' 와 폴더 목록 사이가
    /// 머리글 높이와 간격만큼(24 + 8) 벌어집니다. 그 자리는 원래 16 이었습니다.
    /// 그래서 머리글이 설 때만 그만큼 늘리고, 시트 높이도 같이 따라갑니다.
    private func applyCollectionHeaderLayout(visible: Bool) {
        guard didSetupConstraints else { return }

        let extra = visible ? Self.collectionHeaderHeight + Self.collectionHeaderGap : 0

        collectionHeaderView.snp.updateConstraints { make in
            make.height.equalTo(visible ? Self.collectionHeaderHeight : 0)
        }
        addFolderButton.snp.updateConstraints { make in
            make.top.equalTo(collectionHeaderView.snp.bottom).offset(visible ? Self.collectionHeaderGap : 0)
        }
        backgroundView.snp.updateConstraints { make in
            make.height.equalTo(Self.baseSheetHeight + extra)
        }
        layoutIfNeeded()
    }
    
    private func addTargets() {
        // 컬렉션에서 나오는 건 뷰 안에서만 일어나는 일이라 여기서 바로 처리합니다.
        collectionHeaderView.onBack = { [weak self] in
            self?.leaveCollection()
        }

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
        viewModel.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                // 들어가 있던 컬렉션이 사라졌으면(예: 구독 만료) 최상위로 되돌립니다.
                if self.openedCollectionId != nil, self.openedCollection == nil {
                    self.openedCollectionId = nil
                    self.selectedFolder = nil
                }
                self.refreshFolderList()
            }
            .store(in: &cancellables)

        // 새로 추가한 폴더를 골라 주고, 가로 목록에서 보이도록 스크롤합니다.
        // 목록 바인딩과 같은 스케줄러를 써야 '목록 갱신 → 선택' 순서가 유지됩니다.
        viewModel.$addedFolder
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] folder in
                self?.focusFolder(folder)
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
    private func focusFolder(_ folder: ShareFolder) {
        // 컬렉션 안에 만든 폴더는 그 컬렉션 안에서 보여 줘야 찾을 수 있습니다.
        openedCollectionId = folder.collectionId
        selectedFolder = folder

        guard let index = rows.firstIndex(where: {
            if case .folder(let row) = $0 { return row.isSame(as: folder) }
            return false
        }) else { return }

        // `selectedFolder` 의 reloadData 가 끝나고 레이아웃이 잡힌 뒤에 스크롤해야 먹습니다.
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  index < self.folderCollectionView.numberOfItems(inSection: 0) else { return }
            self.folderCollectionView.scrollToItem(at: IndexPath(item: index, section: 0),
                                                   at: .centeredHorizontally,
                                                   animated: true)
        }
    }

    // MARK: - 컬렉션 드나들기

    /// 컬렉션 안으로 들어갑니다.
    ///
    /// 이슈대로 **첫 번째 폴더가 골라진 채로** 들어갑니다. 다만 이미 이 컬렉션 안의 폴더를
    /// 골라 둔 채로 다시 들어온 경우에는 그 선택을 덮어쓰지 않습니다.
    private func enter(_ collection: ShareCollection) {
        openedCollectionId = collection.id

        let keepsSelection = selectedFolder.map { selected in
            collection.folders.contains { $0.isSame(as: selected) }
        } ?? false
        if keepsSelection {
            refreshFolderList()
        } else {
            // didSet 이 목록을 다시 그립니다.
            selectedFolder = collection.folders.first
        }
    }

    /// 컬렉션 바깥(최상위 목록)으로 나옵니다. 안에서 고른 폴더는 그대로 둡니다.
    public func leaveCollection() {
        openedCollectionId = nil
        refreshFolderList()
    }

    /// 머리글과 목록을 지금 상태에 맞춰 다시 그립니다.
    private func refreshFolderList() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if let openedCollection = self.openedCollection {
                self.collectionHeaderView.isHidden = false
                self.collectionHeaderView.configure(name: openedCollection.name,
                                                    folderCount: openedCollection.folders.count)
            } else {
                self.collectionHeaderView.isHidden = true
            }
            self.applyCollectionHeaderLayout(visible: self.openedCollection != nil)

            self.folderCollectionView.reloadData()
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
        return rows.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: FolderCollectionViewCell.reuseIdentifier, for: indexPath)
        let rows = self.rows
        guard let cell = dequeued as? FolderCollectionViewCell,
              rows.indices.contains(indexPath.row) else {
            return dequeued
        }

        switch rows[indexPath.row] {
        case .folder(let folder):
            let isSelected = selectedFolder?.isSame(as: folder) ?? false
            cell.configure(folder: folder, isSelected: isSelected)
        case .collection(let collection):
            // 컬렉션 자체는 고를 수 없습니다. 안의 폴더를 골라 뒀으면 그 이름을 보여 줍니다.
            let selectedChild = selectedFolder.flatMap { selected in
                collection.folders.first { $0.isSame(as: selected) }
            }
            cell.configure(collection: collection, selectedFolderName: selectedChild?.name)
        }
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        self.endEditing(true)

        let rows = self.rows
        guard rows.indices.contains(indexPath.item) else { return }

        switch rows[indexPath.item] {
        case .folder(let folder):
            // 폴더 선택/선택해제
            if let selected = selectedFolder, selected.isSame(as: folder) {
                self.selectedFolder = nil
            } else {
                self.selectedFolder = folder
            }
        case .collection(let collection):
            // 안의 폴더를 이미 골라 둔 컬렉션이면, 다시 눌렀을 때 선택을 풉니다.
            //
            // 고른 것을 다시 눌러 푸는 건 폴더와 같습니다. 고른 상태에서 또 들어가 버리면
            // 선택을 되돌릴 길이 없습니다. 푼 다음 한 번 더 누르면 그때 들어갑니다.
            let holdsSelection = selectedFolder.map { selected in
                collection.folders.contains { $0.isSame(as: selected) }
            } ?? false

            if holdsSelection {
                self.selectedFolder = nil
            } else {
                // 아무것도 고르지 않은 컬렉션은 **들어가는** 것입니다.
                self.enter(collection)
            }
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

// MARK: - '새 폴더 추가' 칸

/// 폴더 목록 맨 앞의 '새 폴더 추가' 칸.
///
/// 폴더 칸과 같은 모양(사진 자리 + 아래 이름)이라, 하나의 이미지로 두면
/// 칸 크기가 바뀔 때마다 리소스를 다시 그려야 합니다. 그래서 뷰로 짭니다.
final class ShareAddFolderButton: UIControl {

    private let box = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 10
        $0.layer.borderWidth = 1
        $0.layer.borderColor = UIColor.gray_100.cgColor
    }
    private let circle = UIView().then {
        $0.backgroundColor = .gray_100
        $0.layer.cornerRadius = 16
    }
    /// '+' 는 가로·세로 막대 두 개로 그립니다. 이것만을 위한 리소스를 새로 넣지 않습니다.
    private let plusHorizontal = UIView().then {
        $0.backgroundColor = .gray_300
        $0.layer.cornerRadius = 1.5
    }
    private let plusVertical = UIView().then {
        $0.backgroundColor = .gray_300
        $0.layer.cornerRadius = 1.5
    }
    private let titleLabel = UILabel().then {
        $0.text = Title.addFolder
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_300
        $0.textAlignment = .center
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        addSubview(box)
        box.addSubview(circle)
        circle.addSubview(plusHorizontal)
        circle.addSubview(plusVertical)
        addSubview(titleLabel)

        // 글자와 막대가 탭을 가로채면 버튼이 눌리지 않습니다.
        [box, circle, plusHorizontal, plusVertical, titleLabel].forEach {
            $0.isUserInteractionEnabled = false
        }

        box.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(box.snp.width)
        }
        circle.snp.makeConstraints { make in
            make.width.height.equalTo(32)
            make.center.equalToSuperview()
        }
        plusHorizontal.snp.makeConstraints { make in
            make.width.equalTo(14)
            make.height.equalTo(3)
            make.center.equalToSuperview()
        }
        plusVertical.snp.makeConstraints { make in
            make.width.equalTo(3)
            make.height.equalTo(14)
            make.center.equalToSuperview()
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(box.snp.bottom).offset(10)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(14)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - 컬렉션 머리글

/// 컬렉션 안에 들어갔을 때 목록 위에 뜨는 '← {컬렉션명} · 폴더 n개' 줄.
final class ShareCollectionHeaderView: UIView {

    /// 뒤로 가기를 눌렀을 때
    var onBack: (() -> Void)?

    let backButton = UIButton().then {
        $0.setImage(Image.goBack, for: .normal)
        $0.imageView?.contentMode = .scaleAspectFit
    }
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        addSubview(backButton)
        addSubview(titleLabel)

        backButton.snp.makeConstraints { make in
            make.leading.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }
        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(backButton.snp.trailing).offset(6)
            make.centerY.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
        }

        backButton.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 컬렉션 이름은 진하게, 폴더 개수는 옅게 한 줄에 붙여 씁니다.
    func configure(name: String, folderCount: Int) {
        let title = NSMutableAttributedString(
            string: name,
            attributes: [
                .font: TypoStyle.SuitH4.font as Any,
                .foregroundColor: UIColor.gray_700,
            ]
        )
        title.append(NSAttributedString(
            string: " · 폴더 \(folderCount)개",
            attributes: [
                .font: TypoStyle.SuitD2.font as Any,
                .foregroundColor: UIColor.gray_300,
            ]
        ))
        titleLabel.attributedText = title
    }

    @objc private func backButtonTapped() {
        onBack?()
    }
}
