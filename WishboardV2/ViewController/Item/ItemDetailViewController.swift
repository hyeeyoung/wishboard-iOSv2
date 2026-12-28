//
//  ItemDetailViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import UIKit
import SafariServices
import Combine
import Core
import WBNetwork
import ApplicationLibrary

public protocol ItemDetailDelegate {
    func refreshItems()
}

final class ItemDetailViewController: UIViewController {
    
    private let detailView = ItemDetailView()
    private let viewModel = ItemDetailViewModel()
    private var cancellables = Set<AnyCancellable>()
    /// 사파리로 띄운 링크. 첫 로딩에 실패했을 때 어떤 주소였는지 남기려고 들고 있습니다.
    private var openedLinkURLString: String?
    
    private let bottomSheetView = FolderSelectBottomSheet()
    private let backgroundDimView = UIView()
    private let id: Int
    
    public var editAction: ((WishListResponse?) -> Void)?
    public var deleteAction: ((Int) -> Void)?
    public var collectionChangeAction: ((Bool) -> Void)?
    
    init(id: Int) {
        self.id = id
        self.viewModel.itemId = id
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true
        self.tabBarController?.tabBar.isHidden = true
        
        setupDetailView()
        setupBackgroundDimView()
        setupBottomSheet()
        
        // Data
        self.fetchData()
        
        viewModel.$item
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                if let viewModel = self?.viewModel {
                    self?.detailView.configure(with: viewModel)
                }
            }
            .store(in: &cancellables)
    }
    
    private func fetchData() {
        Task {
            // 아이템 상세 조회 동안 로딩뷰 노출 (상단바는 가리지 않습니다)
            self.detailView.showLoading()
            defer { self.detailView.hideLoading() }

            do {
                try await self.viewModel.fetchItemDetail()
            } catch {
                throw error
            }
        }
    }
    
    /// 메모만 수정합니다.
    /// 저장과 동시에 화면에 반영하고, API 응답은 기다리지 않습니다. (낙관적 업데이트)
    private func saveMemo(_ memo: String) {
        AnalyticsManager.shared.log(.itemMemoEdited)

        viewModel.item?.itemMemo = memo
        // 목록 화면의 아이템 정보도 갱신되도록 전달합니다.
        editAction?(viewModel.item)

        Task {
            do {
                try await self.viewModel.updateMemo(memo)
            } catch {
                // 낙관적 업데이트이므로 실패해도 화면은 그대로 두고 사용자에게 알리지 않습니다.
                // 원인 파악용 로그만 남깁니다.
                print("❌ 메모 저장 실패: \(error)")
                return
            }

            // 저장이 끝나면 서버의 version이 올라갑니다.
            // 들고 있는 값이 옛 version이면 이후 아이템 수정 화면에서 충돌(409)이 나므로,
            // 로딩뷰 없이 조용히 최신 상태를 받아 둡니다. 화면은 이미 갱신되어 있어 깜빡이지 않습니다.
            try? await self.viewModel.fetchItemDetail()
            self.editAction?(self.viewModel.item)
        }
    }

    private func setupDetailView() {
        self.view.addSubview(detailView)
        detailView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }
        
        detailView.configure(with: viewModel)
        detailView.toolbar.delegate = self
        
        detailView.linkButtonAction = { [weak self] urlStr in
            guard let url = URL(string: urlStr), ["http", "https"].contains(url.scheme?.lowercased()) else {
//                SnackBar.shared.show(type: .errorMessage)
                // 어떤 주소가 URL 로 만들어지지 않는지 남깁니다.
                AnalyticsManager.shared.log(
                    .itemLinkOpenFailed(url: urlStr, source: .itemDetailInvalidURL)
                )
                return
            }

            // 첫 로딩 실패를 남기려면 띄울 때의 주소를 들고 있어야 합니다.
            self?.openedLinkURLString = urlStr

            let linkView = SFSafariViewController(url: url)
            linkView.delegate = self
            self?.present(linkView, animated: true)
        }
        
        detailView.collectButtonAction = { [weak self] isCollected in
            Task {
                do {
                    // API 호출
                    let status: ItemStatusType = isCollected ? .owned : .wish
                    try await self?.viewModel.updateItemStatus(status: status)
                    // 아이템 정보 reload
                    try await self?.viewModel.fetchItemDetail()
                    // '소장템으로 바꾸기'만 집계 (해제는 제외)
                    if isCollected {
                        AnalyticsManager.shared.log(.itemMarkedAsOwned)
                    }
                    // 스낵바 노출
                    SnackBar.shared.show(type: isCollected ? .collectItem : .removeCollectItem)
                    // Action 전달
                    self?.collectionChangeAction?(isCollected)
                } catch {
                    // 실패하면 원래 상태로 UI 복구
                    self?.detailView.updateCollectButton(isCollected: !isCollected)
                    // error snackbar
                    SnackBar.shared.show(type: .errorMessage)
                    throw error
                }
            }
        }
        

        detailView.imageTapAction = { [weak self] index in
            guard let self = self,
                  let images = self.viewModel.item?.itemImages else { return }
            let urls = images.map { $0.itemImageUrl }
            let imageDetailVC = ImageDetailViewController(imageUrls: urls, initialIndex: index)
            self.present(imageDetailVC, animated: true)
        }
        
        detailView.folderListButtonAction = { [weak self] in
            guard let self = self else { return }
            // 폴더가 지정됐든 아니든 폴더를 고르는 목록을 띄웁니다.
            self.showBottomSheet(for: self.viewModel.folders)
        }

        detailView.memoSaveAction = { [weak self] memo in
            self?.saveMemo(memo)
        }
    }
    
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
        self.dismissKeyboard()
        self.hideBottomSheet()
    }
    
    /// 폴더 시트가 내려가 있을 때의 위치
    private var hiddenSheetOffset: CGFloat {
        view.frame.height * FolderSelectBottomSheet.heightRatio
    }
    
    private func setupBottomSheet() {
        view.addSubview(bottomSheetView)
        
        bottomSheetView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(hiddenSheetOffset)
        }
        
        // 폴더 지정 / 해제
        bottomSheetView.selectAction = { [weak self] folderId, _ in
            guard let self = self else { return }
            self.dismissKeyboard()
            self.hideBottomSheet()
            
            if let folderId = folderId {
                Task {
                    do {
                        try await self.viewModel.modifyItemFolder(folderId: folderId)
                    } catch {
                        // 구독이 필요한 폴더(컬렉션 안 폴더)로 옮기려 한 경우입니다.
                        //
                        // 폴더 목록에서 `hidden=true` 를 걸러 내면 여기까지 올 일이 거의 없습니다.
                        // 그 전까지의 방어막이고, 걸러 낸 뒤에는 구독 상태가 어긋난 순간에만
                        // 닿는 자리라 결제 유도 화면까지 띄우지 않고 사유만 알려 줍니다.
                        guard error.httpStatusCode == 403,
                              error.apiError?.code == "MEMBERSHIP_REQUIRED" else { throw error }
                        if let message = error.apiError?.message, !message.isEmpty {
                            SnackBar.shared.show(type: .custom(message))
                        } else {
                            SnackBar.shared.show(type: .errorMessage)
                        }
                    }
                }
            } else if let currentFolderId = self.viewModel.item?.folderId {
                // 지정되어 있던 폴더를 다시 골라 해제한 경우입니다.
                Task {
                    try await self.viewModel.removeItemFolder(folderId: currentFolderId)
                }
            }
        }
        bottomSheetView.onClose = { [weak self] in
            self?.dismissKeyboard()
            self?.hideBottomSheet()
        }
        
        // fetch FolderList
        self.viewModel.fetchFolders()
    }
    
    /// 폴더 관련 바텀시트 노출
    private func showBottomSheet(for folders: [FolderOrCollectionInfo]) {
        DispatchQueue.main.async {
            self.bottomSheetView.configure(with: folders)
            
            // 이미 지정된 폴더 정보 넘기기
            let folderId = self.viewModel.item?.folderId
            self.bottomSheetView.selectedFolderId = folderId
            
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
            UIView.animate(withDuration: 0.3) {
                self.backgroundDimView.alpha = 0.0
                self.bottomSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(self.hiddenSheetOffset)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    // MARK: - Actions
    @objc private func dismissKeyboard() {
        self.view.endEditing(true)
    }
}

extension ItemDetailViewController: DetailToolBarDelegate {
    func leftNaviItemTap() {
        self.navigationController?.popViewController(animated: true)
    }
    
    /// 아이템 삭제
    func deleteNaviItemTap() {
        // 아이템 삭제 알럿창
        let alert = AlertViewController(alertType: .deleteItem)
        alert.buttonHandlers = [
            { _ in
                print("아이템 삭제 취소")
            }, { _ in
                print("아이템 삭제")
                Task {
                    do {
                        if let id = self.viewModel.item?.id {
                            // delete item
                            try await self.viewModel.deleteItem()
                            AnalyticsManager.shared.log(.itemDeleted)
                            self.deleteAction?(id)
                            
                            // 뒤로가기
                            self.leftNaviItemTap()
                        }
                    } catch {
                        throw error
                    }
                }
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        self.present(alert, animated: true, completion: nil)
    }
    
    /// 아이템 수정
    func modifyNaviItemTap() {
        guard let item = self.viewModel.item else {return}
        let addViewController = AddViewController(type: .modify, item: item)
        addViewController.modalPresentationStyle = .fullScreen
        
        // 새로고침
        addViewController.confirmAction = { [weak self] in
            Task {
                try await self?.viewModel.fetchItemDetail()
                self?.editAction?(self?.viewModel.item)
            }
        }
        
        present(addViewController, animated: true)
    }
}

// MARK: - Keyboard Event
extension ItemDetailViewController {
    @objc private func keyboardWillShow(notification: NSNotification) {
        if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
            let keyboardHeight = keyboardFrame.height
            UIView.animate(withDuration: 0.3) {
                self.bottomSheetView.snp.updateConstraints { make in
                    make.bottom.equalToSuperview().offset(-keyboardHeight)
                }
                self.view.layoutIfNeeded()
            }
        }
    }

    @objc private func keyboardWillHide(notification: NSNotification) {
        UIView.animate(withDuration: 0.3) {
            self.bottomSheetView.snp.updateConstraints { make in
                make.bottom.equalToSuperview()
            }
            self.view.layoutIfNeeded()
        }
    }
}

// MARK: - 링크 열기 실패 기록

extension ItemDetailViewController: SFSafariViewControllerDelegate {

    /// 사파리가 첫 페이지를 못 불러온 경우입니다.
    ///
    /// 첫 로딩만 알려 주므로, 로딩은 됐는데 이후 이동에서 멈추는 경우는 여기 잡히지 않습니다.
    func safariViewController(_ controller: SFSafariViewController,
                              didCompleteInitialLoad didLoadSuccessfully: Bool) {
        guard !didLoadSuccessfully, let urlString = openedLinkURLString else { return }

        AnalyticsManager.shared.log(
            .itemLinkOpenFailed(url: urlString, source: .itemDetailLoadFailed)
        )
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        openedLinkURLString = nil
    }
}
