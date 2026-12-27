//
//  AddViewController.swift
//  WishboardV2
//
//  Created by gomin on 2/22/25.
//

import Foundation
import UIKit
import Combine
import Lottie
import Then
import PhotosUI
import Moya
import Mantis

import Core
import WBNetwork
import ApplicationLibrary

enum AddItemType {
    case manual
    case modify
}

public protocol ActiveFieldDelegate: AnyObject {
    func setActiveField(_ field: UIView)
}

final class AddViewController: UIViewController {
    
    // MARK: - Properties
    
    private let addView: AddView
    private let viewModel = AddViewModel()
    private var cancellables = Set<AnyCancellable>()
    public var confirmAction: (() -> Void)?
    /// 신규 등록이 끝났을 때 등록된 아이템을 전달합니다.
    /// 화면을 닫은 뒤 그 아이템의 상세로 이동하는 데 씁니다.
    public var addCompletionAction: ((WishListResponse) -> Void)?
    
    // Album
    private let MAX_IMAGE_COUNT: Int = 10
    
    // Bottom Sheets
    private let backgroundDimView = UIView()
    private let folderSelectBottomSheet = FolderSelectBottomSheet()
    private let addFolderBottomSheet = FolderBottomSheet()
    /// 최상위에서 '새 폴더' 를 누르면 뜨는 '새 폴더/컬렉션 추가' 시트.
    private let newFolderSheetView = NewFolderOrCollectionBottomSheet()
    /// 지금 폴더를 만들어 넣을 컬렉션. 최상위에 만드는 중이면 nil 입니다.
    private var addingFolderCollectionId: Int?
    private let shoppingLinkBottomSheet = ShoppingLinkBottomSheet()
    /// 클립보드에 복사해 둔 링크로 아이템 정보를 불러올지 묻는 토스트
    private let clipboardLinkToast = ClipboardLinkToast()
    /// 화면당 한 번만 묻습니다.
    private var hasCheckedClipboard = false
    /// 진행 중인 아이템 파싱 요청. 시트를 닫으면 결과를 반영하지 않습니다.
    private var parsingTask: _Concurrency.Task<Void, Never>?
    /// 진행 중인 파싱을 쇼핑몰 링크 시트에서 시작했는지 여부.
    /// 시트를 닫을 때 취소할 대상인지 가리는 데 씁니다.
    private var isParsingFromBottomSheet = false
    private let selectDateBottomSheet = SelectDateBottomSheet()
    
    // 모드
    private let type: AddItemType
    private var item: WishListResponse?
    
    // Keyboard
    private weak var activeField: UIView?
    
    // 이미지 편집
    private var imagesToEdit: [UIImage] = []
    private var cropQueue: [UIImage] = []
    
    // MARK: - Initializers
    
    init(type: AddItemType, item: WishListResponse? = nil) {
        self.addView = AddView(viewModel: self.viewModel)
        self.type = type
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// 수정 모드라면 뷰모델에 데이터 삽입
    private func setModifyItemData() {
        self.addView.toolBar.configure(title: Title.modifyItem)
        
        // version , imageChanged 필드 추가
        self.viewModel.version = item?.version
        self.viewModel.imageChanged = false
        
        self.addView.itemNameSection.text = self.item?.itemName ?? ""
        let formattedText = FormatManager.shared.strToPrice(numStr: self.item?.itemPrice ?? "0")
        self.addView.itemPriceSection.text = "₩ \(formattedText ?? "")"
        
        if let itemName = self.item?.itemName, !itemName.isEmpty {
            self.viewModel.itemName = itemName
        }
        if let itemPrice = self.item?.itemPrice, !itemPrice.isEmpty {
            self.viewModel.itemPrice = itemPrice
        }
        self.viewModel.selectedFolderId = self.item?.folderId
        if let itemUrl = self.item?.itemUrl, !itemUrl.isEmpty {
            self.viewModel.selectedLink = itemUrl
        }
        if let itemMemo = self.item?.itemMemo,
           !itemMemo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.viewModel.memo = itemMemo
        }
        self.viewModel.selectedAlarmType =  Alarm.from(apiString: self.item?.itemNotificationType ?? "")?.rawValue
        self.viewModel.selectedAlarmDate = self.item?.itemNotificationDate?.replacingOccurrences(of: "T", with: " ")
        if let selectedAlarmType = viewModel.selectedAlarmType, let selectedAlarmDate = viewModel.selectedAlarmDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ko_KR")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

            if let date = formatter.date(from: selectedAlarmDate) {
                let calendar = Calendar.current
                let hour = calendar.component(.hour, from: date)
                let minute = calendar.component(.minute, from: date)
                
                let formattedDate = viewModel.formatToShortDate(selectedAlarmDate)
                let time = FormatManager.shared.convertTimeToKoreanFormat(hour: String(hour), minute: String(minute))
                self.viewModel.selectedAlarmDate = "\(formattedDate) \(time)"
                self.viewModel.selectedAlarm = "\(self.viewModel.selectedAlarmDate ?? "") \(selectedAlarmType)"
            }
        }
        
        // 서버에서 받은 이미지 배열 전환
        if let itemImages = self.item?.itemImages {
            for image in itemImages {
                if let imageUrl = image.itemImageUrl {
                    fetchImage(from: imageUrl) { image in
                        if let image = image {
                            DispatchQueue.main.async {
                                self.viewModel.selectedImages.append(image)
                            }
                        } else {
                            print("❌ 이미지 변환 실패")
                            DispatchQueue.main.async {
                                SnackBar.shared.show(type: .errorMessage)
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Life Cycles
    
    override func viewDidLoad() {
        self.view.backgroundColor = .white
        
        self.view.addSubview(addView)
        addView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
        }
        
        setupBindings()
        setupActions()
        setupDelegates()
        setupKeyboardObservers()
        
        setupBackgroundDimView()
        setupBottomSheet()
        setupNewFolderSheet()
        
        // 기존 값 주입은 폴더 조회와 무관합니다.
        // 묶어 두면 폴더 조회가 실패했을 때 수정 화면이 빈 채로 열립니다.
        if type == .modify {
            setModifyItemData()
        }

        // data - fetch FolderList
        // 폴더 목록이 늦게 도착해도 선택 상태는 $folders 구독에서 다시 맞춥니다.
        _Concurrency.Task {
            try? await self.viewModel.fetchFolders()
        }

        // 저장이 끝나는 순간 바로 띄울 수 있도록, 사용자가 입력하는 동안 광고를 미리 받아 둡니다.
        InterstitialAdManager.shared.preload()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        suggestClipboardLinkIfNeeded()
    }

    /// 화면에 이미 쇼핑몰 링크가 등록되어 있는지.
    /// 수정 모드는 기존 값 주입이 비동기라, 아직 반영 전일 수 있어 원본 아이템도 함께 봅니다.
    private var hasRegisteredShoppingLink: Bool {
        let link = viewModel.selectedLink ?? item?.itemUrl ?? ""
        return !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 화면 진입 시 클립보드에 복사된 쇼핑몰 링크가 있으면 불러오기를 제안합니다.
    private func suggestClipboardLinkIfNeeded() {
        guard !hasCheckedClipboard else { return }
        hasCheckedClipboard = true

        // 이미 쇼핑몰 링크가 등록된 화면이라면 제안하지 않습니다.
        guard !hasRegisteredShoppingLink else { return }

        // 클립보드에 문자열이 없으면 읽지 않습니다. (읽는 순간 OS 권한 알럿이 뜹니다)
        // 다른 앱에서 복사하면 안내 문구가 함께 담기는 경우가 많아, 본문에서 링크만 찾아 씁니다.
        guard UIPasteboard.general.hasStrings,
              let copiedLink = UIPasteboard.general.string?.firstShoppingLink()
        else { return }

        clipboardLinkToast.show(in: view) { [weak self] in
            self?.parseItem(with: copiedLink, fromBottomSheet: false)
        }
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        self.view.endEditing(true)
    }
    
    // MARK: - Bindings
    private func setupBindings() {
        addView.itemNameSection.`textPublisher`
            .receive(on: RunLoop.main)
            .assign(to: \.itemName, on: viewModel)
            .store(in: &cancellables)

        addView.itemPriceSection.textPublisher
            .receive(on: RunLoop.main)
            .assign(to: \.itemPrice, on: viewModel)
            .store(in: &cancellables)
        
        addView.memoSection.textPublisher
            .map { Optional($0) }
            .removeDuplicates()
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .assign(to: \.memo, on: viewModel)
            .store(in: &cancellables)
        
        viewModel.$folders
            .receive(on: RunLoop.main)
            .sink { [weak self] folders in
                guard let self = self else { return }
                self.addView.folderSection.entries = folders
                // 고른 폴더가 없을 때도 그대로 반영해야 선택 표시가 남지 않습니다.
                let selectedFolderId = self.viewModel.selectedFolderId
                self.addView.folderSection.selectFolder(with: selectedFolderId)
                self.folderSelectBottomSheet.selectedFolderId = selectedFolderId
            }
            .store(in: &cancellables)
        
        viewModel.$selectedFolderId
            .receive(on: RunLoop.main)
            .sink { [weak self] folderId in
                // 폴더를 해제하면 nil 이 들어와, 선택 표시도 함께 풀립니다.
                self?.addView.folderSection.selectFolder(with: folderId)
                self?.folderSelectBottomSheet.selectedFolderId = folderId
            }
            .store(in: &cancellables)
        
        viewModel.$selectedAlarm
            .receive(on: RunLoop.main)
            .sink { [weak self] text in
                if let text = text {
                    self?.addView.alarmSection.text = text
                }
            }
            .store(in: &cancellables)
        
        viewModel.$selectedLink
            .receive(on: RunLoop.main)
            .sink { [weak self] text in
                if let text = text {
                    self?.addView.itemLinkSection.text = text
                }
            }
            .store(in: &cancellables)
        
        viewModel.$memo
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] text in
                guard self?.addView.memoSection.textView?.isFirstResponder == false else { return }
                guard let text = text else { return }
                self?.addView.memoSection.text = text
            }
            .store(in: &cancellables)
        
        viewModel.isSaveEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] isEnabled in
                self?.addView.toolBar.updateButtonState(enabled: isEnabled) // 저장 버튼 활성화
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Actions
    private func setupActions() {
        addView.folderSection.onNewFolderTap = { [weak self] collectionId in
            guard let self else { return }
            self.view.endEditing(true)
            self.addingFolderCollectionId = collectionId

            if collectionId == nil {
                // 최상위에서는 폴더와 컬렉션 중에 고르게 합니다.
                self.showNewFolderSheet()
            } else {
                // 컬렉션 안에는 폴더만 만들 수 있습니다.
                self.showAddFolderBottomSheet()
            }
        }
        
        addView.folderSection.onFolderSelected = { [weak self] folderId in
            self?.view.endEditing(true)
            self?.viewModel.selectedFolderId = folderId
        }

        addView.folderSection.onArrowTap = { [weak self] in
            self?.view.endEditing(true)
            guard let folders = self?.viewModel.folders else {return}
            self?.showSelectFolderBottomSheet(for: folders)
        }
        
        addView.alarmSection.onTap = { [weak self] in
            self?.view.endEditing(true)
            self?.showDateBottomSheet()
        }
        
        addView.itemLinkSection.onTap = { [weak self] in
            self?.view.endEditing(true)
            self?.showLinkBottomSheet(with: self?.viewModel.selectedLink)
        }
        
        addView.selectNewImageAction = { [weak self] in
            self?.selectImage()
        }
    }
    
    private func setupDelegates() {
        addView.delegate = self
        addView.toolBar.delegate = self
    }
    
    // MARK: Alert Helper
    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "확인", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: Bottom Sheets
    /// 뒷배경뷰 설정
    private func setupBackgroundDimView() {
        backgroundDimView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        backgroundDimView.alpha = 0.0 // 초기에는 투명하게 설정
        view.addSubview(backgroundDimView)
        
        backgroundDimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissModal))
        backgroundDimView.addGestureRecognizer(tapGesture)
    }
    
    @objc private func dismissModal() {
        self.hideSelectFolderBottomSheet()
        self.hideAddFolerBottomSheet()
        self.hideNewFolderSheet()
        self.hideDateBottomSheet()
        self.hideLinkBottomSheet()
    }
    
    /// 시트 설정
    /// 폴더 선택 시트가 내려가 있을 때의 위치.
    /// 이 시트만 다른 바텀시트들보다 높아서 따로 계산합니다.
    private var hiddenFolderSheetOffset: CGFloat {
        view.frame.height * FolderSelectBottomSheet.heightRatio
    }
    
    private func setupBottomSheet() {
        view.addSubview(folderSelectBottomSheet)
        view.addSubview(addFolderBottomSheet)
        view.addSubview(shoppingLinkBottomSheet)
        view.addSubview(selectDateBottomSheet)
        
        folderSelectBottomSheet.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(hiddenFolderSheetOffset)
        }
        addFolderBottomSheet.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(view.frame.height * 0.4)
        }
        shoppingLinkBottomSheet.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(view.frame.height * 0.4)
        }
        selectDateBottomSheet.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(340)
        }
        // Folder Binding
        folderSelectBottomSheet.selectAction = { [weak self] folderId, _ in
            self?.hideSelectFolderBottomSheet()
            // 시트에서는 컬렉션 안의 폴더도 고를 수 있습니다. 칩 줄은 최상위로 되돌려
            // 어느 컬렉션의 폴더를 골랐는지가 '~~ 선택됨' 으로 보이게 합니다.
            self?.addView.folderSection.closeCollection()
            self?.viewModel.selectedFolderId = folderId
        }
        folderSelectBottomSheet.onClose = { [weak self] in
            self?.hideSelectFolderBottomSheet()
        }
        // Add Folder
        addFolderBottomSheet.onClose = { [weak self] in
            self?.view.endEditing(true)
            self?.hideAddFolerBottomSheet()
        }
        addFolderBottomSheet.onActionButtonTap = { [weak self] folderName, folderId in
            // 새 폴더 추가
            _Concurrency.Task {
                do {
                    self?.addFolderBottomSheet.actionButton.startAnimation()
                    try await self?.viewModel.addFolder(name: folderName,
                                                        in: self?.addingFolderCollectionId)
                    self?.view.endEditing(true)
                    self?.addFolderBottomSheet.actionButton.stopAnimation()
                    self?.hideAddFolerBottomSheet()
                } catch {
                    if let moyaError = error as? MoyaError, let response = moyaError.response {
                        if response.statusCode == 409 {
                            self?.addFolderBottomSheet.actionButton.stopAnimation()
                            self?.addFolderBottomSheet.displayErrorMessage("동일 이름의 폴더가 있어요!")
                        }
                    }
                    throw error
                }
            }
        }
        
        // Shopping Link Binding
        shoppingLinkBottomSheet.onClose = { [weak self] in
            // 이 시트에서 시작한 파싱을 기다리는 중이었다면 그 결과는 반영하지 않습니다.
            // 클립보드 토스트에서 시작한 파싱은 이 시트와 무관하므로 그대로 둡니다.
            if self?.isParsingFromBottomSheet == true {
                self?.parsingTask?.cancel()
            }
            self?.hideLinkBottomSheet()
        }
        shoppingLinkBottomSheet.onLinkOnlyButtonTap = { [weak self] link in
            self?.hideLinkBottomSheet()
            self?.viewModel.selectedLink = link
        }
        shoppingLinkBottomSheet.onParseButtonTap = { [weak self] link in
            self?.parseItem(with: link, fromBottomSheet: true)
        }
        // Select Date Binding
        selectDateBottomSheet.onClose = { [weak self] in
            self?.hideDateBottomSheet()
        }
        selectDateBottomSheet.onActionButtonTap = { [weak self] data in
            
            let (type, date, hour, minute) = data
            
            self?.hideDateBottomSheet()
            guard let type = data.0, let date = data.1, let hour = data.2, let minute = data.3 else {return}
            self?.viewModel.selectedAlarmType = type
            let time = FormatManager.shared.convertTimeToKoreanFormat(hour: hour, minute: minute)
            self?.viewModel.selectedAlarmDate = "\(date) \(time)"
            self?.viewModel.selectedAlarm = "\(self?.viewModel.selectedAlarmDate ?? "") \(type)"
        }
        selectDateBottomSheet.selectErrorAction = { [weak self] in
            #if WISHBOARD_APP
            SnackBar.shared.show(type: .selectPastTime)
            #else
            SnackBar(in: self).show(type: .selectPastTime)
            #endif
        }
    }
    
    /// 폴더 선택 시트 노출
    private func showSelectFolderBottomSheet(for folders: [FolderOrCollectionInfo]) {
        // 시트가 덮는 동안 토스트가 그 위에 남아 뒤쪽 화면을 조작하게 되므로 함께 내립니다.
        clipboardLinkToast.dismiss()
        DispatchQueue.main.async {
            self.view.endEditing(true)
            self.folderSelectBottomSheet.configure(with: folders)
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.folderSelectBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    /// 폴더 선택 시트 미노출
    private func hideSelectFolderBottomSheet() {
        DispatchQueue.main.async {
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.folderSelectBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.hiddenFolderSheetOffset)
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    /// 새 폴더 추가 시트 노출
    private func showAddFolderBottomSheet(for folder: FolderListResponse? = nil) {
        // 시트가 덮는 동안 토스트가 그 위에 남아 뒤쪽 화면을 조작하게 되므로 함께 내립니다.
        clipboardLinkToast.dismiss()
        DispatchQueue.main.async {
            self.tabBarController?.tabBar.isHidden = true
            self.addFolderBottomSheet.initView()
            
            self.addFolderBottomSheet.configure(with: folder)
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.addFolderBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    /// 새 폴더 추가 시트 숨김
    private func hideAddFolerBottomSheet() {
        DispatchQueue.main.async {
            self.addFolderBottomSheet.resetView()
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.addFolderBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.view.frame.height * 0.4)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    // MARK: - 새 폴더/컬렉션 추가 시트

    /// 최상위 폴더 선택 모드에서 '새 폴더' 를 눌렀을 때 뜨는 시트입니다.
    /// 하위 폴더 선택 모드에서는 폴더만 만들 수 있어 `addFolderBottomSheet` 을 그대로 씁니다.
    private func setupNewFolderSheet() {
        view.addSubview(newFolderSheetView)

        newFolderSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(NewFolderOrCollectionBottomSheet.sheetHeight)
            make.bottom.equalToSuperview().offset(NewFolderOrCollectionBottomSheet.sheetHeight)
        }

        newFolderSheetView.onClose = { [weak self] in
            self?.view.endEditing(true)
            self?.hideNewFolderSheet()
        }

        newFolderSheetView.onGuideTapped = { [weak self] in
            self?.view.endEditing(true)
            let sheet = CollectionFolderGuideBottomSheet()
            sheet.modalPresentationStyle = .overFullScreen
            self?.present(sheet, animated: false)
        }

        newFolderSheetView.onActionButtonTap = { [weak self] kind, name in
            switch kind {
            case .folder:
                self?.addFolderFromNewSheet(name: name)
            case .collection:
                self?.addCollectionFromNewSheet(name: name)
            }
        }
    }

    private func showNewFolderSheet() {
        // 시트가 덮는 동안 토스트가 그 위에 남아 뒤쪽 화면을 조작하게 되므로 함께 내립니다.
        clipboardLinkToast.dismiss()
        DispatchQueue.main.async {
            // 지난번에 고른 선택지와 입력값이 남지 않도록 비우고 나서 띄웁니다.
            self.newFolderSheetView.resetView()
            self.newFolderSheetView.initView()

            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.newFolderSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    private func hideNewFolderSheet() {
        DispatchQueue.main.async {
            self.newFolderSheetView.resetView()

            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.newFolderSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                        .offset(NewFolderOrCollectionBottomSheet.sheetHeight)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    /// 새 시트에서 '폴더' 를 골라 추가. 만든 폴더는 바로 골라 둡니다.
    private func addFolderFromNewSheet(name: String) {
        _Concurrency.Task {
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addFolder(name: name)
                self.view.endEditing(true)
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if error.httpStatusCode == 409 {
                    self.newFolderSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                } else {
                    SnackBar.shared.show(type: .errorMessage)
                }
            }
        }
    }

    /// 새 시트에서 '컬렉션' 을 골라 추가.
    ///
    /// 컬렉션은 유료 기능이라, 구독하지 않은 사람은 여기서 결제 유도 화면으로 보냅니다.
    /// 시트는 띄워 둔 채로 두어, 결제를 마치고 돌아오면 그대로 이어서 만들 수 있습니다.
    private func addCollectionFromNewSheet(name: String) {
        guard SubscriptionStore.shared.isSubscribed else {
            view.endEditing(true)
            present(PaywallViewController.makePresentable(entryPoint: .collection), animated: true)
            return
        }

        _Concurrency.Task {
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addCollection(name: name)
                self.view.endEditing(true)
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if error.httpStatusCode == 409 {
                    self.newFolderSheetView.displayErrorMessage("동일 이름의 컬렉션이 있어요!")
                } else {
                    SnackBar.shared.show(type: .errorMessage)
                }
            }
        }
    }
    
    /// '아이템 정보 불러오기' - 쇼핑몰 링크를 파싱해 상품 정보를 채웁니다.
    /// - Parameter fromBottomSheet: 쇼핑몰 링크 시트에서 시작했는지 여부.
    ///   클립보드 토스트에서 시작한 경우에는 시트가 떠 있지 않아 화면 자체에 로딩을 띄웁니다.
    private func parseItem(with link: String, fromBottomSheet: Bool) {
        parsingTask?.cancel()
        isParsingFromBottomSheet = fromBottomSheet
        parsingTask = _Concurrency.Task { [weak self] in
            guard let self = self else { return }

            // 조회 동안 로딩뷰 노출
            let loadingHost: any LoadingPresentable = fromBottomSheet ? self.shoppingLinkBottomSheet : self.addView
            loadingHost.showLoading()
            defer { loadingHost.hideLoading() }

            do {
                let parsedItem = try await self.viewModel.parseItem(link: link, hostView: self.view)

                // 응답을 기다리는 동안 시트를 닫았다면 반영하지 않습니다.
                guard !_Concurrency.Task.isCancelled else { return }

                // 상품명·이미지·가격 중 하나라도 못 가져왔으면 적재합니다.
                let missing = parsedItem.missingFields
                if !missing.isEmpty {
                    MixpanelTracker.shared.track(.itemParsingFailed(missing: missing, link: link))
                }

                // 서버도 링크 미리보기도 아무것도 못 가져온 경우에만 토스트를 띄웁니다.
                guard !parsedItem.isEmpty else {
                    self.viewModel.selectedLink = link
                    self.hideLinkBottomSheet()
                    SnackBar.shared.show(type: .failShoppingLink)
                    return
                }

                AnalyticsManager.shared.log(.itemParsed(source: .app))

                // 덮어쓸 입력값이 없다면 확인 없이 바로 채웁니다.
                guard self.hasItemInputToOverwrite else {
                    self.applyParsedItem(parsedItem, link: link)
                    self.hideLinkBottomSheet()
                    return
                }
                // 알럿은 시트 위가 아니라, 시트가 다 내려간 뒤에 띄웁니다.
                self.hideLinkBottomSheet { [weak self] in
                    self?.presentOverwriteAlert(for: parsedItem, link: link)
                }
            } catch {
                guard !_Concurrency.Task.isCancelled else { return }
                // 파싱에 실패해도 입력한 링크는 살려 둡니다.
                // 빨간 에러 메시지 없이 토스트로만 알리고 시트를 닫습니다.
                self.viewModel.selectedLink = link
                self.hideLinkBottomSheet()
                SnackBar.shared.show(type: .failShoppingLink)
            }
        }
    }

    /// 파싱 결과가 덮어쓰게 될 입력값(이미지 / 제목 / 가격)이 이미 있는지
    private var hasItemInputToOverwrite: Bool {
        let hasName = !viewModel.itemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // 가격은 '₩'나 콤마가 섞여 있을 수 있어 숫자만 남겨 확인합니다.
        let hasPrice = !FormatManager.shared.priceToStr(price: viewModel.itemPrice).isEmpty

        return !viewModel.selectedImages.isEmpty || hasName || hasPrice
    }

    /// 불러온 정보로 기존 입력값을 덮어쓸지 확인받습니다.
    /// '취소'를 누르면 링크만 등록된 상태로 둡니다.
    private func presentOverwriteAlert(for parsedItem: ParsedItemInfo, link: String) {
        let alert = AlertViewController(
            alertType: .custom(
                title: Title.overwriteItemInfo,
                message: Message.overwriteItemInfo,
                buttonTitles: [Title.cancel, Button.load],
                buttonColors: [.gray_600, .pink_700]
            )
        )
        // 시트는 알럿을 띄우기 전에 이미 내려가 있습니다.
        alert.buttonHandlers = [
            { [weak self] _ in
                // 취소 - 링크만 등록합니다.
                self?.viewModel.selectedLink = link
            },
            { [weak self] _ in
                self?.applyParsedItem(parsedItem, link: link)
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        present(alert, animated: true)
    }

    /// 파싱 결과를 아이템 등록/수정 화면에 반영합니다.
    /// 불러온 정보로 화면을 채우는 동작이므로, 이미지를 포함해 기존 입력값은 모두 응답값으로 대체합니다.
    private func applyParsedItem(_ parsedItem: ParsedItemInfo, link: String) {
        // 파싱에 사용한 링크도 함께 등록해, 저장 시 같이 전송되도록 합니다.
        viewModel.selectedLink = link

        if let itemName = parsedItem.name, !itemName.isEmpty {
            addView.itemNameSection.text = itemName
            viewModel.itemName = itemName
        }

        if let itemPrice = parsedItem.price, !itemPrice.isEmpty {
            let formattedPrice = FormatManager.shared.strToPrice(numStr: itemPrice) ?? ""
            addView.itemPriceSection.text = "₩ \(formattedPrice)"
            viewModel.itemPrice = itemPrice
        }

        // 링크 미리보기로 보완한 경우에는 이미지를 이미 받아 둔 상태입니다.
        if let image = parsedItem.image {
            applyParsedImage(image)
            return
        }

        guard let itemImageUrl = parsedItem.imageUrl, !itemImageUrl.isEmpty else { return }
        fetchImage(from: itemImageUrl) { [weak self] image in
            guard let self = self, let image = image else { return }
            self.applyParsedImage(image)
        }
    }

    /// 기존에 고른 이미지는 모두 비우고 불러온 이미지로 대체합니다.
    /// 배열의 첫 번째가 되므로 '대표 사진'도 이 이미지에 붙습니다.
    private func applyParsedImage(_ image: UIImage) {
        viewModel.selectedImages = [image]
        viewModel.imageChanged = true
    }

    /// 쇼핑몰 링크 입력 시트 노출
    private func showLinkBottomSheet(with prevLink: String? = nil) {
        // 시트가 덮는 동안 토스트가 그 위에 남아 뒤쪽 화면을 조작하게 되므로 함께 내립니다.
        clipboardLinkToast.dismiss()
        DispatchQueue.main.async {
            self.shoppingLinkBottomSheet.configure(with: prevLink)
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.shoppingLinkBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    /// 쇼핑몰 링크 입력 시트 미노출
    /// - Parameter completion: 시트가 완전히 내려간 뒤 실행할 동작
    private func hideLinkBottomSheet(completion: (() -> Void)? = nil) {
        DispatchQueue.main.async {
            self.shoppingLinkBottomSheet.removeObservers()
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.shoppingLinkBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.view.frame.height * 0.4)
                }
                self.view.layoutIfNeeded()
            } completion: { _ in
                completion?()
            }
        }
    }
    
    /// 날짜 선택 시트 노출
    private func showDateBottomSheet() {
        // 시트가 덮는 동안 토스트가 그 위에 남아 뒤쪽 화면을 조작하게 되므로 함께 내립니다.
        clipboardLinkToast.dismiss()
        DispatchQueue.main.async {
            self.view.endEditing(true)
            self.selectDateBottomSheet.configure()
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.selectDateBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    /// 날짜 선택 시트 미노출
    private func hideDateBottomSheet() {
        DispatchQueue.main.async {
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.selectDateBottomSheet.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(340)
                }
                self.view.layoutIfNeeded()
            }
        }
    }
}

// MARK: - ImagePicker 관련 Methods & Delegates
extension AddViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate {
    /// Image Picker
    @objc private func selectImage() {
        self.view.endEditing(true)
        
        if self.viewModel.selectedImages.count >= 10 {
            SnackBar.shared.show(type: .imageLimit)
            return
        }
        
        let actionSheet = UIAlertController(title: "사진 선택", message: nil, preferredStyle: .actionSheet)
        
        let action = UIAlertAction(title: "사진 찍기", style: .default) { _ in
            self.openCamera()
        }
        action.setValue(UIColor.gray_700, forKey: "titleTextColor")
        
        let album = UIAlertAction(title: "사진 보관함", style: .default) { _ in
            self.openPhotoLibrary()
        }
        album.setValue(UIColor.gray_700, forKey: "titleTextColor")

        let cancel = UIAlertAction(title: "취소", style: .cancel)
        cancel.setValue(UIColor.gray_700, forKey: "titleTextColor")

        actionSheet.addAction(action)
        actionSheet.addAction(album)
        actionSheet.addAction(cancel)
        
        present(actionSheet, animated: true)
    }
    
    private func openCamera() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            let picker = UIImagePickerController()
            picker.delegate = self
            picker.sourceType = .camera
            present(picker, animated: true)
        } else {
            showAlert(title: "카메라 사용 불가", message: "이 기기에서는 카메라를 사용할 수 없습니다.")
        }
    }
    
    private func openPhotoLibrary() {
        // 이미지의 Identifier를 사용하기 위해서는 초기화를 shared로
        var config = PHPickerConfiguration(photoLibrary: .shared())
        // 라이브러리에서 보여줄 Assets을 필터 (기본값: 이미지, 비디오, 라이브포토)
        config.filter = PHPickerFilter.any(of: [.images])
        // 다중 선택 갯수 설정 (이미 선택된 사진 갯수 기반으로 최대 10장 로직 정의)
        let selectedImageCount = self.viewModel.selectedImages.count
        config.selectionLimit = MAX_IMAGE_COUNT - selectedImageCount
        // 선택 동작을 나타냄 (default: 기본 틱 모양, ordered: 선택한 순서대로 숫자로 표현, people: 뭔지 모르겠게요)
        config.selection = .ordered
        // 트랜스 코딩을 방지
        config.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }
    
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {

        guard let image = info[.originalImage] as? UIImage else {
            picker.dismiss(animated: true)
            return
        }

        // 카메라 촬영 이미지도 편집 큐로 추가
        self.cropQueue = [image]

        picker.dismiss(animated: true) {
            self.presentNextCropIfNeeded()
        }
    }
    
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
    
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        dismiss(animated: true)

        // ✅ 10장 초과 체크
        if results.count > 10 {
            SnackBar.shared.show(type: .imageLimit)
            return
        }

        // ✅ 단순 로딩 (id/기억 로직 없이)
        var images: [UIImage?] = Array(repeating: nil, count: results.count)
        let group = DispatchGroup()

        for (index, result) in results.enumerated() {
            group.enter()
            result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                defer { group.leave() }
                if let image = object as? UIImage {
                    images[index] = image
                }
            }
        }

        group.notify(queue: .main) {
            let finalImages = images.compactMap { $0 }
            if self.viewModel.selectedImages.count + finalImages.count > 10 {
                SnackBar.shared.show(type: .imageLimit)
                return
            }
            
            // 유저가 선택한 최종 이미지들
            self.imagesToEdit = finalImages

            // 기존 이미지 뒤에 순서대로 들어가므로 인덱스 맞춰줌
            self.cropQueue = finalImages

            // 편집 시작
            self.presentNextCropIfNeeded()
        }
    }
}

// MARK: - 사진 편집 기능

extension AddViewController: CropViewControllerDelegate {
    func cropViewControllerDidCrop(
        _ cropViewController: CropViewController,
        cropped: UIImage,
        transformation: Transformation,
        cropInfo: CropInfo
    ) {
        dismiss(animated: true)

        // 1) 편집 완료된 이미지를 selectedImages에 넣고
        viewModel.selectedImages.append(cropped)

        // 다음 이미지 크롭 진행
        presentNextCropIfNeeded()
    }

    func cropViewControllerDidCancel(_ cropViewController: CropViewController, original: UIImage) {
        dismiss(animated: true)
        
        // 취소하면 원본으로 유지하고 다음 이미지로 넘어감
        viewModel.selectedImages.append(original)
        presentNextCropIfNeeded()
    }
    
    private func presentNextCropIfNeeded() {
        guard cropQueue.isEmpty == false else {
            // 모든 작업 완료
            viewModel.imageChanged = true
            return
        }

        // queue에서 맨 앞 이미지 하나 꺼내서 크롭
        let next = cropQueue.removeFirst()
        let cropVC = Mantis.cropViewController(image: next)
        cropVC.delegate = self
        present(cropVC, animated: true)
    }
}

// MARK: - 상단바 Delegate
extension AddViewController: AddToolBarDelegate {
    func leftItemTap() {
        // 아이템 파싱 중이었다면 그 결과가 반영되지 않도록 합니다.
        parsingTask?.cancel()
        clipboardLinkToast.dismiss()
        self.dismiss(animated: true)
    }
    
    func rightItemTap() {
        _Concurrency.Task {
            do {
                self.view.endEditing(true)
                // 저장(등록/편집) 동안 로딩뷰 노출 (상단바는 가리지 않습니다)
                self.addView.showLoading()
                
                var addedItem: WishListResponse?

                if self.type == .manual {
                    addedItem = try await self.viewModel.addItem()
                    AnalyticsManager.shared.log(.itemAdded(source: .manual))
                } else if self.type == .modify {
                    guard let itemIdx = self.item?.id else {
                        self.addView.hideLoading()
                        return
                    }
                    try await self.viewModel.modifyItem(idx: itemIdx)
                }

                // 미구독 사용자에게는 광고가 반드시 보여야 합니다. 등록 화면을 열자마자
                // 저장하면 아직 광고가 안 와 있을 수 있어서, 로딩뷰를 띄워 둔 채로 잠깐
                // 기다립니다. 끝까지 안 오면 기다리지 않고 넘어갑니다.
                await InterstitialAdManager.shared.waitUntilReady()

                self.addView.hideLoading()

                self.dismiss(animated: true) {
                    // 전면광고를 먼저 띄우고, 닫힌 뒤에 원래 흐름을 이어 갑니다.
                    // 준비된 광고가 없으면 기다리지 않고 바로 이어집니다.
                    InterstitialAdManager.shared.show {
                        // 스낵바 노출
                        if self.type == .manual {
                            SnackBar.shared.show(type: .addItem)
                        } else if self.type == .modify {
                            SnackBar.shared.show(type: .modifyItem)
                        }

                        // 화면이 닫힌 뒤에 이동해야 이동 대상이 가려지지 않습니다.
                        if let addedItem = addedItem {
                            self.addCompletionAction?(addedItem)
                        }
                    }
                }
                self.confirmAction?()
                
            } catch {
                self.addView.hideLoading()
                
                if let moyaError = error as? MoyaError, let response = moyaError.response {
                    switch response.statusCode {
                    case 403 where error.apiError?.code == "MEMBERSHIP_REQUIRED":
                        // 구독이 필요한 폴더(컬렉션 안 폴더)에 담으려 한 경우입니다.
                        //
                        // 폴더 목록에서 `hidden=true` 를 걸러 내면 여기까지 올 일이 거의 없습니다.
                        // 그 전까지의 방어막이고, 걸러 낸 뒤에는 구독 상태가 어긋난 순간에만
                        // 닿는 자리라 결제 유도 화면까지 띄우지 않고 사유만 알려 줍니다.
                        if let message = error.apiError?.message, !message.isEmpty {
                            SnackBar.shared.show(type: .custom(message))
                        } else {
                            SnackBar.shared.show(type: .errorMessage)
                        }
                    case 409:
                        SnackBar.shared.show(type: .otherUserModifying)
                    default:
                        SnackBar.shared.show(type: .errorMessage)
                    }
                } else {
                    SnackBar.shared.show(type: .errorMessage)
                }
                
                throw error
            }
        }
    }
}

// MARK: - 활성화 필드 Delegate
extension AddViewController: ActiveFieldDelegate {
    func setActiveField(_ field: UIView) {
        self.activeField = field
    }
}

// MARK: - Keyboard 관련 Methodds & Delegates
extension AddViewController {
    
    /// 키보드 옵저버 추가
    private func setupKeyboardObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillShow(_:)),
            name: UIResponder.keyboardWillShowNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }
    
    /// 키보드 나타날 때 호출
    @objc private func keyboardWillShow(_ notification: Foundation.Notification) {
        guard let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        
        let keyboardHeight = keyboardFrame.height
        let bottomInset = keyboardHeight - view.safeAreaInsets.bottom
        
        UIView.animate(withDuration: 0.3) {
            self.addView.scrollView.contentInset.bottom = bottomInset
            self.addView.scrollView.verticalScrollIndicatorInsets.bottom = bottomInset
        }
        
        // 현재 포커싱된 뷰를 스크롤
        if let field = activeField {
            self.scrollToActiveField(field, keyboardHeight: keyboardHeight)
        }
    }
    
    /// 키보드 사라질 때 호출
    @objc private func keyboardWillHide(_ notification: Foundation.Notification) {
        UIView.animate(withDuration: 0.3) {
            self.addView.scrollView.contentInset.bottom = 0
            self.addView.scrollView.verticalScrollIndicatorInsets.bottom = 0
        }
    }
    
    /// 현재 포커싱된 필드를 키보드 높이에 맞게 조정
    private func scrollToActiveField(_ activeField: UIView, keyboardHeight: CGFloat) {
        // scrollView 기준으로 frame 변환
        let scrollView = self.addView.scrollView
        let fieldFrameInScrollView = activeField.convert(activeField.bounds, to: scrollView)
        
        // 현재 스크롤 offset + visible height (keyboard 고려)
        let visibleHeight = scrollView.bounds.height - keyboardHeight
        let visibleRect = CGRect(x: 0, y: scrollView.contentOffset.y, width: scrollView.bounds.width, height: visibleHeight)
        
        if !visibleRect.contains(fieldFrameInScrollView) {
            // 아래로 스크롤해야 함
            scrollView.scrollRectToVisible(fieldFrameInScrollView.insetBy(dx: 0, dy: -20), animated: true)
        }
    }
}

extension AddViewController {
    func fetchImage(from urlString: String, completion: @escaping (UIImage?) -> Void) {
        guard let url = URL(string: urlString) else {
            completion(nil)
            return
        }

        // http 주소면 https 로 먼저 받아 보고, 그쪽이 안 되면 원래 주소로 다시 받습니다.
        if let secureURL = url.upgradedToHTTPS {
            downloadImage(from: secureURL, fallback: url, completion: completion)
        } else {
            downloadImage(from: url, fallback: nil, completion: completion)
        }
    }

    /// - Parameter fallback: 실패했을 때 한 번 더 시도할 주소. 없으면 거기서 끝냅니다.
    private func downloadImage(from url: URL, fallback: URL?, completion: @escaping (UIImage?) -> Void) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            if let data = data, let image = UIImage(data: data) {
                DispatchQueue.main.async { completion(image) }
                return
            }

            if let fallback = fallback {
                print("⚠️ https 로 못 받아 원래 주소로 다시 받습니다: \(fallback.absoluteString)")
                self?.downloadImage(from: fallback, fallback: nil, completion: completion)
                return
            }

            print("❌ 이미지 다운로드 실패: \(error?.localizedDescription ?? "유효하지 않은 이미지 데이터")")
            // 호출한 쪽이 화면을 건드리므로 결과는 늘 메인에서 돌려줍니다.
            DispatchQueue.main.async { completion(nil) }
        }.resume()
    }
}
