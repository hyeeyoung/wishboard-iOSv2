//
//  CollectionDetailViewController.swift
//  WishboardV2
//
//  컬렉션 상세 화면. 컬렉션 안의 폴더 목록을 보여 줍니다. (#222)
//
//  Created by gomin on 12/27/26.
//

import Foundation
import UIKit
import SnapKit
import Combine
import Core
import WBNetwork
import Moya
import ApplicationLibrary

final class CollectionDetailViewController: UIViewController, ToolBarDelegate {

    private let collectionDetailView: CollectionDetailView
    private let viewModel: CollectionDetailViewModel
    /// 폴더만 추가하는 기존 바텀시트. 컬렉션 상세에서는 폴더밖에 만들 수 없습니다.
    private let bottomSheetView = FolderBottomSheet()
    private let backgroundDimView = UIView()

    private var cancellables = Set<AnyCancellable>()

    /// 지금 이름을 고치고 있는 폴더. nil 이면 새 폴더를 만드는 중입니다.
    private var renamingFolderId: Int?

    init(collectionId: Int, collectionTitle: String) {
        collectionDetailView = CollectionDetailView(collectionTitle: collectionTitle)
        viewModel = CollectionDetailViewModel(collectionId: collectionId, collectionName: collectionTitle)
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

        view.addSubview(collectionDetailView)
        collectionDetailView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }

        collectionDetailView.toolBar.delegate = self
        collectionDetailView.collectionView.delegate = self
        collectionDetailView.collectionView.dataSource = self

        collectionDetailView.refreshAction = { [weak self] in
            self?.viewModel.refresh()
        }
        collectionDetailView.emptyAddButton.addTarget(self,
                                                      action: #selector(emptyAddButtonTapped),
                                                      for: .touchUpInside)

        setupBackgroundDimView()
        setupBottomSheet()
        setupBindings()

        viewModel.fetchFolders(reset: true)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // 최초 진입은 viewDidLoad에서 이미 조회했습니다.
        // 폴더 상세 등에 다녀와 다시 보이게 된 경우에만 목록을 갱신합니다.
        guard hasAppearedOnce else {
            hasAppearedOnce = true
            return
        }
        viewModel.fetchFolders(reset: true)
    }

    // MARK: - Setup

    private func setupBindings() {
        viewModel.$folders
            .receive(on: DispatchQueue.main)
            .sink { [weak self] folders in
                self?.collectionDetailView.refreshControl.endRefreshing()
                self?.collectionDetailView.setEmpty(folders.isEmpty)
                self?.collectionDetailView.collectionView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$collectionName
            .receive(on: DispatchQueue.main)
            .sink { [weak self] name in
                self?.collectionDetailView.updateTitle(name)
            }
            .store(in: &cancellables)

        viewModel.$isInitialLoading
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                self?.collectionDetailView.setLoading(isLoading)
            }
            .store(in: &cancellables)
    }

    private func setupBackgroundDimView() {
        backgroundDimView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        backgroundDimView.alpha = 0.0
        backgroundDimView.isUserInteractionEnabled = true
        view.addSubview(backgroundDimView)

        backgroundDimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        backgroundDimView.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(dismissModal))
        )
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

        bottomSheetView.onActionButtonTap = { [weak self] folderName, _ in
            guard let self else { return }

            _Concurrency.Task {
                do {
                    self.bottomSheetView.actionButton.startAnimation()
                    if let folderId = self.renamingFolderId {
                        try await self.viewModel.renameFolder(id: folderId, newName: folderName)
                    } else {
                        try await self.viewModel.addFolder(name: folderName)
                        AnalyticsManager.shared.log(.folderCreated)
                    }
                    self.dismissKeyboard()
                    self.bottomSheetView.actionButton.stopAnimation()
                    self.hideBottomSheet()
                } catch {
                    self.bottomSheetView.actionButton.stopAnimation()
                    if let moyaError = error as? MoyaError,
                       let response = moyaError.response,
                       response.statusCode == 409 {
                        self.bottomSheetView.displayErrorMessage("동일 이름의 폴더가 있어요!")
                    } else {
                        SnackBar.shared.show(type: .errorMessage)
                    }
                }
            }
        }
    }

    // MARK: - ToolBarDelegate

    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    /// 우측 상단 '+' (폴더 추가)
    func addNaviItemTap() {
        presentAddFolder()
    }

    @objc private func emptyAddButtonTapped() {
        presentAddFolder()
    }

    /// 컬렉션 안에 폴더를 추가합니다.
    ///
    /// 컬렉션 안 폴더는 유료 기능이라, 구독하지 않은 사람은 결제 유도 화면으로 보냅니다.
    /// 엠티뷰의 '폴더 추가하기' 버튼도 같은 길을 탑니다.
    private func presentAddFolder() {
        guard SubscriptionStore.shared.isSubscribed else {
            present(PaywallViewController.makePresentable(entryPoint: .collection), animated: true)
            return
        }
        showBottomSheet(renamingFolderId: nil, name: nil)
    }

    // MARK: - 바텀시트

    private func showBottomSheet(renamingFolderId: Int?, name: String?) {
        self.renamingFolderId = renamingFolderId

        DispatchQueue.main.async {
            self.bottomSheetView.initView()
            self.bottomSheetView.configure(
                with: renamingFolderId.map { FolderListResponse(id: $0, folderName: name) }
            )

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
        renamingFolderId = nil

        DispatchQueue.main.async {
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

    @objc private func dismissModal() {
        dismissKeyboard()
        hideBottomSheet()
    }

    @objc private func dismissKeyboard() {
        self.view.endEditing(true)
    }

    // MARK: - 폴더 더보기

    /// 컬렉션 안 폴더의 더보기 메뉴.
    ///
    /// **구독이 끝나면 '폴더 삭제' 하나만** 남깁니다. 컬렉션 안 폴더는 유료 기능이라
    /// 이름을 고치거나 대표 사진을 바꾸는 건 서버가 403 으로 막습니다. 지우는 것만 됩니다.
    /// 폴더 탭의 최상위 폴더는 구독과 상관없이 그대로입니다.
    private func presentActionSheet(for folder: FolderListResponse) {
        guard let folderId = folder.id else { return }
        let folderName = folder.folderName ?? ""
        let isSubscribed = SubscriptionStore.shared.isSubscribed

        let actionSheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        if isSubscribed {
            let renameAction = UIAlertAction(title: "폴더명 수정", style: .default) { [weak self] _ in
                actionSheet.dismiss(animated: true)
                self?.showBottomSheet(renamingFolderId: folderId, name: folderName)
            }
            actionSheet.addAction(renameAction)
        }

        let deleteAction = UIAlertAction(title: "폴더 삭제", style: .default) { [weak self] _ in
            actionSheet.dismiss(animated: true)

            let alert = AlertViewController(alertType: .deleteFolder)
            alert.buttonHandlers = [
                { _ in
                    // 취소
                }, { _ in
                    self?.viewModel.deleteFolder(id: folderId)
                }
            ]
            alert.modalTransitionStyle = .crossDissolve
            alert.modalPresentationStyle = .overFullScreen
            self?.present(alert, animated: true, completion: nil)
        }
        actionSheet.addAction(deleteAction)

        if isSubscribed {
            // 고를 이미지가 없는 폴더에서도 메뉴는 노출하고, 화면에서 엠티뷰를 보여 줍니다.
            let changeThumbnailAction = UIAlertAction(title: "대표 사진 변경", style: .default) { [weak self] _ in
                actionSheet.dismiss(animated: true)

                let vc = FolderThumbnailViewController(folderId: folderId, folderTitle: folderName)
                self?.navigationController?.pushViewController(vc, animated: true)
            }
            actionSheet.addAction(changeThumbnailAction)
        }

        actionSheet.addAction(UIAlertAction(title: "취소", style: .cancel, handler: nil))

        present(actionSheet, animated: true, completion: nil)
    }
}

// MARK: - UICollectionView

extension CollectionDetailViewController: UICollectionViewDelegate, UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel.folders.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(
            withReuseIdentifier: FolderCollectionViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? FolderCollectionViewCell,
              viewModel.folders.indices.contains(indexPath.row) else {
            return dequeued
        }

        let folder = viewModel.folders[indexPath.row]
        cell.configure(with: folder)

        cell.etcButtonAction = { [weak self] in
            self?.presentActionSheet(for: folder)
        }

        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.folders.indices.contains(indexPath.item) else { return }
        let folder = viewModel.folders[indexPath.item]
        guard let folderId = folder.id else { return }

        // 컬렉션에서 들어온 폴더 상세는 큰 제목 위에 컬렉션 이름을 함께 보여 줍니다.
        let vc = FolderDetailViewController(folderId: String(folderId),
                                            folderTitle: folder.folderName ?? "",
                                            collectionTitle: viewModel.collectionName)
        self.navigationController?.pushViewController(vc, animated: true)
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        viewModel.loadNextIfNeeded(currentIndex: indexPath.item)
    }
}
