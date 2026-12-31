//
//  FolderFormItemView.swift
//  WishboardV2
//
//  Created by gomin on 7/12/25.
//

import Foundation
import UIKit
import Core
import WBNetwork

/// 폴더 칸에 깔리는 칩 한 알.
///
/// 폴더와 컬렉션은 **번호 체계가 서로 다릅니다.** 폴더 3번과 컬렉션 3번은 다른 것이라
/// 종류를 빼고 id 만으로 견주면 안 됩니다.
private enum FolderChip {
    case folder(id: Int, name: String)
    /// 컬렉션. 알약 아래에 '폴더 n개' 또는 고른 폴더 이름 한 줄이 더 붙습니다.
    case collection(id: Int, name: String, subtitle: String, isSelected: Bool)
}

final class FolderFormItemView: FormItemView {

    // MARK: - 치수
    //
    // 목업(375x812 기준)에서 잰 값입니다.

    /// 칩 한 알의 높이.
    private static let chipHeight: CGFloat = 26
    /// 칩 아래 '폴더 n개' 줄의 높이.
    private static let subtitleHeight: CGFloat = 15
    /// 칩과 '폴더 n개' 줄 사이.
    private static let subtitleSpacing: CGFloat = 5
    /// 컬렉션 칩이 한 알이라도 있을 때의 줄 높이.
    private static let rowHeightWithSubtitle: CGFloat = chipHeight + subtitleSpacing + subtitleHeight
    /// 알약 좌우 여백(10+10) + 글자와 배지 사이(4) + 배지 너비(15).
    private static let collectionChipExtraWidth: CGFloat = 39
    /// 컬렉션 칩의 최소 너비. 이름이 아주 짧아도 이보다 좁아지지 않습니다.
    private static let collectionChipMinWidth: CGFloat = 26
    /// 폴더 칩의 글자 좌우 여백(10+10).
    private static let folderChipExtraWidth: CGFloat = 20

    // MARK: - UI 요소
    private let folderCollectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumInteritemSpacing = 6
        layout.estimatedItemSize = UICollectionViewFlowLayout.automaticSize
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)

        return UICollectionView(frame: .zero, collectionViewLayout: layout).then {
            $0.showsHorizontalScrollIndicator = false
            $0.backgroundColor = .clear
            $0.register(FolderCell.self, forCellWithReuseIdentifier: FolderCell.identifier)
            $0.register(NewFolderCell.self, forCellWithReuseIdentifier: NewFolderCell.identifier)
            $0.register(CollectionChipCell.self, forCellWithReuseIdentifier: CollectionChipCell.identifier)
            $0.allowsSelection = true
        }
    }()

    private let arrowImageView = UIImageView(image: .arrowRight).then {
        $0.contentMode = .scaleAspectFit
    }

    /// 하위 폴더 선택 모드에서만 제목 오른쪽에 뜹니다.
    private let backContainer = UIView().then {
        $0.isHidden = true
    }
    private let backLabel = UILabel().then {
        $0.text = "돌아가기"
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_200
    }

    private let fadeView = UIView()
    /// 오른쪽 끝을 흐리게 덮는 층. 줄 높이가 바뀌면 같이 늘려 줘야 합니다.
    private let fadeGradient = CAGradientLayer()

    // MARK: - 상태

    /// 최상위 목록. 컬렉션과 그 안의 폴더가 함께 들어 있습니다.
    var entries: [FolderOrCollectionInfo] = [] {
        didSet { reloadChips() }
    }

    /// 지금 들어가 있는 컬렉션. nil 이면 최상위 폴더 선택 모드입니다.
    private var openedCollectionId: Int?
    /// 고른 폴더의 id.
    private var selectedFolderId: Int?
    /// 고른 폴더가 들어 있는 컬렉션의 id. 최상위 폴더를 골랐으면 nil 입니다.
    ///
    /// 폴더 id 와 컬렉션 안 폴더 id 가 겹칠 수 있어, 어디서 골랐는지를 따로 들고 있어야
    /// 엉뚱한 칩에 선택 표시가 붙지 않습니다.
    private var selectedCollectionId: Int?
    /// 지금 화면에 깔린 칩.
    private var chips: [FolderChip] = []

    // MARK: - 콜백
    /// 고른 폴더. 이미 고른 폴더를 다시 누르면 `nil` 이 전달됩니다.
    var onFolderSelected: ((Int?) -> Void)?
    /// '새 폴더' 를 눌렀을 때. 하위 폴더 선택 모드면 그 컬렉션 id 가 함께 옵니다.
    var onNewFolderTap: ((Int?) -> Void)?
    var onArrowTap: (() -> Void)?

    override init(title: String, isRequired: Bool, type: FormItemType = .folder) {
        super.init(title: title, isRequired: isRequired, type: type)

        setupUI()
        setupActions()
        setupFadeOverlay()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        mainContainer.addSubview(folderCollectionView)
        mainContainer.addSubview(arrowImageView)
        mainContainer.addSubview(backContainer)
        backContainer.addSubview(backLabel)

        arrowImageView.snp.makeConstraints { make in
            // **알약 줄에 맞춥니다.** 컬렉션 칩이 한 알이라도 있으면 아래 '폴더 n개'
            // 줄이 붙어 컬렉션뷰가 46 으로 높아집니다. 그 전체의 중앙에 두면 화살표만
            // 10 (= (46 − 26) / 2) 내려앉아 알약들과 어긋납니다.
            //
            // 알약은 늘 줄 맨 위에 붙어 있으므로(`FolderCell`·`NewFolderCell`),
            // 컬렉션뷰 윗변에서 알약 높이의 절반만큼 내려온 자리가 알약의 중심선입니다.
            make.centerY.equalTo(folderCollectionView.snp.top)
                .offset(FolderFormItemView.chipHeight / 2)
            make.trailing.equalToSuperview().offset(-16)
            make.width.height.equalTo(24)
        }

        // 라벨만으로는 누를 자리가 너무 좁아, 여백을 둔 상자를 누르게 합니다.
        backContainer.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().offset(-8)
        }
        backLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8))
        }

        // 제목은 어떤 경우에도 줄어들면 안 됩니다.
        //
        // 이 섹션은 제목 → 14 → 칩줄 이 세로로 꽉 물려 있어, 섹션 높이가 모자라면
        // 자동 레이아웃이 가장 약한 것부터 양보시킵니다. 라벨의 기본 저항(251)이
        // 제일 약해서 **'폴더' 가 0 높이로 눌려 사라집니다.** 그 일이 없도록 못 박습니다.
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        folderCollectionView.snp.makeConstraints { make in
            make.leading.bottom.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(14)
            make.trailing.equalTo(arrowImageView.snp.leading)
            make.height.equalTo(FolderFormItemView.chipHeight)
        }

        folderCollectionView.dataSource = self
        folderCollectionView.delegate = self
    }

    private func setupActions() {
        arrowImageView.isUserInteractionEnabled = true
        arrowImageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapArrow)))

        backContainer.isUserInteractionEnabled = true
        backContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapBack)))
    }

    private func setupFadeOverlay() {
        fadeView.isUserInteractionEnabled = false
        fadeView.backgroundColor = .clear
        self.addSubview(fadeView)

        fadeView.snp.makeConstraints { make in
            make.trailing.equalTo(folderCollectionView.snp.trailing)
            make.width.equalTo(16)
            make.top.bottom.equalTo(folderCollectionView)
        }

        fadeGradient.colors = [
            UIColor.white.withAlphaComponent(0).cgColor,
            UIColor.white.withAlphaComponent(1).cgColor
        ]
        fadeGradient.startPoint = CGPoint(x: 0.0, y: 0.5)
        fadeGradient.endPoint = CGPoint(x: 1.0, y: 0.5)

        fadeView.layer.addSublayer(fadeGradient)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 컬렉션이 있는 줄은 더 높아, 흐림 층도 그때그때 맞춰 줍니다.
        // (CALayer 는 오토레이아웃을 따르지 않습니다)
        fadeGradient.frame = fadeView.bounds
    }

    @objc private func didTapArrow() {
        onArrowTap?()
    }

    @objc private func didTapBack() {
        closeCollection()
    }

    // MARK: - 바깥에서 쓰는 것

    /// 고른 폴더를 반영합니다. `nil` 이면 선택을 풉니다.
    ///
    /// 어느 컬렉션에서 고른 것인지는 `rebuildChips()` 에서 다시 맞춥니다.
    public func selectFolder(with id: Int?) {
        selectedFolderId = id
        if id == nil { selectedCollectionId = nil }

        reloadChips()
    }

    /// 최상위 폴더 선택 모드로 되돌립니다.
    public func closeCollection() {
        guard openedCollectionId != nil else { return }
        openedCollectionId = nil
        reloadChips()
        folderCollectionView.setContentOffset(.zero, animated: false)
    }

    // MARK: - 칩 만들기

    /// 아이템을 담는 화면이라 `hidden` 인 컬렉션·폴더는 아예 숨깁니다.
    /// 구독이 끝나도 서버는 빼지 않고 `hidden: true` 를 붙여 내려 줍니다.
    private func visibleFolders(of collection: CollectionInfo) -> [FolderInfo] {
        (collection.folders ?? []).filter { !($0.hidden ?? false) }
    }

    private func collection(with id: Int) -> CollectionInfo? {
        for entry in entries {
            if case .collection(let info) = entry, info.id == id, !(info.hidden ?? false) {
                return info
            }
        }
        return nil
    }

    /// 그 폴더를 품고 있는 컬렉션을 찾습니다.
    ///
    /// 최상위에 같은 번호의 폴더가 있으면 그쪽을 먼저 봅니다.
    private func collectionId(containing folderId: Int) -> Int? {
        for entry in entries {
            if case .folder(let info) = entry, info.id == folderId, !(info.hidden ?? false) {
                return nil
            }
        }
        for entry in entries {
            guard case .collection(let info) = entry, !(info.hidden ?? false), let collectionId = info.id else { continue }
            if visibleFolders(of: info).contains(where: { $0.id == folderId }) {
                return collectionId
            }
        }
        return nil
    }

    /// 고른 폴더가 어느 컬렉션의 것인지 다시 맞춥니다.
    ///
    /// 지금 들고 있는 짝이 새 목록에서도 그대로 맞으면 건드리지 않습니다. 폴더 번호가
    /// 겹칠 수 있어, 멀쩡한 짝을 매번 다시 찾으면 엉뚱한 쪽으로 뒤바뀝니다.
    private func revalidateSelection() {
        guard let selectedFolderId else {
            selectedCollectionId = nil
            return
        }

        if let selectedCollectionId {
            if let opened = collection(with: selectedCollectionId),
               visibleFolders(of: opened).contains(where: { $0.id == selectedFolderId }) {
                return
            }
        } else {
            let isTopLevel = entries.contains {
                if case .folder(let info) = $0 { return info.id == selectedFolderId && !(info.hidden ?? false) }
                return false
            }
            if isTopLevel { return }
        }

        selectedCollectionId = collectionId(containing: selectedFolderId)
    }

    private func rebuildChips() {
        // 목록이 새로 와서 들어가 있던 컬렉션이 사라졌으면 최상위로 되돌립니다.
        if let id = openedCollectionId, collection(with: id) == nil {
            openedCollectionId = nil
        }

        revalidateSelection()

        if let openedCollectionId, let opened = collection(with: openedCollectionId) {
            // 하위 폴더 선택 모드. 컬렉션 안의 폴더만 깝니다.
            // 하위 폴더는 컬렉션과 같이 내려오므로 따로 받아 올 것이 없습니다.
            chips = visibleFolders(of: opened).compactMap { folder -> FolderChip? in
                guard let id = folder.id else { return nil }
                return .folder(id: id, name: folder.name ?? "")
            }
            return
        }

        chips = entries.compactMap { entry -> FolderChip? in
            guard !entry.hidden else { return nil }

            switch entry {
            case .folder(let info):
                guard let id = info.id else { return nil }
                return .folder(id: id, name: info.name ?? "")

            case .collection(let info):
                guard let id = info.id else { return nil }
                let folders = visibleFolders(of: info)
                let selected = (selectedCollectionId == id)
                    ? folders.first(where: { $0.id == selectedFolderId })
                    : nil
                // 고른 폴더는 **이름만** 둡니다. 초록 글씨와 알약의 선택 표시가 이미 고른
                // 상태를 말해 주어서, '선택됨' 까지 붙이면 긴 이름이 그만큼 일찍 잘립니다.
                let subtitle = selected.map { $0.name ?? "" } ?? "폴더 \(folders.count)개"
                return .collection(id: id,
                                   name: info.name ?? "",
                                   subtitle: subtitle,
                                   isSelected: selected != nil)

            case .unknown:
                // 모르는 종류는 그리지 않습니다.
                return nil
            }
        }
    }

    /// 컬렉션 칩이 한 알이라도 있으면 아래 '폴더 n개' 줄만큼 더 높아집니다.
    private var rowHeight: CGFloat {
        let hasCollection = chips.contains {
            if case .collection = $0 { return true }
            return false
        }
        return hasCollection ? FolderFormItemView.rowHeightWithSubtitle : FolderFormItemView.chipHeight
    }

    private func reloadChips() {
        rebuildChips()

        backContainer.isHidden = (openedCollectionId == nil)

        folderCollectionView.snp.updateConstraints { make in
            make.height.equalTo(rowHeight)
        }

        folderCollectionView.reloadData()
        folderCollectionView.collectionViewLayout.invalidateLayout()
        folderCollectionView.layoutIfNeeded()

        applySelectionToCollectionView()
    }

    /// 내가 들고 있는 선택 상태를 컬렉션뷰에 입힙니다.
    ///
    /// `FolderCell` 이 `isSelected` 로 모양을 바꾸고 있어, 폴더 칩만 컬렉션뷰의 선택을 씁니다.
    /// 컬렉션 칩은 자기 안에서 눌림을 처리하므로 여기서 고르지 않습니다.
    private func applySelectionToCollectionView() {
        folderCollectionView.indexPathsForSelectedItems?.forEach {
            folderCollectionView.deselectItem(at: $0, animated: false)
        }

        // 하위 폴더 선택 모드에서는 그 컬렉션 안에서 고른 폴더만 표시합니다.
        guard selectedCollectionId == openedCollectionId, let selectedFolderId else { return }

        guard let index = chips.firstIndex(where: {
            if case .folder(let id, _) = $0 { return id == selectedFolderId }
            return false
        }) else { return }

        // 첫 칸이 '새 폴더' 버튼이라 한 칸 밀려 있습니다.
        folderCollectionView.selectItem(at: IndexPath(item: index + 1, section: 0),
                                        animated: true,
                                        scrollPosition: .centeredHorizontally)
    }

    // MARK: - 칩 눌림

    private func toggleFolder(id: Int) {
        if selectedFolderId == id, selectedCollectionId == openedCollectionId {
            selectedFolderId = nil
            selectedCollectionId = nil
            onFolderSelected?(nil)
        } else {
            selectedFolderId = id
            selectedCollectionId = openedCollectionId
            onFolderSelected?(id)
        }
        // 폴더를 바꾸면 컬렉션 아래 둘째 줄도 같이 달라집니다.
        // 다만 선택이 오가는 중에 바로 `reloadData` 를 부르면 컬렉션뷰가 꼬여, 한 박자 미룹니다.
        DispatchQueue.main.async { [weak self] in
            self?.reloadChips()
        }
    }

    /// 컬렉션 알약을 눌렀을 때.
    ///
    /// 하위 폴더가 골라진 컬렉션을 다시 누르면 선택을 풉니다. 그 밖에는 안으로 들어갑니다.
    private func tapCollection(id: Int, isSelected: Bool) {
        if isSelected {
            selectedFolderId = nil
            selectedCollectionId = nil
            onFolderSelected?(nil)
            reloadChips()
        } else {
            openCollection(id: id)
        }
    }

    private func openCollection(id: Int) {
        openedCollectionId = id
        reloadChips()
        folderCollectionView.setContentOffset(.zero, animated: false)
    }
}

// MARK: - UICollectionView Delegates
extension FolderFormItemView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return chips.count + 1 // 새 폴더 버튼 1개 + 폴더·컬렉션 목록
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if indexPath.item == 0 {
            // 새폴더 버튼 셀
            let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: NewFolderCell.identifier, for: indexPath)
            guard let cell = dequeued as? NewFolderCell else { return dequeued }
            cell.onTap = { [weak self] in
                self?.onNewFolderTap?(self?.openedCollectionId)
            }
            return cell
        }

        guard chips.indices.contains(indexPath.item - 1) else {
            return collectionView.dequeueReusableCell(withReuseIdentifier: FolderCell.identifier, for: indexPath)
        }

        switch chips[indexPath.item - 1] {   // 첫 인덱스에 있는 버튼 때문에 -1 해줘야 함
        case .folder(_, let name):
            let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: FolderCell.identifier, for: indexPath)
            guard let cell = dequeued as? FolderCell else { return dequeued }
            cell.configure(with: name)
            return cell

        case .collection(let id, let name, let subtitle, let isSelected):
            let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: CollectionChipCell.identifier, for: indexPath)
            guard let cell = dequeued as? CollectionChipCell else { return dequeued }
            cell.configure(name: name, subtitle: subtitle, isSelected: isSelected)
            cell.onPillTap = { [weak self] in
                self?.tapCollection(id: id, isSelected: isSelected)
            }
            cell.onSubtitleTap = { [weak self] in
                // '폴더 n개' 든 폴더 이름이든 누르면 하위 폴더 선택 모드로 들어갑니다.
                self?.openCollection(id: id)
            }
            return cell
        }
    }

    /// 이미 고른 폴더를 다시 누르면 선택을 풉니다.
    ///
    /// 컬렉션뷰는 이미 선택된 셀을 다시 눌러도 `didSelectItemAt` 을 부르지 않아,
    /// 해제는 여기서 가로채 처리합니다.
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        // 첫 칸은 '새 폴더' 버튼이라 선택 대상이 아닙니다.
        // (선택되면 단일 선택 규칙 때문에 고른 폴더의 표시가 풀립니다)
        guard indexPath.item > 0, chips.indices.contains(indexPath.item - 1) else { return false }

        // 컬렉션 칩은 알약과 아래 한 줄이 서로 다르게 움직여, 셀 안에서 직접 받습니다.
        guard case .folder(let id, _) = chips[indexPath.item - 1] else { return false }

        guard collectionView.indexPathsForSelectedItems?.contains(indexPath) == true else { return true }

        collectionView.deselectItem(at: indexPath, animated: true)
        toggleFolder(id: id)
        return false
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        // 첫 칸은 '새 폴더' 버튼입니다. 목록의 첫 폴더는 item 1 이라 함께 걸러내면 안 됩니다.
        guard indexPath.item > 0, chips.indices.contains(indexPath.item - 1) else { return }
        guard case .folder(let id, _) = chips[indexPath.item - 1] else { return }

        toggleFolder(id: id)
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {

        // **모든 셀의 높이를 줄 높이로 맞춥니다.**
        //
        // 높이가 저마다면 플로우 레이아웃이 낮은 셀을 줄 한가운데에 놓아, 폴더 알약이
        // 컬렉션 알약보다 10 쯤 내려앉습니다. 셀 높이를 같게 하고 알약을 셀 윗변에
        // 붙여 두면(`FolderCell` / `NewFolderCell`) 알약들의 윗변이 한 줄로 맞습니다.
        let height = rowHeight

        if indexPath.item == 0 {
            return CGSize(width: 66 + 20, height: height) // 새폴더 버튼 크기
        }

        guard chips.indices.contains(indexPath.item - 1) else {
            return CGSize(width: 0, height: height)
        }

        let font = TypoStyle.SuitB5.font

        switch chips[indexPath.item - 1] {
        case .folder(_, let name):
            let textWidth = (name as NSString).size(withAttributes: [.font: font]).width
            return CGSize(width: textWidth + FolderFormItemView.folderChipExtraWidth,
                          height: height)

        case .collection(_, let name, _, _):
            // 컬렉션 이름은 글자 수를 막지 않아, 긴 이름이 오면 칩도 그만큼 길어집니다.
            // 너비는 **알약(이름)** 기준입니다. 아래 '폴더 n개' 줄은 이 너비에 맞춰
            // 말줄임합니다. 기획대로 윗줄 알약 너비를 따라가야 해서, 아랫줄 때문에
            // 알약을 넓히지 않습니다.
            let textWidth = (name as NSString).size(withAttributes: [.font: font]).width
            let width = max(textWidth + FolderFormItemView.collectionChipExtraWidth,
                            FolderFormItemView.collectionChipMinWidth)
            return CGSize(width: width, height: height)
        }
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        minimumInteritemSpacingForSectionAt section: Int) -> CGFloat {
        return 6
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let maxOffset = scrollView.contentSize.width - scrollView.bounds.width
        fadeView.isHidden = scrollView.contentOffset.x >= maxOffset - 5
    }
}

// MARK: - 컬렉션 칩

/// 컬렉션 칩 한 알.
///
/// 알약 안에는 이름과 컬렉션 배지가, 알약 아래에는 '폴더 3개 >' 또는 '로퍼 >' 가
/// 한 줄 더 붙습니다. 아래 줄이 알약보다 넓어지면 글자만 말줄임하고 꺾쇠는 늘 남깁니다.
private final class CollectionChipCell: UICollectionViewCell {
    static let identifier = "CollectionChipCell"

    /// 알약을 눌렀을 때.
    var onPillTap: (() -> Void)?
    /// 아래 '폴더 n개' 줄을 눌렀을 때.
    var onSubtitleTap: (() -> Void)?

    private let pill = UIView().then {
        $0.layer.cornerRadius = 13
        $0.clipsToBounds = true
    }

    private let nameLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textAlignment = .center
    }

    /// 컬렉션임을 알리는 배지. 고르든 안 고르든 색이 같습니다. (#225 에서 쓰는 것과 같은 이미지)
    private let badge = UIImageView(image: Image.collectionBadge).then {
        $0.contentMode = .scaleAspectFit
    }

    private let subtitleContainer = UIView()

    private let subtitleLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.lineBreakMode = .byTruncatingTail
    }

    /// 아래 줄 끝의 꺾쇠.
    ///
    /// `arrowRight` 는 24pt 상자 한가운데에 5x10 짜리 꺾쇠만 들어 있어, 상자째 두면
    /// 글자와 사이가 너무 벌어집니다. 꺾쇠만 보이도록 상자를 잘라 씁니다.
    private let subtitleArrow = UIImageView(image: Image.arrowRight.withRenderingMode(.alwaysTemplate)).then {
        $0.contentMode = .center
        $0.clipsToBounds = true
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.addSubview(pill)
        pill.addSubview(nameLabel)
        pill.addSubview(badge)

        contentView.addSubview(subtitleContainer)
        subtitleContainer.addSubview(subtitleLabel)
        subtitleContainer.addSubview(subtitleArrow)

        // 아래 줄이 알약보다 넓으면 글자만 줄입니다. 꺾쇠는 잘리면 안 됩니다.
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitleArrow.setContentCompressionResistancePriority(.required, for: .horizontal)

        pill.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(26)
        }

        nameLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(10)
            make.centerY.equalToSuperview()
        }

        badge.snp.makeConstraints { make in
            make.leading.equalTo(nameLabel.snp.trailing).offset(4)
            make.trailing.equalToSuperview().offset(-10)
            make.centerY.equalToSuperview()
            make.width.equalTo(15)
            make.height.equalTo(14)
        }

        subtitleContainer.snp.makeConstraints { make in
            make.top.equalTo(pill.snp.bottom).offset(5)
            make.height.equalTo(15)
            make.centerX.equalToSuperview()
            make.width.lessThanOrEqualToSuperview()
            make.bottom.equalToSuperview()
        }

        subtitleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        subtitleArrow.snp.makeConstraints { make in
            make.leading.equalTo(subtitleLabel.snp.trailing).offset(5)
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.equalTo(6)
            make.height.equalTo(11)
        }

        pill.isUserInteractionEnabled = true
        pill.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapPill)))

        subtitleContainer.isUserInteractionEnabled = true
        subtitleContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapSubtitle)))
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func didTapPill() { onPillTap?() }
    @objc private func didTapSubtitle() { onSubtitleTap?() }

    func configure(name: String, subtitle: String, isSelected: Bool) {
        nameLabel.text = name
        subtitleLabel.text = subtitle

        pill.backgroundColor = isSelected ? .gray_600 : .gray_50
        nameLabel.textColor = isSelected ? .white : .gray_200
        subtitleLabel.textColor = isSelected ? .gray_600 : .gray_200
        subtitleArrow.tintColor = isSelected ? .gray_600 : .gray_200
    }
}
