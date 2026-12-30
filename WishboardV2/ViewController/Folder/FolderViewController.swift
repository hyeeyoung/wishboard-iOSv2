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
import Core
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

    /// 지금 이름을 고치고 있는 대상.
    ///
    /// **폴더 번호와 컬렉션 번호는 서로 겹칠 수 있어** 번호만 들고 있으면 안 됩니다.
    /// 바텀시트는 이름만 돌려주므로 무엇을 고치는 중인지는 화면이 기억합니다.
    private var renamingTarget: (id: Int, type: FolderEntryType)?
    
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
        
        viewModel.$entries
            .receive(on: DispatchQueue.main)
            .sink { [weak self] entries in
                self?.folderView.refreshControl.endRefreshing()
                self?.folderView.emptyLabel.isHidden = !(entries.isEmpty)
                self?.reloadKeepingScrollPosition()
                
                self?.folderView.toolBar.configureFolderToolBar(delegate: self, with: entries.count)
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
        backgroundDimView.addGestureRecognizer(tapGesture)
    }
    
    /// 어두운 뒷배경을 눌렀을 때. 올라와 있는 시트를 내리고 키보드도 같이 닫습니다.
    @objc private func dismissModal() {
        self.dismissKeyboard()
        self.hideBottomSheet()
        self.hideNewFolderSheet()
    }
    
    private func presentActionSheet(for entry: FolderOrCollection) {
        guard let id = entry.id, let type = entry.type else { return }
        let name = entry.name ?? ""
        let isCollection = (type == .collection)

        // 컬렉션 이름을 고치는 건 유료 기능이라, 구독하지 않은 사람에게는 메뉴에서 뺍니다.
        // 서버도 `PUT /v3/folder/{id}` 를 403 으로 막습니다.
        //
        // **지우는 것은 구독과 무관하게 됩니다.** 서버에 403 이 없습니다. 돈을 안 낸다고
        // 이미 만들어 둔 것을 치우지도 못하게 묶어 두면 안 되기 때문입니다.
        // 최상위 폴더는 유료 기능이 아니라 이름 수정도 그대로 둡니다.
        let canRename = !isCollection || SubscriptionStore.shared.isSubscribed

        let actionSheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        let renameAction = UIAlertAction(title: isCollection ? "컬렉션명 수정" : "폴더명 수정",
                                         style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)
            self?.showRenameSheet(id: id, type: type, name: name)
        }
        let deleteAction = UIAlertAction(title: isCollection ? "컬렉션 삭제" : "폴더 삭제",
                                         style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)
            // 삭제 알럿창. 컬렉션은 안의 폴더까지 함께 지워지므로 문구가 다릅니다.
            let alert = AlertViewController(alertType: isCollection ? .deleteCollection : .deleteFolder)
            alert.buttonHandlers = [
                { _ in
                    // 취소
                }, { _ in
                    self?.viewModel.delete(id: id, type: type)
                }
            ]
            alert.modalTransitionStyle = .crossDissolve
            alert.modalPresentationStyle = .overFullScreen
            self?.present(alert, animated: true, completion: nil)
        }
        let cancelAction = UIAlertAction(title: "취소", style: .cancel, handler: nil)
        
        if canRename {
            actionSheet.addAction(renameAction)
        }
        actionSheet.addAction(deleteAction)
        
        // 컬렉션은 안의 폴더 사진을 모아 보여 주므로 대표 사진을 따로 고르지 않습니다.
        if !isCollection {
            // 고를 이미지가 없는 폴더에서도 메뉴는 노출하고, 화면에서 엠티뷰를 보여 줍니다.
            let changeThumbnailAction = UIAlertAction(title: "대표 사진 변경", style: .default) { [weak self] _ in
                actionSheet.dismiss(animated: true)
                self?.moveToFolderThumbnail(id: id, name: name)
            }
            actionSheet.addAction(changeThumbnailAction)
        }
        
        actionSheet.addAction(cancelAction)
        
        present(actionSheet, animated: true, completion: nil)
    }
    
    /// 폴더 대표 사진 변경 화면으로 이동
    private func moveToFolderThumbnail(id: Int, name: String) {
        let vc = FolderThumbnailViewController(folderId: id, folderTitle: name)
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
        
        // 폴더 탭에서 이 시트는 **이름 수정 전용** 입니다.
        // 새로 만드는 것은 '새 폴더/컬렉션 추가' 시트가 맡습니다.
        bottomSheetView.onActionButtonTap = { [weak self] newName, _ in
            guard let self, let target = self.renamingTarget else { return }

            _Concurrency.Task {
                do {
                    self.bottomSheetView.actionButton.startAnimation()
                    try await self.viewModel.rename(id: target.id, type: target.type, newName: newName)
                    self.dismissKeyboard()
                    self.bottomSheetView.actionButton.stopAnimation()
                    self.hideBottomSheet()
                } catch {
                    self.bottomSheetView.actionButton.stopAnimation()
                    if let moyaError = error as? MoyaError,
                       let response = moyaError.response,
                       response.statusCode == 409 {
                        self.bottomSheetView.displayErrorMessage(
                            target.type == .collection ? "동일 이름의 컬렉션이 있어요!" : "동일 이름의 폴더가 있어요!"
                        )
                    } else {
                        SnackBar.shared.show(type: .errorMessage)
                    }
                }
            }
        }
    }
    
    /// 폴더·컬렉션 이름 수정 바텀시트 노출
    private func showRenameSheet(id: Int, type: FolderEntryType, name: String) {
        renamingTarget = (id: id, type: type)

        DispatchQueue.main.async {
            self.isBottomSheetPresented = true
            self.tabBarController?.tabBar.isHidden = true
            self.bottomSheetView.initView()
            
            if type == .collection {
                self.bottomSheetView.configure(title: "컬렉션명 수정",
                                               name: name,
                                               actionTitle: Button.modify,
                                               placeholder: "컬렉션명을 입력해 주세요.")
            } else {
                self.bottomSheetView.configure(with: FolderListResponse(id: id, folderName: name))
            }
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
        renamingTarget = nil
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

        _Concurrency.Task {
            do {
                self.newFolderSheetView.actionButton.startAnimation()
                try await self.viewModel.addCollection(name: name)
                self.dismissKeyboard()
                self.newFolderSheetView.actionButton.stopAnimation()
                self.hideNewFolderSheet()
            } catch {
                self.newFolderSheetView.actionButton.stopAnimation()
                if let moyaError = error as? MoyaError,
                   let response = moyaError.response,
                   response.statusCode == 409 {
                    self.newFolderSheetView.displayErrorMessage("동일 이름의 컬렉션이 있어요!")
                } else {
                    SnackBar.shared.show(type: .errorMessage)
                }
            }
        }
    }

    @objc func refreshItems() {
        // 보던 위치를 지키기 위해, 처음부터 다시 불러오지 않고
        // 지금까지 불러온 페이지 수만큼 갱신합니다.
        //
        // 전에는 `reset: true` 라 탭이 다시 보일 때마다 목록이 10개로 줄었습니다.
        // 아래까지 스크롤해 폴더를 열었다 돌아오면 **첫 페이지로 튀었습니다.**
        //
        // 아직 한 번도 안 받았다면(앱 실행 직후) 안에서 알아서 첫 조회를 합니다.
        viewModel.reloadLoadedPages()
    }
    
    /// 목록을 다시 그리면서 보고 있던 위치를 지킵니다.
    ///
    /// 폴더가 지워져 목록이 짧아졌다면 남은 길이에 맞춰 내립니다.
    /// 폴더 상세의 `reloadKeepingScrollPosition()` 과 같은 방식입니다.
    private func reloadKeepingScrollPosition() {
        let collectionView = folderView.collectionView
        let offsetY = collectionView.contentOffset.y
        collectionView.reloadData()

        // 맨 위에 있었거나 당겨서 새로고침 중(음수)이면 손대지 않습니다.
        guard offsetY > 0 else { return }

        collectionView.layoutIfNeeded()
        let visibleHeight = collectionView.bounds.height
            - collectionView.adjustedContentInset.top
            - collectionView.adjustedContentInset.bottom
        let maxOffsetY = max(-collectionView.adjustedContentInset.top,
                             collectionView.contentSize.height - visibleHeight)
        collectionView.setContentOffset(CGPoint(x: 0, y: min(offsetY, maxOffsetY)), animated: false)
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
        return viewModel.entries.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        // 프리페치는 목록이 줄어든 뒤에도 옛 인덱스로 셀을 요청할 수 있어, 범위를 벗어나면 빈 셀로 둡니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: FolderCollectionViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? FolderCollectionViewCell,
              viewModel.entries.indices.contains(indexPath.row) else {
            return dequeued
        }

        let entry = viewModel.entries[indexPath.row]
        cell.configure(with: entry)

        // etc 버튼 액션 설정
        cell.etcButtonAction = { [weak self] in
            self?.presentActionSheet(for: entry)
        }

        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.entries.indices.contains(indexPath.item) else { return }
        let entry = viewModel.entries[indexPath.item]
        // 아직 모르는 종류라면 들어갈 화면이 없어 아무 일도 하지 않습니다.
        guard let id = entry.id, let type = entry.type else { return }
        let title = entry.name ?? ""

        switch type {
        case .collection:
            // 컬렉션 안에는 폴더만 들어 있어, 아이템 목록이 아니라 폴더 목록으로 들어갑니다.
            let collectionDetailVC = CollectionDetailViewController(collectionId: id, collectionTitle: title)
            collectionDetailVC.hidesBottomBarWhenPushed = true
            self.navigationController?.pushViewController(collectionDetailVC, animated: true)
        case .folder:
            let folderDetailVC = FolderDetailViewController(folderId: String(id), folderTitle: title)
            folderDetailVC.hidesBottomBarWhenPushed = true
            self.navigationController?.pushViewController(folderDetailVC, animated: true)
        }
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

