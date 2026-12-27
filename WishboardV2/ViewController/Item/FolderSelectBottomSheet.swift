//
//  FolderSelectBottomSheet.swift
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

/// 시트가 들고 있는 묶음 하나.
///
/// 컬렉션은 안의 폴더를 함께 들고 있다가, 펼쳤을 때만 목록에 끼워 넣습니다.
/// 하위 폴더는 컬렉션과 같이 내려오므로 펼칠 때 따로 받아 올 것이 없습니다.
private enum FolderSelectEntry {
    case folder(FolderSelectRow)
    case collection(row: FolderSelectRow, children: [FolderSelectRow])
}

final class FolderSelectBottomSheet: UIView {

    /// 시트 높이. 화면 높이의 2/3을 차지합니다.
    static let heightRatio: CGFloat = 2.0 / 3.0


    // MARK: - UI Components
    private let titleLabel = UILabel().then {
        $0.text = Title.folder
        $0.font = TypoStyle.SuitH3.font
        $0.textAlignment = .center
    }
    private let closeButton = UIButton(type: .system).then {
        $0.setImage(Image.quit, for: .normal)
        $0.tintColor = .gray_700
    }
    public var folderTableView = UITableView(frame: .zero)
    public let emptyLabel = UILabel().then {
        $0.text = EmptyMessage.folder
        $0.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        $0.textColor = .gray_200
        $0.numberOfLines = 0
        $0.textAlignment = .center
        $0.isHidden = true
    }

    // MARK: - Properties
    private var cancellables = Set<AnyCancellable>()

    var onClose: (() -> Void)?
    /// 폴더를 골랐을 때. 이미 지정된 폴더를 다시 고르면 `nil` 이 전달되어 해제를 뜻합니다.
    var selectAction: ((Int?, String?) -> Void)?

    /// 높이 제약. `configure` 가 여러 번 불려도 한 번만 겁니다.
    private var heightConstraint: Constraint?
    /// 지금 지정되어 있는 **폴더** ID 입니다. 컬렉션은 고를 수 없어 여기 들어오지 않습니다.
    public var selectedFolderId: Int? {
        didSet {
            DispatchQueue.main.async {
                // 컬렉션 안의 폴더가 지정되어 있으면, 그 폴더가 보이도록 컬렉션을 펼쳐 둡니다.
                self.expandCollectionContainingSelectedFolder()
                self.rebuildRows()
                self.folderTableView.reloadData()
            }
        }
    }
    private var selectedFolder: String?
    /// 폴더와 컬렉션이 섞인 원본 묶음.
    private var entries: [FolderSelectEntry] = []
    /// 펼쳐 둔 컬렉션의 ID.
    private var expandedCollectionIds: Set<Int> = []
    /// 지금 화면에 보이는 줄. `entries` 와 펼침 상태로 만듭니다.
    private var rows: [FolderSelectRow] = []

    // MARK: - Initializer
    override init(frame: CGRect) {
        super.init(frame: frame)

        folderTableView.register(FolderSelectTableViewCell.self, forCellReuseIdentifier: FolderSelectTableViewCell.identifier)
        folderTableView.dataSource = self
        folderTableView.delegate = self
        folderTableView.separatorInset = .zero
        folderTableView.separatorColor = .gray_100
        folderTableView.backgroundColor = .white

        setupView()
        setupConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup View
    private func setupView() {
        backgroundColor = .white
        layer.cornerRadius = 20
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        addSubview(titleLabel)
        addSubview(closeButton)
        addSubview(folderTableView)
        addSubview(emptyLabel)

        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
    }

    private func setupConstraints() {

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.centerX.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().offset(-16)
        }

        folderTableView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.leading.trailing.bottom.equalToSuperview()
        }

        emptyLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
    }

    @objc private func closeButtonTapped() {
        onClose?()
    }


    // MARK: - Public Methods

    /// 폴더만 있는 목록. (아이템 등록·수정 화면)
    func configure(with folders: [FolderListResponse]) {
        let entries: [FolderSelectEntry] = folders.compactMap { folder in
            guard let id = folder.id else { return nil }
            return .folder(FolderSelectRow(kind: .folder,
                                           id: id,
                                           name: folder.folderName ?? "",
                                           thumbnail: folder.folderThumbnail))
        }
        apply(entries)
    }

    /// 폴더와 컬렉션이 섞인 목록. (아이템 상세 화면)
    ///
    /// 구독이 끝나면 컬렉션과 그 안의 폴더에 `hidden` 이 붙어 **내려오기는 합니다.**
    /// 여기는 아이템을 담는 자리라 담을 수 없는 것은 아예 숨깁니다.
    func configure(with infos: [FolderOrCollectionInfo]) {
        let entries: [FolderSelectEntry] = infos.compactMap { info in
            guard !info.hidden else { return nil }

            switch info {
            case .folder(let folder):
                guard let id = folder.id else { return nil }
                return .folder(FolderSelectRow(kind: .folder,
                                               id: id,
                                               name: folder.name ?? "",
                                               thumbnail: folder.thumbnail))
            case .collection(let collection):
                guard let id = collection.id else { return nil }
                let children: [FolderSelectRow] = (collection.folders ?? []).compactMap { folder in
                    guard !(folder.hidden ?? false), let folderId = folder.id else { return nil }
                    return FolderSelectRow(kind: .folder,
                                           id: folderId,
                                           name: folder.name ?? "",
                                           thumbnail: folder.thumbnail,
                                           isNested: true)
                }
                let row = FolderSelectRow(kind: .collection,
                                          id: id,
                                          name: collection.name ?? "",
                                          thumbnail: collection.thumbnail)
                return .collection(row: row, children: children)
            case .unknown:
                // 모르는 종류는 그리지 않습니다.
                return nil
            }
        }
        apply(entries)
    }

    // MARK: - Private Methods

    private func apply(_ entries: [FolderSelectEntry]) {
        if heightConstraint == nil {
            self.snp.makeConstraints { make in
                heightConstraint = make.height.equalToSuperview()
                    .multipliedBy(FolderSelectBottomSheet.heightRatio).constraint
            }
        }

        self.entries = entries
        // 목록이 새로 오면 사라진 컬렉션의 펼침 상태는 버립니다.
        let collectionIds = Set(entries.compactMap { entry -> Int? in
            if case .collection(let row, _) = entry { return row.id }
            return nil
        })
        self.expandedCollectionIds.formIntersection(collectionIds)
        self.expandCollectionContainingSelectedFolder()
        self.rebuildRows()

        self.emptyLabel.isHidden = !(entries.isEmpty)
        self.folderTableView.reloadData()
    }

    /// 펼침 상태에 맞춰 보이는 줄을 다시 만듭니다.
    private func rebuildRows() {
        var result: [FolderSelectRow] = []
        for entry in entries {
            switch entry {
            case .folder(let row):
                result.append(row)
            case .collection(let row, let children):
                result.append(row)
                if expandedCollectionIds.contains(row.id) {
                    result.append(contentsOf: children)
                }
            }
        }
        rows = result
    }

    /// 지정된 폴더가 컬렉션 안에 있으면 그 컬렉션을 펼칩니다.
    ///
    /// 폴더 ID 는 최상위든 컬렉션 안이든 폴더끼리 겹치지 않아, 자식 중에서 찾으면 됩니다.
    private func expandCollectionContainingSelectedFolder() {
        guard let selectedFolderId else { return }
        for entry in entries {
            guard case .collection(let row, let children) = entry else { continue }
            if children.contains(where: { $0.id == selectedFolderId }) {
                expandedCollectionIds.insert(row.id)
            }
        }
    }

    /// 몇 번째 묶음인지와 그 묶음의 첫 줄이 몇 번째 줄인지를 찾습니다.
    private func entry(forRowAt rowIndex: Int) -> FolderSelectEntry? {
        var cursor = 0
        for entry in entries {
            switch entry {
            case .folder:
                if cursor == rowIndex { return entry }
                cursor += 1
            case .collection(let row, let children):
                if cursor == rowIndex { return entry }
                cursor += 1
                if expandedCollectionIds.contains(row.id) {
                    if rowIndex < cursor + children.count { return entry }
                    cursor += children.count
                }
            }
        }
        return nil
    }
}

// MARK: - TableView Delegate
extension FolderSelectBottomSheet: UITableViewDelegate, UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = tableView.dequeueReusableCell(withIdentifier: FolderSelectTableViewCell.identifier, for: indexPath)
        guard let cell = dequeued as? FolderSelectTableViewCell,
              rows.indices.contains(indexPath.item) else {
            return dequeued
        }
        let row = rows[indexPath.item]

        // 폴더 ID 와 컬렉션 ID 는 번호 체계가 달라, 종류까지 같아야 선택으로 봅니다.
        let isSelected = row.kind == .folder && selectedFolderId == row.id
        let isExpanded = row.kind == .collection && expandedCollectionIds.contains(row.id)
        cell.configure(with: row, isSelected: isSelected, isExpanded: isExpanded)

        cell.selectionStyle = .none
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return 56
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {

        guard rows.indices.contains(indexPath.item) else { return }
        let row = rows[indexPath.item]

        switch row.kind {
        case .collection:
            toggleCollection(row, at: indexPath, in: tableView)
        case .folder:
            // 이미 지정된 폴더를 다시 고르면 해제합니다.
            if selectedFolderId == row.id {
                self.selectedFolderId = nil
                self.selectedFolder = nil
                selectAction?(nil, nil)
                return
            }

            self.selectedFolderId = row.id
            self.selectedFolder = row.name
            selectAction?(row.id, row.name)
        }
    }

    /// 컬렉션을 접거나 펼칩니다. 컬렉션 자체는 고를 수 없어, 줄을 누르면 이 동작만 합니다.
    private func toggleCollection(_ row: FolderSelectRow, at indexPath: IndexPath, in tableView: UITableView) {
        guard case .collection(_, let children)? = entry(forRowAt: indexPath.item) else { return }

        let wasExpanded = expandedCollectionIds.contains(row.id)
        if wasExpanded {
            expandedCollectionIds.remove(row.id)
        } else {
            expandedCollectionIds.insert(row.id)
        }
        rebuildRows()

        // 빈 컬렉션은 여닫아도 줄 수가 그대로라 셰브론만 바꿉니다.
        guard !children.isEmpty else {
            tableView.reloadRows(at: [indexPath], with: .none)
            return
        }

        let childPaths = (1...children.count).map { IndexPath(row: indexPath.row + $0, section: indexPath.section) }
        tableView.performBatchUpdates {
            if wasExpanded {
                tableView.deleteRows(at: childPaths, with: .fade)
            } else {
                tableView.insertRows(at: childPaths, with: .fade)
            }
            tableView.reloadRows(at: [indexPath], with: .none)
        }
    }
}
