//
//  FolderViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import UIKit
import Combine
import WBNetwork
import Moya
import ApplicationLibrary

final class FolderViewController: UIViewController, ItemDetailDelegate {
    private let folderView = FolderView()
    private let viewModel = FolderViewModel()
    private let bottomSheetView = FolderBottomSheet()
    /// 우측 상단 '+' 로 띄우는 '새 폴더/컬렉션 추가' 시트.
    ///
    /// 폴더명 수정에 쓰는 `bottomSheetView` 와는 별개의 뷰입니다. 둘이 동시에
    /// 뜨는 일은 없지만 각자 자기 자리에서 올라오고 내려갑니다.
    private let newFolderSheetView = NewFolderOrCollectionBottomSheet()
    private let backgroundDimView = UIView()
    private var cancellables = Set<AnyCancellable>()

    /// 바텀시트가 올라와 있는지.
    ///
    /// 뷰의 `isHidden` 으로 판단하면 안 됩니다. 시트는 처음엔 화면 밖에 내려가 있을 뿐
    /// `isHidden` 이 false 라, 앱을 켜자마자 하단바가 숨겨져 버립니다.
    private var isBottomSheetPresented = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true
        
        setupNotifications()
        setUpFolderView()
        setupBackgroundDimView()
        setupBottomSheet()
        setupNewFolderSheet()
        addActions()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        self.refreshItems()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 시트를 띄워 둔 채로 돌아오는 길이 있습니다. 컬렉션을 고르고 '추가' 를 눌러
        // 결제 유도 화면으로 갔다가 닫고 오는 경우입니다. 그 화면은 `.fullScreen` 이라
        // 닫히면 여기가 다시 불립니다. 그때 하단바를 되돌리면 시트 아래쪽을 덮습니다.
        self.tabBarController?.tabBar.isHidden = isBottomSheetPresented
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        NotificationCenter.default.removeObserver(self)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Methods
    
    private func setupNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(refreshItems), name: .ItemUpdated, object: nil)
    }
    
    private func setUpFolderView() {
        self.view.addSubview(folderView)
        folderView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
        }
        
        folderView.collectionView.delegate = self
        folderView.collectionView.dataSource = self
        
        viewModel.$folders
            .receive(on: DispatchQueue.main)
            .sink { [weak self] folders in
                self?.folderView.refreshControl.endRefreshing()
                self?.folderView.emptyLabel.isHidden = !(folders.isEmpty)
                self?.folderView.collectionView.reloadData()
                
                self?.folderView.toolBar.configureFolderToolBar(delegate: self, with: folders.count)
            }
            .store(in: &cancellables)

        // 폴더 리스트 조회 동안 로딩뷰 노출
        viewModel.$isInitialLoading
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                self?.folderView.setLoading(isLoading)
            }
            .store(in: &cancellables)
    }
    
    private func addActions() {
        // 키보드 닫기 처리: 바텀 시트의 어디든 탭하면 키보드를 내림
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        self.backgroundDimView.addGestureRecognizer(tapGesture)
        
        // 당겨서 새로고침은 자체 인디케이터가 있어, 로딩뷰를 띄우지 않는 경로로 조회합니다.
        self.folderView.refreshAction = { [weak self] in
            self?.viewModel.refresh()
        }
    }
    
    private func setupBackgroundDimView() {
        backgroundDimView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        backgroundDimView.alpha = 0.0 // 초기에는 투명하게 설정
        backgroundDimView.isUserInteractionEnabled = true
        view.insertSubview(backgroundDimView, belowSubview: bottomSheetView)
        view.addSubview(backgroundDimView)
        view.bringSubviewToFront(backgroundDimView)
        
        backgroundDimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissModal))
        tapGesture.delegate = self
        backgroundDimView.addGestureRecognizer(tapGesture)
    }
    
    @objc private func dismissModal() {
        self.hideBottomSheet()
        self.hideNewFolderSheet()
    }
    
    private func presentActionSheet(for folder: FolderListResponse) {
        let actionSheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        
        let renameAction = UIAlertAction(title: "폴더명 수정", style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)
            self?.showBottomSheet(for: folder)
        }
        let deleteAction = UIAlertAction(title: "폴더 삭제", style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)
            // 폴더 삭제 알럿창
            let alert = AlertViewController(alertType: .deleteFolder)
            alert.buttonHandlers = [
                { _ in
                    print("폴더 삭제 취소")
                }, { _ in
                    print("폴더 삭제")
                    guard let folderId = folder.id else {return}
                    self?.viewModel.deleteFolder(id: folderId)
                }
            ]
            alert.modalTransitionStyle = .crossDissolve
            alert.modalPresentationStyle = .overFullScreen
            self?.present(alert, animated: true, completion: nil)
        }
        let cancelAction = UIAlertAction(title: "취소", style: .cancel, handler: nil)
        
        actionSheet.addAction(renameAction)
        actionSheet.addAction(deleteAction)
        
        // 고를 이미지가 없는 폴더에서도 메뉴는 노출하고, 화면에서 엠티뷰를 보여 줍니다.
        let changeThumbnailAction = UIAlertAction(title: "대표 사진 변경", style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)
            self?.moveToFolderThumbnail(for: folder)
        }
        actionSheet.addAction(changeThumbnailAction)
        
        actionSheet.addAction(cancelAction)
        
        present(actionSheet, animated: true, completion: nil)
    }
    
    /// 폴더 대표 사진 변경 화면으로 이동
    private func moveToFolderThumbnail(for folder: FolderListResponse) {
        guard let folderId = folder.id else { return }
        
        let vc = FolderThumbnailViewController(folderId: folderId,
                                               folderTitle: folder.folderName ?? "")
        vc.hidesBottomBarWhenPushed = true
        self.navigationController?.pushViewController(vc, animated: true)
    }
    
    private func setupBottomSheet() {
        view.addSubview(bottomSheetView)
        
        bottomSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(view.frame.height * 0.4)
        }
        
        bottomSheetView.onClose = { [weak self] in
            self?.dismissKeyboard()
            self?.hideBottomSheet()
        }
        
        bottomSheetView.onActionButtonTap = { [weak self] folderName, folder in
            if let folder = folder, let id = folder.id {
                // 폴더 이름 수정
                _Concurrency.Task {
                    do {
                        self?.bottomSheetView.actionButton.startAnimation()
                        try await self?.viewModel.renameFolder(id: id, newName: folderName)
                        self?.dismissKeyboard()
                        self?.bottomSheetView.actionButton.stopAnimation()
                        self?.hideBottomSheet()
                    } catch {
                        if let moyaError = error as? MoyaError, let response = moyaError.response {
                            if response.statusCode == 409 {
                                self?.bottomSheetView.actionButton.stopAnimation()
                                self?.bottomSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                            } else {
                                self?.bottomSheetView.actionButton.stopAnimation()
                                SnackBar.shared.show(type: .errorMessage)
                            }
                        } else {
                            self?.bottomSheetView.actionButton.stopAnimation()
                            SnackBar.shared.show(type: .errorMessage)
                        }
                    }
                }
            } else {
                // 새 폴더 추가
                _Concurrency.Task {
                    do {
                        self?.bottomSheetView.actionButton.startAnimation()
                        try await self?.viewModel.addFolder(name: folderName)
                        AnalyticsManager.shared.log(.folderCreated)
                        self?.dismissKeyboard()
                        self?.bottomSheetView.actionButton.stopAnimation()
                        self?.hideBottomSheet()
                    } catch {
                        if let moyaError = error as? MoyaError, let response = moyaError.response {
                            if response.statusCode == 409 {
                                self?.bottomSheetView.actionButton.stopAnimation()
                                self?.bottomSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                            } else {
                                self?.bottomSheetView.actionButton.stopAnimation()
                                SnackBar.shared.show(type: .errorMessage)
                            }
                        } else {
                            self?.bottomSheetView.actionButton.stopAnimation()
                            SnackBar.shared.show(type: .errorMessage)
                        }
                    }
                }
            }
        }
    }
    
    /// 폴더 관련 바텀시트 노출
    /// - Parameter folder: 폴더 정보 - nil이라면 '새 폴더 추가' / nil이 아니라면 '폴더명 수정'
    private func showBottomSheet(for folder: FolderListResponse? = nil) {
        DispatchQueue.main.async {
            self.isBottomSheetPresented = true
            self.tabBarController?.tabBar.isHidden = true
            self.bottomSheetView.initView()
            
            self.bottomSheetView.configure(with: folder)
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 1.0
                self.bottomSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview()
                }
                self.view.layoutIfNeeded()
            }
        }
    }
    
    private func hideBottomSheet() {
        DispatchQueue.main.async {
            self.isBottomSheetPresented = false
            self.tabBarController?.tabBar.isHidden = false
            self.bottomSheetView.resetView()
            
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.bottomSheetView.snp.updateConstraints { make in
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
            make.height.equalTo(NewFolderOrCollectionBottomSheet.sheetHeight)
            make.bottom.equalToSuperview().offset(NewFolderOrCollectionBottomSheet.sheetHeight)
        }

        newFolderSheetView.onClose = { [weak self] in
            self?.dismissKeyboard()
            self?.hideNewFolderSheet()
        }

        newFolderSheetView.onGuideTapped = { [weak self] in
            self?.dismissKeyboard()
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
        DispatchQueue.main.async {
            self.isBottomSheetPresented = true
            self.tabBarController?.tabBar.isHidden = true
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
            self.isBottomSheetPresented = false
            self.tabBarController?.tabBar.isHidden = false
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

    /// 새 시트에서 '폴더' 를 골라 추가. 폴더는 기존 API 를 그대로 씁니다.
    private func addFolderFromNewSheet(name: String) {
        _Concurrency.Task {
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addFolder(name: name)
                AnalyticsManager.shared.log(.folderCreated)
                self.dismissKeyboard()
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if let moyaError = error as? MoyaError,
                   let response = moyaError.response,
                   response.statusCode == 409 {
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
            dismissKeyboard()
            present(PaywallViewController.makePresentable(entryPoint: .collection), animated: true)
            return
        }

        // TODO: 컬렉션 생성 API 가 아직 없습니다. (#222)
        // 나오면 폴더와 같은 모양으로 붙이면 됩니다.
        //   - 성공    -> 목록 새로고침 후 시트 닫기
        //   - 409     -> "동일 이름의 컬렉션이 있어요!" 를 시트 안에 표시
        //   - 그 외   -> 공통 에러 스낵바
        // 그때까지는 구독 중인 사람이 눌러도 만들어지지 않습니다.
        SnackBar.shared.show(type: .errorMessage)
    }

    @objc func refreshItems() {
        viewModel.fetchFolders(reset: true)
    }
    
    func scrollToTop() {
        if folderView.collectionView.numberOfSections > 0, folderView.collectionView.numberOfItems(inSection: 0) > 0 {
            folderView.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
        }
    }
    
    // MARK: - Actions
    @objc private func dismissKeyboard() {
        self.view.endEditing(true)
    }
}

extension FolderViewController: UICollectionViewDelegate, UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel.folders.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        // 프리페치는 목록이 줄어든 뒤에도 옛 인덱스로 셀을 요청할 수 있어, 범위를 벗어나면 빈 셀로 둡니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: FolderCollectionViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? FolderCollectionViewCell,
              viewModel.folders.indices.contains(indexPath.row) else {
            return dequeued
        }

        let folder = viewModel.folders[indexPath.row]
        cell.configure(with: folder)

        // etc 버튼 액션 설정
        cell.etcButtonAction = { [weak self] in
            self?.presentActionSheet(for: folder)
        }

        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.folders.indices.contains(indexPath.item) else { return }
        let item = viewModel.folders[indexPath.item]
        guard let folderId = item.id else {return}
        
        let folderTitle = item.folderName ?? ""
        let folderDetailVC = FolderDetailViewController(folderId: String(folderId), folderTitle: folderTitle)
        folderDetailVC.hidesBottomBarWhenPushed = true
        self.navigationController?.pushViewController(folderDetailVC, animated: true)
    }
    
    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        viewModel.loadNextIfNeeded(currentIndex: indexPath.item)
    }
}

extension FolderViewController: FolderToolBarDelegate {
    /// 폴더 추가
    ///
    /// 폴더와 컬렉션 중 무엇을 만들지 고르는 시트를 띄웁니다. 구독 여부와 상관없이
    /// 누구에게나 똑같이 보여 주고, 컬렉션을 고르고 '추가' 를 눌렀을 때 갈라집니다.
    func addFolderNaviItemTap() {
        showNewFolderSheet()
    }
    
    /// 폴더 재정렬
    func reorderFolderNaviItemTap() {
        
        let vc = FolderReorderViewController()
        vc.modalPresentationStyle = .fullScreen
        // 폴더 순서 재정렬
        vc.saveAction = {
            SnackBar.shared.show(type: .reorderFolder)
        }
        present(vc, animated: true)
    }
}

extension FolderViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        self.hideBottomSheet()
        return true // 무조건 받도록
    }
}
