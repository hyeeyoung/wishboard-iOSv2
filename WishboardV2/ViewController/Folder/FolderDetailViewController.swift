//
//  FolderDetailViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/25/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Combine
import Core
import WBNetwork
import ApplicationLibrary

final class FolderDetailViewController: UIViewController, ToolBarDelegate {

    private let folderView: FolderDetailView
    private let viewModel: FolderDetailViewModel
    private let selectionViewModel = ItemSelectionViewModel()
    private let folderTitle: String

    /// 다중 선택 모드에서 노출되는 하단바
    private let selectionBottomBar = ItemSelectionBottomBar().then {
        $0.isHidden = true
    }

    private var cancellables = Set<AnyCancellable>()

    /// - Parameter collectionTitle: 컬렉션 상세에서 폴더를 눌러 들어온 경우의 상위 컬렉션 이름.
    ///   폴더 탭에서 바로 들어온 경우에는 nil 이고, 그때는 큰 제목 위에 아무것도 얹지 않습니다. (#222)
    init(folderId: String, folderTitle: String, collectionTitle: String? = nil) {
        folderView = FolderDetailView(folderTitle: folderTitle, collectionTitle: collectionTitle)
        viewModel = FolderDetailViewModel(folderId: folderId)
        self.folderTitle = folderTitle
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 첫 노출인지 여부. 최초 진입 시 viewDidLoad와 조회가 겹치지 않도록 구분합니다.
    private var hasAppearedOnce = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true

        self.view.addSubview(folderView)
        folderView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }

        setupSelectionBottomBar()

        folderView.configure(with: viewModel, selectionViewModel: selectionViewModel)
        folderView.collectionView.delegate = self
        folderView.toolbar.delegate = self
        folderView.selectionToolBar.delegate = self
        selectionBottomBar.delegate = self
        viewModel.fetchItems(reset: true)

        // 당겨서 새로고침은 자체 인디케이터가 있어, 로딩뷰를 띄우지 않는 경로로 조회합니다.
        // 가려진 총 가격을 탭하면 결제 유도 화면으로 보냅니다.
        folderView.lockedTotalPriceTapAction = { [weak self] in
            guard let self else { return }
            self.present(PaywallViewController.makePresentable(entryPoint: .folderTotalPrice),
                         animated: true)
        }

        folderView.refreshAction = { [weak self] in
            self?.viewModel.refresh()
        }

        setupBindings()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // 최초 진입은 viewDidLoad에서 이미 조회했습니다.
        // 아이템 상세 등에 다녀와 다시 보이게 된 경우에만 목록을 갱신합니다.
        guard hasAppearedOnce else {
            hasAppearedOnce = true
            return
        }
        // 보던 위치를 지키기 위해, 처음부터 다시 불러오지 않고
        // 지금까지 불러온 페이지 수만큼 갱신합니다.
        viewModel.reloadLoadedPages()
    }

    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    func itemSelectNaviItemTap() {
        enterSelectionMode()
    }

    func refreshItems() {
        viewModel.fetchItems(reset: true)
    }

    // MARK: - Setup

    private func setupSelectionBottomBar() {
        view.addSubview(selectionBottomBar)
        selectionBottomBar.snp.makeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(self.view.safeAreaLayoutGuide.snp.bottom).offset(-ItemSelectionBottomBar.height)
        }
    }

    private func setupBindings() {
        // '전체 선택' 상태는 선택 개수가 그대로여도 바뀔 수 있어 함께 관찰합니다.
        Publishers.CombineLatest(selectionViewModel.$selectedItemIds, selectionViewModel.$isSelectAllOn)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.updateSelectionBottomBar()
            }
            .store(in: &cancellables)

        viewModel.$displayedItems
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateSelectionBottomBar()
            }
            .store(in: &cancellables)

        // 폴더 아이템 리스트 조회 동안 로딩뷰 노출
        viewModel.$isInitialLoading
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] isLoading in
                self?.folderView.setLoading(isLoading)
            }
            .store(in: &cancellables)
    }
}

// MARK: - 아이템 다중 선택

extension FolderDetailViewController {

    private func enterSelectionMode() {
        selectionViewModel.enterSelectionMode()
        folderView.setSelectionMode(true)
        selectionBottomBar.isHidden = false
        updateSelectionBottomBar()
    }

    private func exitSelectionMode() {
        selectionViewModel.exitSelectionMode()
        folderView.setSelectionMode(false)
        selectionBottomBar.isHidden = true
    }

    private func updateSelectionBottomBar() {
        guard selectionViewModel.isSelectionMode else { return }
        selectionBottomBar.configure(
            selectedCount: deletionTargetCount,
            totalCount: viewModel.totalCount
        )
        // 메뉴에 들어갈 개수가 선택에 따라 달라지므로 매번 다시 만듭니다.
        selectionBottomBar.setMoreMenu(makeMoreMenu())
    }

    /// '더 보기' 메뉴
    private func makeMoreMenu() -> UIMenu {
        let removeFromFolder = ItemSelectionFlow.makeRemoveFromFolderAction { [weak self] in
            self?.presentRemoveFromFolderAlert()
        }

        let delete = ItemSelectionFlow.makeDeleteAction { [weak self] in
            self?.presentDeleteAlert()
        }

        return UIMenu(title: "", children: [removeFromFolder, delete])
    }

    /// 실제로 삭제될 아이템 개수.
    /// 폴더 상세의 전체 개수는 '소장템 제외' 필터가 이미 반영된 값입니다.
    private var deletionTargetCount: Int {
        selectionViewModel.deletionTargetCount(filteredTotalCount: viewModel.totalCount)
    }

    /// 일괄 삭제 요청 생성
    private func makeBulkDeleteRequest() -> BulkDeleteItemsRequest? {
        guard deletionTargetCount > 0 else { return nil }

        // 전체 선택 상태라면 아직 불러오지 않은 아이템도 대상이므로,
        // 화면의 조회 조건(폴더 + 상태 필터)을 그대로 넘기고 개별 해제한 아이템만 제외합니다.
        if selectionViewModel.isSelectAllOn {
            return .all(
                folderId: Int(viewModel.folderId),
                itemStatus: viewModel.isExcludingOwned ? .wish : nil,
                excludeItemIds: Array(selectionViewModel.excludedItemIds)
            )
        }
        return .selected(itemIds: selectionViewModel.selectedItemIds.sorted())
    }

    /// 폴더에서 아이템 제거 요청 생성
    private func makeBulkRemoveFromFolderRequest() -> BulkRemoveItemsFromFolderRequest? {
        guard deletionTargetCount > 0, let folderId = Int(viewModel.folderId) else { return nil }

        // 전체 선택 상태라면 아직 불러오지 않은 아이템도 대상이므로,
        // 화면의 조회 조건(상태 필터)을 그대로 넘기고 개별 해제한 아이템만 제외합니다.
        if selectionViewModel.isSelectAllOn {
            return .all(
                folderId: folderId,
                itemStatus: viewModel.isExcludingOwned ? .wish : nil,
                excludeItemIds: Array(selectionViewModel.excludedItemIds)
            )
        }
        return .selected(folderId: folderId, itemIds: selectionViewModel.selectedItemIds.sorted())
    }

    private func presentRemoveFromFolderAlert() {
        ItemSelectionFlow.presentRemoveFromFolderAlert(
            on: self,
            selectedCount: deletionTargetCount
        ) { [weak self] in
            self?.requestRemoveSelectedItemsFromFolder()
        }
    }

    private func presentDeleteAlert() {
        ItemSelectionFlow.presentDeleteAlert(
            on: self,
            selectedCount: deletionTargetCount
        ) { [weak self] in
            self?.requestDeleteSelectedItems()
        }
    }

    /// 선택된 아이템을 폴더에서 제거
    private func requestRemoveSelectedItemsFromFolder() {
        guard let request = makeBulkRemoveFromFolderRequest() else { return }

        folderView.showLoading()

        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.folderView.hideLoading() }

            do {
                try await self.viewModel.removeItemsFromFolder(request: request)

                self.exitSelectionMode()
                self.refreshItems()
                // 홈화면 등 다른 화면의 목록도 갱신되도록 알립니다.
                NotificationCenter.default.post(name: .ItemUpdated, object: nil)
                SnackBar.shared.show(type: .removeItemFromFolder)
            } catch let error as BulkItemsPartialFailureError {
                // 나눠 호출하던 중 실패한 경우. 이미 제거된 아이템은 선택에서 빼고
                // 목록을 갱신해, 남은 선택 그대로 다시 시도할 수 있게 합니다.
                self.selectionViewModel.removeFromSelection(Set(error.processedItemIds))
                self.refreshItems()
                NotificationCenter.default.post(name: .ItemUpdated, object: nil)
            } catch {
                // 실패 토스트는 ErrorPlugin에서 공통 처리합니다.
                // 선택 상태는 그대로 두어 다시 시도할 수 있게 합니다.
            }
        }
    }

    /// 선택된 아이템 삭제
    private func requestDeleteSelectedItems() {
        guard let request = makeBulkDeleteRequest() else { return }

        AnalyticsManager.shared.log(
            .itemsBulkDeleted(source: .folderDetail,
                              scope: request.scope == .all ? .all : .selected,
                              itemCount: deletionTargetCount)
        )

        folderView.showLoading()

        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.folderView.hideLoading() }

            do {
                try await self.viewModel.deleteItems(request: request)

                self.exitSelectionMode()
                self.refreshItems()
                // 홈화면 등 다른 화면의 목록도 갱신되도록 알립니다.
                NotificationCenter.default.post(name: .ItemUpdated, object: nil)
                SnackBar.shared.show(type: .deleteItem)
            } catch let error as BulkDeleteItemsError {
                // 나눠 호출하던 중 실패한 경우. 이미 삭제된 아이템은 선택에서 빼고
                // 목록을 갱신해, 남은 선택 그대로 다시 시도할 수 있게 합니다.
                self.selectionViewModel.removeFromSelection(Set(error.deletedItemIds))
                self.refreshItems()
                // 홈화면 등 다른 화면의 목록도 갱신되도록 알립니다.
                NotificationCenter.default.post(name: .ItemUpdated, object: nil)
            } catch {
                // 실패 토스트는 ErrorPlugin에서 공통 처리합니다.
                // 선택 상태는 그대로 두어 다시 시도할 수 있게 합니다.
            }
        }
    }
}

extension FolderDetailViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.displayedItems.indices.contains(indexPath.row) else { return }
        let item = viewModel.displayedItems[indexPath.row]

        // 다중 선택 모드에서는 셀 전체가 선택 토글 영역이 됩니다.
        if selectionViewModel.isSelectionMode {
            guard let itemIdx = item.id else { return }
            selectionViewModel.toggle(itemIdx)
            return
        }

        if let itemIdx = item.id, canPushDetail {
            let detailViewController = ItemDetailViewController(id: itemIdx)
            navigationController?.pushViewController(detailViewController, animated: true)
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        // 미리 만들어 둔 셀은 선택이 바뀌어도 다시 구성되지 않으므로, 나타나기 직전에 맞춰줍니다.
        folderView.applySelectionAppearance(to: cell, at: indexPath)
        viewModel.loadNextIfNeeded(currentIndex: indexPath.item)
    }

    /// 본문 맨 위의 큰 폴더 제목이 올라가 사라지면 상단바에 제목을 띄웁니다.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        folderView.updateToolbarTitle()
    }
}

extension FolderDetailViewController: ItemSelectionToolBarDelegate {
    func selectionCloseButtonTap() {
        exitSelectionMode()
    }
}

extension FolderDetailViewController: ItemSelectionBottomBarDelegate {
    func selectionBarDidTapSelectAll() {
        selectionViewModel.selectAll(itemIds: folderView.displayedItemIds())
    }

    func selectionBarDidTapDeselectAll() {
        selectionViewModel.clearSelection()
    }

}
