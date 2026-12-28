//
//  FolderDetailView.swift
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


final class FolderDetailView: UIView, LoadingPresentable {

    // MARK: - Views
    public let toolbar = ToolBar()
    /// 다중 선택 모드에서 툴바/헤더 대신 노출되는 상단바
    public let selectionToolBar = ItemSelectionToolBar().then {
        $0.isHidden = true
    }
    /// 로딩뷰가 덮을 영역. 상단바는 가리지 않습니다.
    let loadingContainerView = UIView().then {
        $0.isUserInteractionEnabled = false
    }
    private var folderTitle: String?
    /// 컬렉션 상세에서 들어온 경우의 상위 컬렉션 이름. 그 외에는 nil 입니다.
    private var collectionTitle: String?
    /// 큰 폴더 제목 위에 얹히는 상위 컬렉션 이름.
    ///
    /// 큰 제목과 같이 스크롤돼 올라가야 하므로 똑같이 컬렉션뷰의 **하위 뷰**로 넣습니다.
    private let breadcrumbLabel = UILabel().then {
        $0.font = TypoStyle.SuitH4.font
        $0.textColor = .gray_200
        $0.numberOfLines = 1
        $0.lineBreakMode = .byTruncatingTail
        $0.isHidden = true
    }
    /// 본문 맨 위에 깔리는 큰 폴더 제목.
    ///
    /// 컬렉션뷰의 **하위 뷰**로 넣습니다. 그래야 내용과 같이 스크롤돼 위로 사라집니다.
    /// 셀이나 섹션 헤더로 만들면 안 됩니다. 이 화면의 섹션 헤더는 상단에 고정되는데
    /// `UICollectionViewFlowLayout` 은 섹션별로 고정을 끌 수 없어, 큰 제목까지 같이 붙어 버립니다.
    private let largeTitleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH0.font
        $0.textColor = .gray_700
        // 긴 폴더명은 두 줄까지 보여 주고, 그래도 넘치면 말줄임으로 자릅니다.
        $0.numberOfLines = 2
        $0.lineBreakMode = .byTruncatingTail
    }
    public let collectionView: UICollectionView
    private let emptyLabel = UILabel().then {
        $0.text = "앗, 아이템이 없어요!\n갖고 싶은 아이템을 등록해 보세요!"
        $0.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        $0.textColor = .gray_200
        $0.numberOfLines = 0
        $0.textAlignment = .center
        $0.isHidden = true
    }

    // MARK: - Properties

    /// 홈화면과 동일한 스티키헤더. 스크롤해도 제목바 아래에 붙어 계속 노출됩니다.
    static let headerHeight: CGFloat = 36

    /// 큰 제목 좌우 여백. 스티키헤더의 '전체 N개' 와 같은 줄에 맞춥니다.
    private static let largeTitleSideInset: CGFloat = 16
    /// 상단바와 큰 제목 사이
    private static let largeTitleTopSpacing: CGFloat = 14
    /// 큰 제목과 스티키헤더 사이
    private static let largeTitleBottomSpacing: CGFloat = 14
    /// 상위 컬렉션 이름과 큰 제목 사이
    private static let breadcrumbBottomSpacing: CGFloat = 4
    /// 상위 컬렉션 이름 한 줄의 높이
    private static var breadcrumbHeight: CGFloat { ceil(TypoStyle.SuitH4.font.lineHeight) }
    /// 큰 제목 한 줄의 높이. 글자 폭을 알기 전에 쓰는 임시값입니다.
    private static var singleLineTitleHeight: CGFloat { ceil(TypoStyle.SuitH0.font.lineHeight) }

    /// 큰 제목이 차지하는 영역 전체. 이만큼을 컬렉션뷰 위쪽 여백으로 비워 둡니다.
    ///
    /// 폴더명이 길면 두 줄이 되어 높이가 달라지므로 상수로 둘 수 없습니다.
    /// 글자 폭을 알 수 있는 `layoutSubviews` 에서 다시 재 넣습니다.
    private var largeTitleAreaHeight: CGFloat = 0

    /// 상위 컬렉션 이름이 차지하는 높이 (아래 여백 포함). 없으면 0 입니다.
    private var breadcrumbAreaHeight: CGFloat {
        collectionTitle == nil ? 0 : Self.breadcrumbHeight + Self.breadcrumbBottomSpacing
    }

    /// 큰 제목 글자 자체의 높이 (위아래 여백과 상위 컬렉션 자리 제외)
    private var largeTitleHeight: CGFloat {
        largeTitleAreaHeight
            - Self.largeTitleTopSpacing
            - breadcrumbAreaHeight
            - Self.largeTitleBottomSpacing
    }
    /// 아이템이 들어있는 섹션 인덱스
    private static let itemSection: Int = 0

    private var viewModel: FolderDetailViewModel?
    private var selectionViewModel: ItemSelectionViewModel?
    private let refreshControl = UIRefreshControl()
    public var refreshAction: (() -> Void)?

    /// 가려진 총 가격을 탭했을 때. 결제 유도 화면으로 보내기 위한 통로입니다.
    public var lockedTotalPriceTapAction: (() -> Void)?
    private weak var header: HomeStickyHeaderView?
    private var isSelectionMode = false

    /// 드래그 선택 시작 시점의 선택 상태. 손가락을 되돌렸을 때 원래 상태로 복원하기 위해 사용합니다.
    private var dragStartSelection: Set<Int> = []
    private var dragSelectionController: ItemDragSelectionController?

    /// 첫 배치에서 한 번만 맨 위로 맞췄는지.
    private var hasPlacedInitialOffset = false

    private var currentColumnType: GridColumnType = {
        GridColumnType(rawValue: UserManager.gridColumnType) ?? .two
    }()

    // MARK: - Initializers

    override init(frame: CGRect) {
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: StickyHeaderFlowLayout())
        collectionView.backgroundColor = .white

        super.init(frame: frame)
    }

    convenience init(folderTitle: String, collectionTitle: String? = nil) {
        self.init()
        self.folderTitle = folderTitle
        self.collectionTitle = collectionTitle

        setupViews()
        setupConstraints()
        setupDragSelection()
        applyLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup
    private func setupViews() {
        addSubview(toolbar)
        addSubview(selectionToolBar)
        addSubview(collectionView)
        addSubview(emptyLabel)
        addSubview(loadingContainerView)

        collectionView.addSubview(breadcrumbLabel)
        collectionView.addSubview(largeTitleLabel)

        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl
        collectionView.register(
            WishItemCollectionViewCell.self,
            forCellWithReuseIdentifier: WishItemCollectionViewCell.reuseIdentifier
        )
        collectionView.register(
            HomeStickyHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: HomeStickyHeaderView.reuseIdentifier
        )
    }

    private func setupConstraints() {
        toolbar.configure(title: folderTitle ?? "", showsItemSelectButton: true)
        // 맨 위에서는 큰 제목이 본문에 있으니 상단바 제목은 숨긴 채로 시작합니다.
        toolbar.setTitleHidden(true, animated: false)

        largeTitleLabel.text = folderTitle
        applyLargeTitleStyle()

        // 컬렉션 상세에서 들어온 경우에만 큰 제목 위에 컬렉션 이름을 얹습니다.
        breadcrumbLabel.text = collectionTitle
        breadcrumbLabel.isHidden = (collectionTitle == nil)

        // 첫 배치 전까지 쓸 임시값. 실제 높이는 폭을 알 수 있는 `layoutSubviews` 에서 잽니다.
        largeTitleAreaHeight = Self.largeTitleTopSpacing
            + breadcrumbAreaHeight
            + Self.singleLineTitleHeight
            + Self.largeTitleBottomSpacing
        collectionView.contentInset.top = largeTitleAreaHeight

        selectionToolBar.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
            make.height.equalTo(ItemSelectionToolBar.height)
        }

        collectionView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(toolbar.snp.bottom)
            make.bottom.equalToSuperview()
        }

        emptyLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }

        loadingContainerView.snp.makeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(toolbar.snp.bottom)
        }
    }

    private func setupDragSelection() {
        let controller = ItemDragSelectionController(collectionView: collectionView, section: FolderDetailView.itemSection)
        controller.delegate = self
        dragSelectionController = controller
    }

    /// 열 수 / 선택 모드에 맞춰 플로우 레이아웃을 갱신합니다.
    private func applyLayout() {
        let layout = StickyHeaderFlowLayout()
        let screenWidth = UIScreen.main.bounds.width
        let count = CGFloat(currentColumnType.rawValue)
        let cellWidth = screenWidth / count

        switch currentColumnType {
        case .one:
            layout.itemSize = CGSize(width: screenWidth, height: 104)
        case .two:
            layout.itemSize = CGSize(width: cellWidth, height: cellWidth * 1.5)
        case .three:
            layout.itemSize = CGSize(width: cellWidth, height: cellWidth * 1.88)
        }

        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        // 헤더는 다중 선택 모드에서도 노출되며, 선택 모드에서는 x버튼 바 바로 아래에 붙습니다.
        // 스크롤 중에도 상단에 고정되는 것은 StickyHeaderFlowLayout이 처리합니다.
        layout.headerReferenceSize = CGSize(width: screenWidth, height: FolderDetailView.headerHeight)

        collectionView.setCollectionViewLayout(layout, animated: false)
        collectionView.reloadData()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = collectionView.bounds.width
        guard width > 0 else { return }

        // 여백이 바뀌면 보던 위치도 같이 밀립니다. 맨 위를 보고 있었는지 먼저 기억해 둡니다.
        let wasAtTop = collectionView.contentOffset.y <= -collectionView.contentInset.top + 0.5
        let areaChanged = updateLargeTitleArea()

        // 컬렉션뷰의 하위 뷰라서 이 좌표는 '내용' 기준입니다. 내용이 시작하는 0 지점보다
        // 위(음수)에 두면 맨 위에서만 보이고, 스크롤하면 내용과 같이 올라가 사라집니다.
        let titleWidth = max(0, width - Self.largeTitleSideInset * 2)
        let breadcrumbTop = -largeTitleAreaHeight + Self.largeTitleTopSpacing

        breadcrumbLabel.frame = CGRect(
            x: Self.largeTitleSideInset,
            y: breadcrumbTop,
            width: titleWidth,
            height: collectionTitle == nil ? 0 : Self.breadcrumbHeight
        )

        largeTitleLabel.frame = CGRect(
            x: Self.largeTitleSideInset,
            y: breadcrumbTop + breadcrumbAreaHeight,
            width: titleWidth,
            height: largeTitleHeight
        )

        // 위쪽 여백을 준다고 해서 보던 위치가 늘 같이 따라오지는 않습니다.
        // 첫 배치 때 한 번은 직접 맨 위로 맞춰, 큰 제목이 가려진 채로 열리지 않게 합니다.
        guard hasPlacedInitialOffset else {
            hasPlacedInitialOffset = true
            scrollToTop()
            updateToolbarTitle(animated: false)
            return
        }

        // 화면이 돌아가는 등으로 제목 줄 수가 달라졌을 때입니다. 맨 위를 보고 있었다면
        // 바뀐 여백만큼 다시 맞춰 줍니다. 중간을 보고 있었다면 건드리지 않습니다.
        if areaChanged, wasAtTop {
            scrollToTop()
            updateToolbarTitle(animated: false)
        }
    }

    /// 큰 제목에 디자인 시스템 줄 간격을 입히고, 말줄임이 살아 있게 되돌립니다.
    ///
    /// `setTypoStyleWithMultiLine` 은 `text` 를 먼저 넣어야 동작합니다. 그리고 이 함수가
    /// 넣는 문단 스타일은 줄바꿈 방식이 기본값(`.byWordWrapping`)입니다. 글자에 붙은
    /// 줄바꿈 방식이 라벨 속성을 이기기 때문에, 그대로 두면 두 줄을 넘긴 폴더명이
    /// 말줄임표 없이 그냥 잘려 나갑니다. 그래서 다시 `.byTruncatingTail` 로 바꿉니다.
    private func applyLargeTitleStyle() {
        largeTitleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH0)

        guard let attributed = largeTitleLabel.attributedText else { return }
        let mutable = NSMutableAttributedString(attributedString: attributed)
        let whole = NSRange(location: 0, length: mutable.length)

        mutable.enumerateAttribute(.paragraphStyle, in: whole) { value, range, _ in
            guard let style = (value as? NSParagraphStyle)?
                .mutableCopy() as? NSMutableParagraphStyle else { return }
            style.lineBreakMode = .byTruncatingTail
            mutable.addAttribute(.paragraphStyle, value: style, range: range)
        }

        largeTitleLabel.attributedText = mutable
        largeTitleLabel.lineBreakMode = .byTruncatingTail
    }

    /// 지금 글자와 폭으로 큰 제목 영역의 높이를 다시 재고, 달라졌으면 위쪽 여백을 맞춥니다.
    ///
    /// 폴더명은 유저가 짓기 때문에 길이를 미리 알 수 없습니다. 한 줄일 때와 두 줄일 때
    /// 비워 둬야 할 자리가 달라, 폭을 알 수 있는 시점에 직접 재야 합니다.
    ///
    /// - Returns: 높이가 달라졌으면 `true`
    @discardableResult
    private func updateLargeTitleArea() -> Bool {
        let available = collectionView.bounds.width - Self.largeTitleSideInset * 2
        guard available > 0 else { return false }

        // 라벨이 두 줄까지만 허용하므로 이 값도 최대 두 줄입니다.
        let fitted = largeTitleLabel.sizeThatFits(
            CGSize(width: available, height: .greatestFiniteMagnitude)
        ).height
        let area = Self.largeTitleTopSpacing
            + breadcrumbAreaHeight
            + ceil(fitted)
            + Self.largeTitleBottomSpacing

        guard area != largeTitleAreaHeight else { return false }
        largeTitleAreaHeight = area

        // 선택 모드에서는 큰 제목을 접어 두므로 여백을 건드리지 않습니다.
        if !isSelectionMode {
            collectionView.contentInset.top = area
        }
        return true
    }

    private func scrollToTop() {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.contentInset.top), animated: false)
    }

    /// 큰 제목이 올라가 사라졌는지에 맞춰 상단바 제목을 켜고 끕니다.
    ///
    /// 컬렉션뷰의 델리게이트는 화면이 들고 있어, 스크롤될 때마다 화면이 여기로 넘겨 줍니다.
    func updateToolbarTitle(animated: Bool = true) {
        guard !isSelectionMode else { return }
        // 큰 제목의 아래끝이 보이는 영역 위로 완전히 넘어갔는지 봅니다.
        let passed = collectionView.contentOffset.y >= -Self.largeTitleBottomSpacing
        toolbar.setTitleHidden(!passed, animated: animated)
    }

    @objc private func handleRefresh() {
        self.refreshAction?()
    }

    // MARK: - Public Methods
    func configure(with viewModel: FolderDetailViewModel, selectionViewModel: ItemSelectionViewModel) {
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
                self.reloadKeepingScrollPosition()
            }
            .store(in: &cancellables)

        // 전체 아이템 개수는 서버 응답(totalElements)을 그대로 사용합니다.
        // 구독 상태가 바뀌면 가려진 총 가격도 같이 켜고 꺼야 해서 함께 관찰합니다.
        // 구독 중이면 가려진 숫자 대신 서버가 내려 준 실제 합계를 보여 주므로 그 문구도 같이 봅니다.
        Publishers.CombineLatest4(viewModel.$totalCount,
                                  viewModel.$isExcludingOwned,
                                  SubscriptionStore.shared.$membership,
                                  viewModel.$totalPriceDisplay)
            .receive(on: RunLoop.main)
            .sink { [weak self] totalCount, isExcludingOwned, membership, totalPriceDisplay in
                self?.header?.configure(totalCount: totalCount,
                                        isExcludingOwned: isExcludingOwned,
                                        showsLockedTotalPrice: !membership.hasPlus,
                                        totalPriceText: totalPriceDisplay.amountText,
                                        serverHidPrice: totalPriceDisplay.isLocked)
            }
            .store(in: &cancellables)

        selectionViewModel.$selectedItemIds
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateSelectionAppearance()
            }
            .store(in: &cancellables)

        collectionView.dataSource = self
    }

    /// 목록을 다시 그리면서 보고 있던 위치를 지킵니다.
    ///
    /// 아이템이 삭제돼 목록이 짧아졌다면 남은 길이에 맞춰 내립니다.
    private func reloadKeepingScrollPosition() {
        let offsetY = collectionView.contentOffset.y
        collectionView.reloadData()

        guard offsetY > 0 else { return }

        collectionView.layoutIfNeeded()
        let visibleHeight = collectionView.bounds.height
            - collectionView.adjustedContentInset.top
            - collectionView.adjustedContentInset.bottom
        let maxOffsetY = max(-collectionView.adjustedContentInset.top,
                             collectionView.contentSize.height - visibleHeight)
        collectionView.setContentOffset(CGPoint(x: 0, y: min(offsetY, maxOffsetY)), animated: false)
    }

    /// 다중 선택 모드 진입/종료에 따라 상단바와 헤더를 전환합니다.
    func setSelectionMode(_ isSelectionMode: Bool) {
        guard self.isSelectionMode != isSelectionMode else { return }
        self.isSelectionMode = isSelectionMode

        toolbar.isHidden = isSelectionMode
        selectionToolBar.isHidden = !isSelectionMode
        dragSelectionController?.isEnabled = isSelectionMode

        // 선택 중에 목록이 새로 불려 선택이 흐트러지지 않도록 당겨서 새로고침을 막습니다.
        collectionView.refreshControl = isSelectionMode ? nil : refreshControl

        collectionView.snp.remakeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(isSelectionMode ? selectionToolBar.snp.bottom : toolbar.snp.bottom)
        }
        // 로딩뷰도 노출 중인 상단바 아래에서 시작하도록 맞춥니다.
        loadingContainerView.snp.remakeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(isSelectionMode ? selectionToolBar.snp.bottom : toolbar.snp.bottom)
        }
        // 선택 하단바에 마지막 아이템이 가려지지 않도록 여백을 둡니다.
        collectionView.contentInset.bottom = isSelectionMode ? (ItemSelectionBottomBar.height + 34) : 0

        // 선택 모드에서는 큰 제목을 접습니다. 선택용 상단바가 대신 뜨는데 거기엔 제목 자리가
        // 없어서, 큰 제목만 덩그러니 남고 아이템 고르는 영역도 그만큼 줄어듭니다.
        largeTitleLabel.isHidden = isSelectionMode
        breadcrumbLabel.isHidden = isSelectionMode || (collectionTitle == nil)
        collectionView.contentInset.top = isSelectionMode ? 0 : largeTitleAreaHeight

        applyLayout()
        scrollToTop()
        updateToolbarTitle(animated: false)
    }

    /// 현재 화면에 노출 중인 아이템 id 목록
    func displayedItemIds() -> [Int] {
        viewModel?.displayedItems.compactMap { $0.id } ?? []
    }

    // MARK: - Private Methods

    private func itemId(at indexPath: IndexPath) -> Int? {
        guard indexPath.section == FolderDetailView.itemSection,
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

extension FolderDetailView: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel?.displayedItems.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: WishItemCollectionViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? WishItemCollectionViewCell else {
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
        guard kind == UICollectionView.elementKindSectionHeader,
              let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: HomeStickyHeaderView.reuseIdentifier,
                for: indexPath
              ) as? HomeStickyHeaderView else {
            return UICollectionReusableView()
        }

        header.delegate = self
        self.header = header

        if let viewModel = viewModel {
            header.configure(
                totalCount: viewModel.totalCount,
                isExcludingOwned: viewModel.isExcludingOwned,
                showsLockedTotalPrice: !SubscriptionStore.shared.membership.hasPlus,
                totalPriceText: viewModel.totalPriceDisplay.amountText,
                serverHidPrice: viewModel.totalPriceDisplay.isLocked
            )
        }
        return header
    }
}

extension FolderDetailView: HomeStickyHeaderDelegate {
    func didToggleExcludeOwned() {
        // 필터가 바뀌면 목록을 다시 조회하므로, 화면에서 사라질 아이템의 선택 상태를 정리합니다.
        selectionViewModel?.clearSelection()
        viewModel?.toggleExcludeOwned()
    }

    func didTapLockedTotalPrice() {
        lockedTotalPriceTapAction?()
    }

    func didChangeGridColumn(_ column: GridColumnType) {
        currentColumnType = column
        applyLayout()
        scrollToTop()
        updateToolbarTitle(animated: false)
    }
}

// MARK: - ItemDragSelectionControllerDelegate

extension FolderDetailView: ItemDragSelectionControllerDelegate {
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

// MARK: - 스티키 헤더 레이아웃

/// 섹션 헤더를 컬렉션뷰 **맨 위**에 고정하는 플로우 레이아웃.
///
/// `sectionHeadersPinToVisibleBounds` 를 쓰지 않고 직접 자리를 잡습니다. 그 기능은
/// 헤더를 `adjustedContentInset.top` 만큼 내려 붙이는데, 그건 상단바가 내용 위를 덮는
/// 화면을 위한 동작입니다. 이 화면은 컬렉션뷰가 이미 상단바 **아래**에서 시작하고,
/// 위쪽 여백은 큰 폴더 제목 자리로 쓰고 있어서, 그대로 두면 헤더가 제목 자리만큼
/// 내려가 허공에 뜹니다.
///
/// 그리고 `UICollectionViewFlowLayout` 은 헤더에도 셀과 같은 zIndex(0)를 주기 때문에,
/// 스크롤로 셀이 헤더 영역에 겹치는 순간 셀이 헤더 위에 그려집니다. 그래서 zIndex 도 올려 줍니다.
final class StickyHeaderFlowLayout: UICollectionViewFlowLayout {

    /// 셀(기본 0)보다 확실히 위에 오도록 하는 헤더의 zIndex
    private static let headerZIndex = 1024

    override init() {
        super.init()
        sectionHeadersPinToVisibleBounds = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        sectionHeadersPinToVisibleBounds = false
    }

    /// 스크롤될 때마다 헤더 자리를 다시 잡아야 합니다.
    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        true
    }

    /// 스크롤로 다시 계산할 때, 셀 크기까지 델리게이트에 다시 물어보지는 않게 합니다.
    ///
    /// 움직이는 건 헤더뿐이고 셀 크기는 그대로입니다. 이걸 꺼 두지 않으면 스크롤하는 내내
    /// 모든 셀의 크기를 다시 묻느라 버벅입니다.
    override func invalidationContext(forBoundsChange newBounds: CGRect) -> UICollectionViewLayoutInvalidationContext {
        let context = super.invalidationContext(forBoundsChange: newBounds)
        (context as? UICollectionViewFlowLayoutInvalidationContext)?.invalidateFlowLayoutDelegateMetrics = false
        return context
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard let original = super.layoutAttributesForElements(in: rect) else { return nil }

        // 돌려받은 객체는 레이아웃이 캐시해 둔 것입니다. 자리를 바꿀 거라 반드시 복사해야 합니다.
        // 원본을 고치면 다음 번에 '이미 옮겨진 자리' 를 기준으로 또 옮기게 됩니다.
        var attributes = original.compactMap { $0.copy() as? UICollectionViewLayoutAttributes }

        let kind = UICollectionView.elementKindSectionHeader

        // 헤더의 제자리가 화면 밖으로 밀려나면 `super` 가 빼고 줍니다.
        // 위에 붙여 둬야 하니 빠진 섹션의 헤더를 다시 채워 넣습니다.
        let shownSections = Set(attributes.filter { $0.representedElementCategory == .cell }
            .map { $0.indexPath.section })
        let headerSections = Set(attributes.filter { $0.representedElementKind == kind }
            .map { $0.indexPath.section })

        for section in shownSections.subtracting(headerSections) {
            guard let header = super.layoutAttributesForSupplementaryView(
                ofKind: kind, at: IndexPath(item: 0, section: section)
            )?.copy() as? UICollectionViewLayoutAttributes else { continue }
            attributes.append(header)
        }

        attributes.forEach { pinIfHeader($0) }
        return attributes
    }

    override func layoutAttributesForSupplementaryView(
        ofKind elementKind: String,
        at indexPath: IndexPath
    ) -> UICollectionViewLayoutAttributes? {
        guard let attributes = super.layoutAttributesForSupplementaryView(ofKind: elementKind, at: indexPath)?
            .copy() as? UICollectionViewLayoutAttributes else {
            return nil
        }
        pinIfHeader(attributes)
        return attributes
    }

    /// 헤더를 제자리와 화면 맨 위 중 아래쪽에 둡니다.
    ///
    /// `contentOffset.y` 는 컬렉션뷰 **테두리 맨 위**에 보이는 내용의 좌표입니다.
    /// 제자리(보통 0)보다 위로는 올라가지 않으므로, 큰 제목이 보이는 동안에는 제자리에 있다가
    /// 제목이 올라가 사라지는 순간부터 화면 맨 위에 붙습니다.
    private func pinIfHeader(_ attributes: UICollectionViewLayoutAttributes) {
        guard attributes.representedElementKind == UICollectionView.elementKindSectionHeader,
              let collectionView else { return }

        attributes.zIndex = Self.headerZIndex
        attributes.frame.origin.y = max(attributes.frame.origin.y, collectionView.contentOffset.y)
    }
}
