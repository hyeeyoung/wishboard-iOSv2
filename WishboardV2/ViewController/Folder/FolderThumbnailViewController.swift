//
//  FolderThumbnailViewController.swift
//  WishboardV2
//
//  Created by gomin on 10/8/26.
//

import Foundation
import UIKit
import SnapKit
import Combine
import Core
import WBNetwork

/// 폴더 > 더보기 > '대표 사진 변경'.
///
/// 폴더에 담긴 아이템 중 이미지가 있는 것만 2열로 보여 주고, 그중 하나를 대표 사진으로 고릅니다.
final class FolderThumbnailViewController: UIViewController, AddToolBarDelegate {

    // MARK: - Views
    private let thumbnailView: FolderThumbnailView

    // MARK: - Properties
    private let viewModel: FolderThumbnailViewModel
    private var cancellables = Set<AnyCancellable>()

    /// 직전에 선택되어 있던 이미지. 선택이 바뀐 셀만 다시 그리기 위해 들고 있습니다.
    private var lastSelectedItemImageId: Int?
    /// 저장 요청이 끝나기 전에 버튼이 다시 눌리는 것을 막습니다.
    private var isSaving = false

    // MARK: - Initializers

    init(folderId: Int, folderTitle: String) {
        self.thumbnailView = FolderThumbnailView(folderTitle: folderTitle)
        self.viewModel = FolderThumbnailViewModel(folderId: folderId)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true

        setupView()
        setupBindings()

        viewModel.fetchImages(reset: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.tabBarController?.tabBar.isHidden = true
    }

    // MARK: - Setup

    private func setupView() {
        view.addSubview(thumbnailView)
        thumbnailView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }

        thumbnailView.toolBar.delegate = self
        thumbnailView.collectionView.delegate = self
        thumbnailView.collectionView.dataSource = self
    }

    private func setupBindings() {
        viewModel.$images
            .receive(on: RunLoop.main)
            .sink { [weak self] images in
                guard let self = self else { return }
                self.thumbnailView.updateEmptyState(isEmpty: images.isEmpty)
                self.updateSaveButtonState()
                self.thumbnailView.collectionView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$selectedItemImageId
            .receive(on: RunLoop.main)
            .sink { [weak self] selectedId in
                guard let self = self else { return }
                self.reloadSelection(from: self.lastSelectedItemImageId, to: selectedId)
                self.lastSelectedItemImageId = selectedId
                self.updateSaveButtonState()
            }
            .store(in: &cancellables)

        // 이미지 조회 동안 로딩뷰 노출
        viewModel.$isInitialLoading
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] isLoading in
                self?.thumbnailView.setLoading(isLoading)
            }
            .store(in: &cancellables)
    }

    /// 한 장을 고르고, 그것이 진입했을 때와 다를 때만 버튼을 활성화합니다.
    private func updateSaveButtonState() {
        thumbnailView.updateSaveButtonState(enabled: viewModel.canSave)
    }

    /// 선택이 바뀐 셀만 다시 그립니다. 전체를 갱신하면 이미지까지 다시 그려집니다.
    private func reloadSelection(from previousId: Int?, to newId: Int?) {
        let collectionView = thumbnailView.collectionView
        let itemCount = collectionView.numberOfItems(inSection: 0)

        let indexes = [previousId, newId]
            .compactMap { $0 }
            .compactMap { id in viewModel.images.firstIndex(where: { $0.itemImageId == id }) }
            .filter { $0 < itemCount }

        let indexPaths = Set(indexes).map { IndexPath(item: $0, section: 0) }
        guard !indexPaths.isEmpty else { return }

        collectionView.reloadItems(at: indexPaths)
    }

    // MARK: - AddToolBarDelegate

    /// 뒤로가기
    func leftItemTap() {
        navigationController?.popViewController(animated: true)
    }

    /// 저장
    ///
    /// 고른 이미지를 대표 사진으로 지정합니다. 해제는 앱에 없는 기능입니다.
    func rightItemTap() {
        guard !isSaving else { return }
        isSaving = true

        _Concurrency.Task {
            do {
                try await viewModel.saveThumbnail()
                isSaving = false
                // 폴더 목록은 되돌아갈 때 다시 조회되어 바뀐 대표 사진이 바로 반영됩니다.
                navigationController?.popViewController(animated: true)
            } catch {
                isSaving = false

                // 컬렉션 안의 폴더는 Plus 전용이라, 구독이 끊긴 뒤 대표 사진을 바꾸려 하면
                // 서버가 403 을 줍니다. 여기까지 오는 건 구독 상태가 어긋난 순간뿐이라
                // 결제 유도 화면까지 띄우지 않고 사유만 알려 줍니다.
                if error.httpStatusCode == 403,
                   error.apiError?.code == "MEMBERSHIP_REQUIRED",
                   let message = error.apiError?.message, !message.isEmpty {
                    SnackBar.shared.show(type: .custom(message))
                } else {
                    SnackBar.shared.show(type: .errorMessage)
                }
            }
        }
    }
}

// MARK: - CollectionView

extension FolderThumbnailViewController: UICollectionViewDelegate, UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel.images.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(
            withReuseIdentifier: FolderThumbnailImageCell.reuseIdentifier,
            for: indexPath
        )
        guard let cell = dequeued as? FolderThumbnailImageCell,
              viewModel.images.indices.contains(indexPath.item) else {
            return dequeued
        }

        let image = viewModel.images[indexPath.item]
        let isSelected = (image.itemImageId != nil && image.itemImageId == viewModel.selectedItemImageId)
        cell.configure(with: image, isSelected: isSelected)

        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item < viewModel.images.count,
              let itemImageId = viewModel.images[indexPath.item].itemImageId else { return }

        // 한 장은 반드시 골라야 하므로, 같은 이미지를 다시 눌러도 해제되지 않습니다.
        viewModel.select(itemImageId: itemImageId)
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        viewModel.loadNextIfNeeded(currentIndex: indexPath.item)
    }
}
