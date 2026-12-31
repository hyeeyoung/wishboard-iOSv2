//
//  ShareViewController.swift
//  Share Extension
//
//  Created by gomin on 8/25/24.
//

import UIKit
import Combine
import Core
import WBNetwork
import ApplicationLibrary
import Kingfisher

class ShareViewController: UIViewController {
    
    private let shareView = ShareView()
    private let viewModel = ShareViewModel()
    
    private let folderSheetView = FolderBottomSheet()
    /// 최상위에서 '새 폴더 추가' 를 눌렀을 때 뜨는 '새 폴더/컬렉션 추가' 시트
    private let newFolderSheetView = ShareNewFolderOrCollectionBottomSheet()
    /// '컬렉션과 폴더, 어떻게 다른가요' 안내 시트
    private let guideSheetView = ShareCollectionFolderGuideBottomSheet()

    /// 안내 시트 전용 어두운 배경.
    ///
    /// 공용 `backgroundDimView` 는 '새 폴더/컬렉션 추가' 시트 **아래**에 깔려 있습니다.
    /// 안내 시트만 앞으로 끌어올리면 그 사이에 낀 추가 시트의 머리말이 안내 시트 위로
    /// 비어져 나와, 머리말이 둘인 것처럼 보입니다.
    /// 앱에서는 이 안내가 화면(`.overFullScreen`) 으로 떠서 아래 시트까지 통째로 덮습니다.
    /// 익스텐션에는 그런 화면이 없어, 안내 시트 바로 밑에 깔 어두운 배경을 따로 둡니다.
    private let guideDimView = UIView()
    private let alarmSheetView = SelectDateBottomSheet()
    private let backgroundDimView = UIView()
    
    private var link: String?
    /// 점검 토스트를 마지막으로 띄운 시각
    private var lastMaintenanceToastAt: Date?
    private var cancellables = Set<AnyCancellable>()

    override func viewDidLoad() {
        super.viewDidLoad()

        // 익스텐션은 앱과 다른 프로세스라 믹스패널도 여기서 따로 켭니다.
        MixpanelTracker.shared.initialize()
        if let userId = UserManager.userId {
            MixpanelTracker.shared.identify(userId: userId)
        }

        AnalyticsManager.shared.log(.shareExtensionOpened)

        // 익스텐션 프로세스는 재사용될 수 있어, 이전 실행의 점검 상태를 지우고 시작합니다.
        MaintenanceState.isActive = false

        setUpShareView()
        setupBackgroundDimView()
        setupBottomSheet()
        setupNewFolderSheet()
        setupGuideSheet()
        setUpObservers()
        setupBindings()
        
        // fetch datas
        // 폴더 리스트 조회와 아이템 파싱 조회가 모두 끝날 때까지 로딩뷰를 노출합니다.
        shareView.showLoading()
        shareView.showLoading()
        shareView.updateCompleteButtonState()

        // 점검 중이거나 강제 업데이트 대상이면 토스트만 띄우고 조회하지 않습니다.
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if let reason = await self.blockReason() {
                self.showBlockToast(reason)
                self.shareView.hideLoading()
                self.shareView.hideLoading()
                self.shareView.updateCompleteButtonState()
                return
            }
            self.fetchShareData()
        }
    }

    /// 폴더 리스트와 공유된 링크의 아이템 정보를 가져옵니다.
    private func fetchShareData() {
        Task { @MainActor [weak self] in
            defer {
                self?.shareView.hideLoading()
                self?.shareView.updateCompleteButtonState()
            }

            do {
                try await self?.viewModel.fetchFolders()
            } catch {
                // 폴더 조회 실패 시에도 로딩뷰는 내리고, 폴더 없이 진행합니다.
            }
        }

        viewModel.getSharedUrl(self) { [weak self] url in
            Task { @MainActor in
                defer {
                    self?.shareView.hideLoading()
                    self?.shareView.updateCompleteButtonState()
                }

                // 유효한 URL을 못 뽑은 경우, 서버 호출 없이 스낵바만 노출
                guard !url.isEmpty else {
                    if UserManager.accessToken != nil && UserManager.refreshToken != nil {
                        SnackBar(in: self).show(type: .failShoppingLink)
                    }
                    return
                }

                do {
                    // 아이템 정보 파싱
                    self?.link = url
                    guard let self = self else { return }
                    let parsed = try await self.viewModel.fetchItem(link: url, hostView: self.view)

                    // 상품명·이미지·가격 중 하나라도 못 가져왔으면 적재합니다.
                    let missing = parsed.missingFields
                    if !missing.isEmpty {
                        MixpanelTracker.shared.track(.itemParsingFailed(missing: missing, link: url))
                    }

                    // 서버도 링크 미리보기도 아무것도 못 가져온 경우에만 스낵바 노출
                    guard !parsed.isEmpty else {
                        if UserManager.accessToken == nil || UserManager.refreshToken == nil { return }
                        SnackBar(in: self).show(type: .failShoppingLink)
                        return
                    }

                    AnalyticsManager.shared.log(.itemParsed(source: .shareExtension))
                } catch {
                    // 파싱 실패 시 스낵바 노출
                    // 미로그인 상태에서는 스낵바 미노출
                    if UserManager.accessToken == nil || UserManager.refreshToken == nil { return }
                    SnackBar(in: self).show(type: .failShoppingLink)
                    throw error
                }
            }
        }
    }

    // MARK: - 점검 / 업데이트 확인

    /// 링크 공유를 막아야 하는 사유
    private enum ShareBlockReason {
        /// 서비스 점검 중
        case maintenance
        /// 최소 지원 버전 미만이라 앱부터 업데이트해야 함
        case forceUpdate
    }

    /// 앱 진입과 같은 버전 조회 API 로 점검·강제 업데이트 여부를 봅니다.
    ///
    /// 조회에 실패하면 알 수 없으니 평소처럼 진행합니다. 진행 중 점검이면 이후 503 응답으로 다시 알게 됩니다.
    /// 권장 업데이트는 공유를 막지 않으므로 보지 않습니다.
    private func blockReason() async -> ShareBlockReason? {
        let usecase = GetVersionUseCase(repository: VersionRepository())
        guard let response = try? await usecase.execute() else { return nil }

        if let maintenance = response.maintenance, maintenance.isActive {
            MaintenanceState.isActive = true
            return .maintenance
        }

        // 버전을 못 읽으면 비교하지 않습니다. 빈 문자열은 어떤 버전보다도 낮게 비교돼, 늘 업데이트로 보일 수 있습니다.
        let currentVersion = Bundle.appVersion
        if !currentVersion.isEmpty,
           let minVersion = response.minVersion,
           currentVersion.compare(minVersion, options: .numeric) == .orderedAscending {
            return .forceUpdate
        }
        return nil
    }

    /// 사유에 맞는 토스트
    private func showBlockToast(_ reason: ShareBlockReason) {
        switch reason {
        case .maintenance: showMaintenanceToast()
        case .forceUpdate: SnackBar(in: self).show(type: .appUpdateRequired)
        }
    }

    /// 점검 토스트
    ///
    /// 폴더·파싱 API 가 동시에 503 을 받아 겹쳐 뜨지 않도록, 떠 있는 동안(약 3.5초)은 다시 띄우지 않습니다.
    private func showMaintenanceToast() {
        if let last = lastMaintenanceToastAt, Date().timeIntervalSince(last) < 3.5 { return }
        lastMaintenanceToastAt = Date()
        SnackBar(in: self).show(type: .serviceMaintenance)
    }

    /// 사용 중 점검이 시작됨 (API 503 + `X-Maintenance-Mode: true`)
    @objc private func didReceiveMaintenance() {
        DispatchQueue.main.async { [weak self] in
            self?.showMaintenanceToast()
        }
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        self.dismissKeyboard()
    }
    
    private func setUpShareView() {
        self.view.addSubview(shareView)
        shareView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        shareView.configure(with: viewModel)
        
        shareView.setNotificationButton.addTarget(self, action: #selector(setNotiButtonTapped), for: .touchUpInside)
        shareView.addFolderButton.addTarget(self, action: #selector(addFolderButtonTapped), for: .touchUpInside)
        shareView.quitButton.addTarget(self, action: #selector(quitShareView), for: .touchUpInside)
        shareView.completeButton.addTarget(self, action: #selector(addItem), for: .touchUpInside)
    }
    
    private func setUpObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didReceiveMaintenance), name: .ServiceMaintenance, object: nil)
    }
    
    private func setupBindings() {
        viewModel.$selectedAlarm
            .receive(on: RunLoop.main)
            .sink { [weak self] text in
                self?.shareView.configureNotiDateButton(text ?? Button.setNoti)
            }
            .store(in: &cancellables)
        
        viewModel.$isLogined
            .receive(on: RunLoop.main)
            .sink { [weak self] isLogined in
                self?.shareView.updateCompleteButtonState()
            }
            .store(in: &cancellables)
        
        shareView.clearNotiAction = { [weak self] in
            self?.viewModel.selectedAlarm = nil
        }
    }
    
    private func setupBackgroundDimView() {
        backgroundDimView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        backgroundDimView.alpha = 0.0 // 초기에는 투명하게 설정
        view.addSubview(backgroundDimView)
        
        backgroundDimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    private func setupBottomSheet() {
        view.addSubview(folderSheetView)
        view.addSubview(alarmSheetView)
        
        folderSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(view.frame.height * 0.4)
        }
        
        folderSheetView.onClose = { [weak self] in
            self?.dismissKeyboard()
            self?.hideBottomSheet()
        }
        
        folderSheetView.onActionButtonTap = { [weak self] folderName, folder in
            guard let self = self else { return }

            // 이 시트는 컬렉션 안에 들어가 있을 때만 씁니다. 그래서 그 컬렉션 안에 만듭니다.
            let collectionId = self.shareView.openedCollectionId

            // 결과를 보고 안내합니다. 기다리지 않고 '추가되었어요' 를 띄우면,
            // 같은 이름이라 실패했을 때도 성공했다고 알리게 됩니다.
            Task { @MainActor in
                self.folderSheetView.actionButton.startAnimation()
                do {
                    try await self.viewModel.addFolder(name: folderName, in: collectionId)
                    self.dismissKeyboard()
                    self.folderSheetView.actionButton.stopAnimation()
                    self.hideBottomSheet()
                    // 추가된 폴더는 뷰모델이 알려 주고, 뷰가 그 폴더를 골라 보여 줍니다.
                    SnackBar(in: self).show(type: .addFolder)
                } catch {
                    self.folderSheetView.actionButton.stopAnimation()
                    if error.httpStatusCode == 409 {
                        // 이름만 고치면 되므로 시트를 열어 둔 채 입력란에 알려 줍니다.
                        self.folderSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                    } else {
                        self.hideBottomSheet()
                        SnackBar(in: self).show(type: .errorMessage)
                    }
                }
            }
        }
        
        alarmSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(340)
        }
        alarmSheetView.onClose = { [weak self] in
            self?.hideDateBottomSheet()
        }
        // 상품알림설정 이후
        alarmSheetView.onActionButtonTap = { [weak self] data in
            self?.hideDateBottomSheet()
            guard let type = data.0, let date = data.1, let hour = data.2, let minute = data.3 else {return}
            
            self?.viewModel.selectedAlarmType = type
            let time = FormatManager.shared.convertTimeToKoreanFormat(hour: hour, minute: minute)
            self?.viewModel.selectedAlarmDate = "\(date) \(time)"
            self?.viewModel.selectedAlarm = "\(self?.viewModel.selectedAlarmDate ?? "") \(type)"
        }
        
        alarmSheetView.selectErrorAction = { [weak self] in
            #if WISHBOARD_APP
            SnackBar.shared.show(type: .selectPastTime)
            #else
            SnackBar(in: self).show(type: .selectPastTime)
            #endif
        }
    }
    
    /// 폴더 관련 바텀시트 노출
    /// - Parameter folder: 폴더 정보 - nil이라면 '새 폴더 추가' / nil이 아니라면 '폴더명 수정'
    private func showBottomSheet(for folder: FolderListResponse? = nil) {
        DispatchQueue.main.async {
            self.dismissKeyboard()
            self.folderSheetView.initView()
            self.folderSheetView.configure(with: folder)
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.folderSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    private func hideBottomSheet() {
        DispatchQueue.main.async {
            self.dismissKeyboard()
            self.folderSheetView.resetView()
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.folderSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.view.frame.height * 0.4)
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    // MARK: - 새 폴더/컬렉션 추가 시트

    private func setupNewFolderSheet() {
        view.addSubview(newFolderSheetView)

        newFolderSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(newFolderSheetView.sheetHeight)
            make.bottom.equalToSuperview().offset(newFolderSheetView.sheetHeight)
        }

        newFolderSheetView.onClose = { [weak self] in
            self?.dismissKeyboard()
            self?.hideNewFolderSheet()
        }

        newFolderSheetView.onGuideTapped = { [weak self] in
            self?.dismissKeyboard()
            self?.showGuideSheet()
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
        DispatchQueue.main.async {
            self.dismissKeyboard()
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
            self.dismissKeyboard()
            self.newFolderSheetView.resetView()

            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.newFolderSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.newFolderSheetView.sheetHeight)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    /// 새 시트에서 '폴더' 를 골라 추가. 최상위 폴더라 구독이 없어도 됩니다.
    private func addFolderFromNewSheet(name: String) {
        Task { @MainActor in
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addFolder(name: name, in: nil)
                self.dismissKeyboard()
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
                // 추가된 폴더는 뷰모델이 알려 주고, 뷰가 그 폴더를 골라 보여 줍니다.
                SnackBar(in: self).show(type: .addFolder)
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if error.httpStatusCode == 409 {
                    // 이름만 고치면 되므로 시트를 열어 둔 채 입력란에 알려 줍니다.
                    self.newFolderSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                } else {
                    self.hideNewFolderSheet()
                    SnackBar(in: self).show(type: .errorMessage)
                }
            }
        }
    }

    /// 새 시트에서 '컬렉션' 을 골라 추가.
    ///
    /// 구독하지 않은 사람은 시트에서 컬렉션을 아예 고를 수 없어 여기까지 오지 않습니다.
    /// 그래도 구독이 중간에 끝나 403 이 오면, 결제 유도 화면 대신 서버가 준 사유를 보여 줍니다.
    private func addCollectionFromNewSheet(name: String) {
        Task { @MainActor in
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addCollection(name: name)
                self.dismissKeyboard()
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
                SnackBar(in: self).show(type: .addCollection)
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if error.httpStatusCode == 409 {
                    self.newFolderSheetView.displayErrorMessage("동일 이름의 컬렉션이 있어요!")
                } else if error.httpStatusCode == 403,
                          let message = error.apiError?.message {
                    self.hideNewFolderSheet()
                    SnackBar(in: self).show(type: .custom(message))
                } else {
                    self.hideNewFolderSheet()
                    SnackBar(in: self).show(type: .errorMessage)
                }
            }
        }
    }

    // MARK: - 컬렉션/폴더 안내 시트

    private func setupGuideSheet() {
        guideDimView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        guideDimView.alpha = 0.0
        // 공용 딤드와 마찬가지로 눌러서 닫지는 않습니다. 닫기는 X 버튼뿐입니다.
        guideDimView.isUserInteractionEnabled = false
        view.addSubview(guideDimView)
        guideDimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        view.addSubview(guideSheetView)

        guideSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(ShareCollectionFolderGuideBottomSheet.hiddenOffset)
        }

        guideSheetView.onClose = { [weak self] in
            self?.hideGuideSheet()
        }
    }

    /// 안내 시트는 '새 폴더/컬렉션 추가' 시트 위에 겹쳐 띄웁니다.
    private func showGuideSheet() {
        DispatchQueue.main.async {
            // 아래 시트까지 덮도록 전용 딤드를 안내 시트 바로 밑으로 올립니다.
            self.view.bringSubviewToFront(self.guideDimView)
            self.view.bringSubviewToFront(self.guideSheetView)

            UIView.animate(withDuration: 0.3) {
                self.guideDimView.alpha = 1.0
                self.backgroundDimView.alpha = 1.0
                self.guideSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    private func hideGuideSheet() {
        DispatchQueue.main.async {
            UIView.animate(withDuration: 0.3) {
                self.guideDimView.alpha = 0.0
                self.guideSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                        .offset(ShareCollectionFolderGuideBottomSheet.hiddenOffset)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    /// 날짜 선택 시트 노출
    private func showDateBottomSheet() {
        DispatchQueue.main.async {
            self.dismissKeyboard()
            self.alarmSheetView.configure()
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.alarmSheetView.snp.updateConstraints { make in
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
                self.alarmSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(340)
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    // MARK: - Actions
    
    /// 키보드 내림
    @objc private func dismissKeyboard() {
        self.view.endEditing(true)
    }
    
    /// 새 폴더 추가
    @objc private func addFolderButtonTapped() {
        // 로그인 상태가 아니라면 비활성화
        if UserManager.accessToken == nil || UserManager.refreshToken == nil {
            return
        }

        // 컬렉션 안에서는 폴더만 만들 수 있습니다. (컬렉션 안에 컬렉션은 없습니다)
        if shareView.openedCollectionId != nil {
            self.showBottomSheet()
        } else {
            self.showNewFolderSheet()
        }
    }
    
    /// 알림 설정 추가
    @objc private func setNotiButtonTapped() {
        self.showDateBottomSheet()
    }
    
    /// 링크 공유 종료
    @objc private func quitShareView() {
        self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
    
    /// 아이템 추가
    @objc private func addItem() {
        self.dismissKeyboard()
        shareView.completeButton.startAnimation()
        
        guard let itemName = shareView.itemNameTextField.text else { return }
        let originPrice = FormatManager.shared.priceToStr(price: shareView.itemPriceTextField.text ?? "")
        // v3 는 가격이 Decimal 입니다. 입력란은 숫자만 남기므로 소수점은 들어오지 않습니다.
        guard let itemPrice = Decimal(string: originPrice) else { return }
        let selectedFolderId = shareView.selectedFolderId
        
        Task {
            // 화면에 보이는 그림이 아니라 업로드용으로 따로 받아 옵니다.
            let itemImage = await uploadImageData()

            // 통화를 고르는 UI 가 아직 없어 itemCurrency 는 보내지 않습니다. (서버가 KRW 로 저장)
            let itemDTO = RequestItemV3DTO(folderId: selectedFolderId,
                                           photos: itemImage,
                                           itemName: itemName,
                                           itemPrice: itemPrice,
                                           itemURL: self.link,
                                           itemMemo: nil,
                                           itemNotificationType: viewModel.convertNotiTypeToEnum(),
                                           itemNotificationDate: viewModel.convertKoreanShortDateTimeToFullFormat())

            do {
                try await viewModel.addItem(item: itemDTO)
                AnalyticsManager.shared.log(.itemAdded(source: .shareExtension))
                shareView.completeButton.stopAnimation()
                shareView.isUserInteractionEnabled = false
                shareView.completeButton.isEnabled = false

                // complete snackbar
                SnackBar(in: self).show(type: .addItem)
                // quit
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    self?.quitShareView()
                }
            } catch {
                shareView.completeButton.stopAnimation()
                shareView.isUserInteractionEnabled = true
                shareView.completeButton.isEnabled = false
                // 구독이 필요한 폴더(컬렉션 안 폴더)에 담으려 한 경우입니다.
                // 익스텐션에서는 결제 유도 화면을 띄울 수 없어, 서버가 준 사유를 그대로 보여 줍니다.
                if error.httpStatusCode == 403,
                   error.apiError?.code == "MEMBERSHIP_REQUIRED",
                   let message = error.apiError?.message {
                    SnackBar(in: self).show(type: .custom(message))
                } else {
                    SnackBar(in: self).show(type: .errorMessage)
                }
                throw error
            }
        }
        
    }

    /// 서버에 올릴 이미지.
    ///
    /// **화면에 보이는 `itemImage` 를 쓰지 않습니다.** 그건 80pt 상자에 맞춰 줄여
    /// 디코딩하고(`DownsamplingImageProcessor`) 어두운 톤까지 입힌
    /// (`TintImageProcessor`) 것이라, 3x 기기에서 240px 입니다. 게다가
    /// `resizeImageIfNeeded()` 는 긴 변이 720 이하면 그냥 통과시켜서, 그 작은 그림이
    /// 그대로 저장됐습니다. 사진을 직접 고르는 수동등록은 원본을 720 으로 줄여 올리기
    /// 때문에 **같은 상품인데 화질이 눈에 띄게 달랐습니다.**
    ///
    /// 원본 주소가 있으면 거기서 다시 받습니다. 주소가 없거나(링크 미리보기로 받은
    /// 이미지) 내려받기에 실패하면 화면의 그림으로 갈음합니다. 사진이 아예 없는 것보다
    /// 낫습니다.
    private func uploadImageData() async -> [Data]? {
        if let urlString = viewModel.item?.imageUrl,
           let image = await Self.downloadImageForUpload(from: urlString),
           let data = image.resizeImageIfNeeded().jpegData(compressionQuality: 1.0) {
            return [data]
        }

        guard let fallback = shareView.itemImage.image?
            .resizeImageIfNeeded()
            .jpegData(compressionQuality: 1.0) else { return nil }
        return [fallback]
    }

    /// 업로드용으로 이미지를 내려받습니다. 긴 변을 720 으로 맞춰 디코딩합니다.
    ///
    /// **원본 그대로 펼치면 안 됩니다.** 익스텐션은 메모리 한도가 낮아, 3000x4000 짜리
    /// 상품 사진 한 장이 40MB 를 넘기면 프로세스가 그대로 종료됩니다. 받을 때부터
    /// 줄여 디코딩해 그 일을 막습니다. 720 은 수동등록의 `resizeImageIfNeeded()` 와
    /// 같은 기준이라, 두 경로의 결과물이 같아집니다.
    private static func downloadImageForUpload(from urlString: String) async -> UIImage? {
        guard let url = URL(string: urlString) else { return nil }

        // 화면용과 달리 **톤을 입히지 않습니다.** 저장되는 그림에 색이 섞이면 안 됩니다.
        //
        // `scaleFactor` 를 1 로 둬야 720 이 **픽셀**로 해석됩니다. 화면용은 pt 기준이라
        // 기기 배율이 곱해지는데, 여기서 그대로 두면 3x 기기에서만 2160px 이 됩니다.
        var options: KingfisherOptionsInfo = [
            .processor(DownsamplingImageProcessor(size: CGSize(width: 720, height: 720))),
            .scaleFactor(1),
            // 올리고 나면 쓸 일이 없습니다. 디스크에 남겨 봐야 익스텐션 용량만 먹습니다.
            .cacheMemoryOnly,
        ]

        // 화면용과 같은 규칙입니다. 아직 http 로만 주는 쇼핑몰이 있습니다.
        let secureURL = url.upgradedToHTTPS
        if secureURL != nil {
            options.append(.alternativeSources([.network(url)]))
        }

        return await withCheckedContinuation { continuation in
            KingfisherManager.shared.retrieveImage(with: secureURL ?? url,
                                                   options: options) { result in
                continuation.resume(returning: try? result.get().image)
            }
        }
    }

}

// MARK: - Keyboard Event
extension ShareViewController {
    @objc private func keyboardWillShow(notification: NSNotification) {
        if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
            let keyboardHeight = keyboardFrame.height
            UIView.animate(withDuration: 0.3) {
                self.shareView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(-keyboardHeight)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    @objc private func keyboardWillHide(notification: NSNotification) {
        UIView.animate(withDuration: 0.3) {
            self.shareView.snp.updateConstraints { make in
                make.bottom.equalToSuperview()
            }
            self.view.layoutIfNeeded()
        }
    }
}
