//
//  HomeView.swift
//  WishboardV2
//
//  Created by gomin on 8/17/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Combine
import Core

final class HomeView: UIView, LoadingPresentable {

    // MARK: - Views
    public let collectionView: UICollectionView
    public let eventBannerView = HomeEventBannerView()
    /// 다중 선택 모드에서 툴바/스티키헤더 대신 노출되는 상단바
    public let selectionToolBar = ItemSelectionToolBar().then {
        $0.isHidden = true
    }
    /// 로딩뷰가 덮을 영역. 로고/알림/다중선택이 있는 상단바는 가리지 않습니다.
    let loadingContainerView = UIView().then {
        $0.isUserInteractionEnabled = false
    }
    private let emptyLabel = UILabel().then {
        $0.text = "앗, 아이템이 없어요!\n갖고 싶은 아이템을 등록해 보세요!"
        $0.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        $0.textColor = .gray_200
        $0.numberOfLines = 0
        $0.textAlignment = .center
        $0.isHidden = true
    }

    // MARK: - Properties

    static let toolbarHeight: CGFloat = 52
    static let stickyHeaderHeight: CGFloat = 36
    static let eventBannerHeight: CGFloat = 36

    /// 아이템 섹션 인덱스 (0번 섹션은 툴바 헤더 전용)
    private static let itemSection: Int = 1

    private var viewModel: HomeViewModel?
    private var selectionViewModel: ItemSelectionViewModel?
    private let refreshControl = UIRefreshControl()
    public var refreshAction: (() -> Void)?
    /// 스티키 헤더의 필터 딱지를 탭했을 때. 바텀시트는 화면(VC)에서 띄웁니다.
    public var onTapFilterChip: (() -> Void)?

    /// 헤더에 보여 줄 개수. 필터가 걸려 있으면 그 필터에 해당하는 개수를 보여 줍니다.
    static func displayedTotalCount(totalCount: Int, ownedCount: Int, filter: HomeItemFilter) -> Int {
        switch filter {
        case .all:       return totalCount
        case .ownedOnly: return ownedCount
        case .wishOnly:  return max(0, totalCount - ownedCount)
        }
    }
    private weak var stickyHeader: HomeStickyHeaderView?
    private var isBannerVisible = true
    private var isSelectionMode = false

    /// 드래그 선택 시작 시점의 선택 상태. 손가락을 되돌렸을 때 원래 상태로 복원하기 위해 사용합니다.
    private var dragStartSelection: Set<Int> = []
    private var dragSelectionController: ItemDragSelectionController?

    private var currentColumnType: GridColumnType = {
        GridColumnType(rawValue: UserManager.gridColumnType) ?? .two
    }()

    /// 툴바 델리게이트 - 스크롤 헤더에 전달됩니다
    weak var toolbarDelegate: HomeToolBarDelegate?
    /// 상단바 헤더는 재사용되므로, 개수는 뷰가 들고 있다가 헤더가 만들어질 때마다 다시 반영합니다.
    private weak var toolBarHeader: HomeToolBarHeaderView?
    private var unreadAlarmCount: Int = 0

    // MARK: - Initializers
    override init(frame: CGRect) {
        let initialColumn = GridColumnType(rawValue: UserManager.gridColumnType) ?? .two
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: HomeView.makeLayout(columnType: initialColumn, isBannerVisible: true, isSelectionMode: false))
        collectionView.backgroundColor = .white
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.contentInset.bottom = 90

        super.init(frame: frame)

        currentColumnType = initialColumn
        setupViews()
        setupConstraints()
        setupRefreshControl()
        setupDragSelection()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Layout Factory

    private static func makeLayout(columnType: GridColumnType, isBannerVisible: Bool, isSelectionMode: Bool) -> UICollectionViewCompositionalLayout {
        let col = columnType
        return UICollectionViewCompositionalLayout { sectionIndex, _ in
            if sectionIndex == 0 {
                // Section 0: 툴바(+이벤트 배너) 헤더만 있는 섹션 (스크롤과 함께 사라짐)
                let dummyItem = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(0))
                )
                let dummyGroup = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(0)),
                    subitems: [dummyItem]
                )
                let section = NSCollectionLayoutSection(group: dummyGroup)

                // 다중 선택 모드에서는 로고 툴바와 이벤트 배너를 노출하지 않습니다.
                guard !isSelectionMode else { return section }

                let bannerHeight = isBannerVisible ? HomeView.eventBannerHeight : 0
                let toolbarHeader = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0),
                        heightDimension: .absolute(HomeView.toolbarHeight + bannerHeight)
                    ),
                    elementKind: UICollectionView.elementKindSectionHeader,
                    alignment: .top
                )
                toolbarHeader.pinToVisibleBounds = false
                section.boundarySupplementaryItems = [toolbarHeader]
                return section
            } else {
                // Section 1: 스티키헤더 + 그리드 아이템 (열 수에 따라 동적)
                let screenWidth = UIScreen.main.bounds.width
                let count = col.rawValue

                var cellHeight: CGFloat = 104
                switch col {
                case .one:
                    cellHeight = 104
                case .two:
                    cellHeight = (screenWidth / CGFloat(count)) * 1.5
                case .three:
                    cellHeight = (screenWidth / CGFloat(count)) * 1.88
                }

                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(count)),
                        heightDimension: .absolute(cellHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0),
                        heightDimension: .absolute(cellHeight)
                    ),
                    repeatingSubitem: item,
                    count: count
                )
                let section = NSCollectionLayoutSection(group: group)

                // 스티키헤더는 다중 선택 모드에서도 노출되며, 선택 모드에서는 x버튼 바 바로 아래에 붙습니다.
                let stickyHeader = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0),
                        heightDimension: .absolute(HomeView.stickyHeaderHeight)
                    ),
                    elementKind: UICollectionView.elementKindSectionHeader,
                    alignment: .top
                )
                stickyHeader.pinToVisibleBounds = true
                section.boundarySupplementaryItems = [stickyHeader]
                return section
            }
        }
    }

    // MARK: - Setup
    private func setupViews() {
        addSubview(collectionView)
        addSubview(selectionToolBar)
        addSubview(emptyLabel)
        addSubview(loadingContainerView)

        collectionView.register(
            WishItemCollectionViewCell.self,
            forCellWithReuseIdentifier: WishItemCollectionViewCell.reuseIdentifier
        )
        collectionView.register(
            HomeToolBarHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: HomeToolBarHeaderView.reuseIdentifier
        )
        collectionView.register(
            HomeStickyHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: HomeStickyHeaderView.reuseIdentifier
        )
    }

    private func setupConstraints() {
        selectionToolBar.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
            make.height.equalTo(ItemSelectionToolBar.height)
        }
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        emptyLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(HomeView.toolbarHeight / 2)
        }
        loadingContainerView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(loadingContainerTopInset)
            make.horizontalEdges.bottom.equalToSuperview()
        }
    }

    /// 상단바 높이. 상단바는 컬렉션뷰 헤더라 배너/선택 모드에 따라 높이가 달라집니다.
    private var loadingContainerTopInset: CGFloat {
        if isSelectionMode { return ItemSelectionToolBar.height }
        return HomeView.toolbarHeight + (isBannerVisible ? HomeView.eventBannerHeight : 0)
    }

    /// 상단바 높이가 바뀌면 로딩뷰가 덮는 영역도 따라가야 합니다.
    private func updateLoadingContainerTopInset() {
        loadingContainerView.snp.updateConstraints { make in
            make.top.equalToSuperview().offset(loadingContainerTopInset)
        }
    }

    /// 배너를 다시 띄웁니다. 서버에서 새 배너를 받았을 때 씁니다.
    func showEventBanner() {
        guard !isBannerVisible else { return }
        setEventBannerVisible(true)
    }

    func hideEventBanner() {
        guard isBannerVisible || eventBannerView.superview != nil else { return }
        eventBannerView.removeFromSuperview()
        setEventBannerVisible(false)
    }

    /// 배너가 생기고 사라질 때 보던 위치를 지킵니다.
    ///
    /// 배너는 섹션 0 헤더의 높이를 `eventBannerHeight` 만큼 늘렸다 줄입니다.
    /// 여기서 맨 위로 보내면, 홈이 화면에 없는 동안 배너가 바뀌어도 목록이 처음으로 돌아갑니다.
    /// 앱을 백그라운드로 보냈다 오면 SSE 가 끊겼다 붙으면서 배너가 사라졌다 다시 뜨므로,
    /// 아이템 상세에 들어가 있는 사이에 그 일이 일어나면 돌아왔을 때 목록이 맨 위로 튑니다.
    private func setEventBannerVisible(_ isVisible: Bool) {
        isBannerVisible = isVisible
        updateLoadingContainerTopInset()

        let previousOffsetY = collectionView.contentOffset.y
        // 이미 맨 위를 보고 있었다면 그대로 맨 위에 둡니다. 보정하면 배너를 지나쳐 내려갑니다.
        let wasAtTop = previousOffsetY <= -collectionView.adjustedContentInset.top + 0.5

        collectionView.setCollectionViewLayout(
            HomeView.makeLayout(
                columnType: currentColumnType,
                isBannerVisible: isVisible,
                isSelectionMode: isSelectionMode
            ),
            animated: false
        )

        collectionView.reloadData()
        collectionView.layoutIfNeeded()

        let minOffsetY = -collectionView.adjustedContentInset.top
        guard !wasAtTop else {
            collectionView.setContentOffset(CGPoint(x: 0, y: minOffsetY), animated: false)
            return
        }

        // 늘거나 준 헤더 높이만큼만 옮겨, 보고 있던 아이템이 제자리에 남게 합니다.
        let delta = isVisible ? HomeView.eventBannerHeight : -HomeView.eventBannerHeight
        let visibleHeight = collectionView.bounds.height
            - collectionView.adjustedContentInset.top
            - collectionView.adjustedContentInset.bottom
        let maxOffsetY = max(minOffsetY, collectionView.contentSize.height - visibleHeight)
        let targetY = min(max(previousOffsetY + delta, minOffsetY), maxOffsetY)

        collectionView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
    }

    private func setupRefreshControl() {
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl
    }

    private func setupDragSelection() {
        let controller = ItemDragSelectionController(collectionView: collectionView, section: HomeView.itemSection)
        controller.delegate = self
        dragSelectionController = controller
    }

    @objc private func handleRefresh() {
        self.refreshAction?()
    }

    // MARK: - Public Methods
    func configure(with viewModel: HomeViewModel, selectionViewModel: ItemSelectionViewModel) {
        self.viewModel = viewModel
        self.selectionViewModel = selectionViewModel

        viewModel.$displayedItems
            .receive(on: RunLoop.main)
            .sink { [weak self] items in
                guard let self = self else { return }
                self.refreshControl.endRefreshing()
                self.emptyLabel.isHidden = !(items.isEmpty)
                // 전체 선택 상태라면 페이징으로 새로 불러온 아이템도 선택 상태로 유지합니다.
                selectionViewModel.applySelectAllIfNeeded(itemIds: items.compactMap { $0.id })
                self.collectionView.reloadData()
            }
            .store(in: &cancellables)

        selectionViewModel.$selectedItemIds
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateSelectionAppearance()
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(viewModel.$totalCount, viewModel.$ownedCount, viewModel.$filter)
            .receive(on: RunLoop.main)
            .sink { [weak self] totalCount, ownedCount, filter in
                self?.stickyHeader?.configure(
                    totalCount: HomeView.displayedTotalCount(totalCount: totalCount,
                                                             ownedCount: ownedCount,
                                                             filter: filter),
                    filter: filter
                )
            }
            .store(in: &cancellables)

        collectionView.dataSource = self
    }

    /// 다중 선택 모드 진입/종료에 따라 상단바와 레이아웃을 전환합니다.
    func setSelectionMode(_ isSelectionMode: Bool) {
        guard self.isSelectionMode != isSelectionMode else { return }
        self.isSelectionMode = isSelectionMode

        selectionToolBar.isHidden = !isSelectionMode
        dragSelectionController?.isEnabled = isSelectionMode
        updateLoadingContainerTopInset()

        collectionView.refreshControl = isSelectionMode ? nil : refreshControl
        collectionView.snp.remakeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(isSelectionMode ? selectionToolBar.snp.bottom : self.snp.top)
        }

        collectionView.setCollectionViewLayout(
            HomeView.makeLayout(
                columnType: currentColumnType,
                isBannerVisible: isBannerVisible,
                isSelectionMode: isSelectionMode
            ),
            animated: false
        )
        collectionView.layoutIfNeeded()
        collectionView.setContentOffset(CGPoint(x: 0, y: 0), animated: false)
        collectionView.reloadData()
    }

    /// 현재 화면에 노출 중인 아이템 id 목록
    /// 읽지 않은 알림 개수를 상단바 뱃지에 반영합니다.
    ///
    /// 개수를 가져오는 쪽(실시간 수신)은 아직 연결되어 있지 않아, 지금은 이 메서드가 유일한 진입점입니다.
    func updateAlarmBadge(count: Int) {
        unreadAlarmCount = count
        toolBarHeader?.toolBar.updateAlarmBadge(count: count)
    }

    func displayedItemIds() -> [Int] {
        viewModel?.displayedItems.compactMap { $0.id } ?? []
    }

    // MARK: - Private Methods

    private func itemId(at indexPath: IndexPath) -> Int? {
        guard indexPath.section == HomeView.itemSection,
              let items = viewModel?.displayedItems,
              items.indices.contains(indexPath.row) else { return nil }
        return items[indexPath.row].id
    }

    /// 선택 상태가 바뀔 때마다 전체를 다시 그리지 않고, 보이는 셀만 갱신합니다.
    private func updateSelectionAppearance() {
        for cell in collectionView.visibleCells {
            guard let indexPath = collectionView.indexPath(for: cell) else { continue }
            applySelectionAppearance(to: cell, at: indexPath)
        }
    }

    /// 셀 하나의 선택 표시를 현재 상태에 맞춰 갱신합니다.
    ///
    /// 컬렉션뷰가 미리 만들어 둔(프리페치) 셀은 화면 밖에 있어 `visibleCells` 에 잡히지 않습니다.
    /// 그래서 그 사이에 선택이 바뀌면 갱신에서 빠지고, 스크롤해서 나타날 때는 이미 만들어진 셀이라
    /// `cellForItemAt` 도 다시 불리지 않아 예전 상태 그대로 보입니다.
    /// 화면에 나타나기 직전(`willDisplay`)에도 이 메서드를 호출해 상태를 맞춰야 합니다.
    func applySelectionAppearance(to cell: UICollectionViewCell, at indexPath: IndexPath) {
        guard let itemCell = cell as? WishItemCollectionViewCell else { return }

        var isItemSelected = false
        if let id = itemId(at: indexPath) {
            isItemSelected = selectionViewModel?.isSelected(id) ?? false
        }
        itemCell.configureSelection(isSelectionMode: isSelectionMode, isSelected: isItemSelected)
    }

    private var cancellables = Set<AnyCancellable>()
}

extension HomeView: UICollectionViewDataSource, UICollectionViewDelegate {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 2
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return section == HomeView.itemSection ? (viewModel?.displayedItems.count ?? 0) : 0
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {

        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(
            withReuseIdentifier: WishItemCollectionViewCell.reuseIdentifier,
            for: indexPath
        )
        guard indexPath.section == HomeView.itemSection,
              let cell = dequeued as? WishItemCollectionViewCell else {
            return dequeued
        }

        guard let items = viewModel?.displayedItems,
              items.indices.contains(indexPath.row) else {
            return cell
        }

        let item = items[indexPath.row]
        cell.configure(with: item, columnType: currentColumnType)

        applySelectionAppearance(to: cell, at: indexPath)

        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        guard kind == UICollectionView.elementKindSectionHeader else {
            return UICollectionReusableView()
        }

        if indexPath.section == 0 {
            guard let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: HomeToolBarHeaderView.reuseIdentifier,
                for: indexPath
            ) as? HomeToolBarHeaderView else {
                return UICollectionReusableView()
            }
            header.toolBar.delegate = toolbarDelegate
            header.configure(
                banner: isBannerVisible ? eventBannerView : nil,
                bannerHeight: HomeView.eventBannerHeight
            )
            toolBarHeader = header
            header.toolBar.updateAlarmBadge(count: unreadAlarmCount)
            return header
        } else {
            guard let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: HomeStickyHeaderView.reuseIdentifier,
                for: indexPath
            ) as? HomeStickyHeaderView else {
                return UICollectionReusableView()
            }

            header.delegate = self
            stickyHeader = header

            if let vm = viewModel {
                header.configure(
                    totalCount: HomeView.displayedTotalCount(totalCount: vm.totalCount,
                                                             ownedCount: vm.ownedCount,
                                                             filter: vm.filter),
                    filter: vm.filter
                )
            }
            return header
        }
    }
}

extension HomeView: HomeStickyHeaderDelegate {
    func didTapFilterChip() {
        onTapFilterChip?()
    }

    func didChangeGridColumn(_ column: GridColumnType) {
        currentColumnType = column
        collectionView.setCollectionViewLayout(
            HomeView.makeLayout(columnType: column, isBannerVisible: isBannerVisible, isSelectionMode: isSelectionMode),
            animated: false
        )
        collectionView.layoutIfNeeded()
        collectionView.setContentOffset(
            CGPoint(
                x: 0,
                y: -collectionView.adjustedContentInset.top
            ),
            animated: false
        )
        collectionView.reloadData()
    }
}

// MARK: - ItemDragSelectionControllerDelegate

extension HomeView: ItemDragSelectionControllerDelegate {
    func dragSelectionController(_ controller: ItemDragSelectionController, isItemSelectedAt indexPath: IndexPath) -> Bool {
        guard let id = itemId(at: indexPath) else { return false }
        return selectionViewModel?.isSelected(id) ?? false
    }

    func dragSelectionControllerDidBegin(_ controller: ItemDragSelectionController) {
        dragStartSelection = selectionViewModel?.selectedItemIds ?? []
    }

    func dragSelectionController(_ controller: ItemDragSelectionController, didDragOver indexPaths: [IndexPath], isSelected: Bool) {
        let draggedIds = Set(indexPaths.compactMap { itemId(at: $0) })
        var updated = dragStartSelection
        if isSelected {
            updated.formUnion(draggedIds)
        } else {
            updated.subtract(draggedIds)
        }
        selectionViewModel?.updateSelection(updated)
    }

    func dragSelectionControllerDidEnd(_ controller: ItemDragSelectionController) {
        dragStartSelection = []
    }
}
