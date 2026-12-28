//
//  FolderSelectTableViewCell.swift
//  WishboardV2
//
//  Created by gomin on 8/25/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

/// 폴더 선택 시트에 그릴 한 줄.
///
/// 폴더 목록에는 폴더와 컬렉션이 섞여 오고, **둘의 ID 는 서로 다른 번호 체계**입니다.
/// 폴더 3번과 컬렉션 3번은 다른 것이라, 선택 상태를 ID 만으로 비교하면 엉뚱한 줄이 켜집니다.
/// 그래서 종류를 항상 함께 들고 다닙니다.
struct FolderSelectRow {

    enum Kind {
        case folder
        case collection
    }

    let kind: Kind
    let id: Int
    let name: String
    let thumbnail: String?
    /// 컬렉션 안의 폴더면 true 입니다. 한 칸 들여써서 그립니다.
    let isNested: Bool

    init(kind: Kind, id: Int, name: String, thumbnail: String?, isNested: Bool = false) {
        self.kind = kind
        self.id = id
        self.name = name
        self.thumbnail = thumbnail
        self.isNested = isNested
    }
}

final class FolderSelectTableViewCell: UITableViewCell {

    static let identifier = "FolderSelectTableViewCell"

    /// 컬렉션 안의 폴더를 들여쓰는 폭. 목업(375pt 기준)에서 썸네일이 16 -> 36 으로 밀려 있습니다.
    static let nestedIndent: CGFloat = 20

    // MARK: - Views
    private let folderImg = UIImageView().then {
        $0.backgroundColor = .black_05
        $0.layer.cornerRadius = 20
        $0.contentMode = .scaleAspectFill
        $0.clipsToBounds = true
    }

    private let titleLabel = UILabel().then {
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitD2)
        $0.textColor = .gray_700
    }

    /// 선택 여부에 따라 이미지만 바뀌고, 아이콘 자리는 항상 보입니다.
    /// 컬렉션 줄에서는 대신 `chevron` 이 그 자리를 씁니다.
    private let checkBtn = UIImageView().then {
        $0.image = Image.circle24
        $0.contentMode = .scaleAspectFit
    }

    /// 컬렉션 줄에서 썸네일 자리에 들어가는 그림.
    ///
    /// 컬렉션은 썸네일이 없습니다. 서버도 `thumbnail` 을 `null` 로 내려 줍니다.
    /// 빈 동그라미 대신 컬렉션임을 알리는 그림을 가운데 둡니다.
    private let collectionGlyph = UIImageView().then {
        $0.image = Image.collectionBadge
        $0.contentMode = .scaleAspectFit
        $0.isHidden = true
    }

    /// 컬렉션을 접고 펴는 셰브론. 컬렉션 줄에서만 보입니다.
    private let chevron = UIImageView().then {
        $0.image = Image.chevronDown24
        $0.contentMode = .scaleAspectFit
        $0.isHidden = true
    }

    /// 들여쓰기 때문에 매번 값이 바뀌는 제약입니다.
    private var folderImgLeadingConstraint: Constraint?

    // MARK: - Life Cycle
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        // image = nil 만으로는 받아 오던 작업이 취소되지 않습니다.
        folderImg.cancelImageLoad()
        folderImg.image = nil
        titleLabel.text = nil
    }

    private func setupView() {
        // 기본 셀 설정
        contentView.addSubview(folderImg)
        contentView.addSubview(titleLabel)
        contentView.addSubview(checkBtn)
        contentView.addSubview(chevron)
        folderImg.addSubview(collectionGlyph)

        // Thumbnail 설정
        folderImg.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.width.height.equalTo(40)
            folderImgLeadingConstraint = make.leading.equalToSuperview().offset(16).constraint
        }

        // 40 짜리 동그라미 한가운데에 그림만 올립니다. (목업에서 지름의 0.42)
        collectionGlyph.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.equalTo(17)
            make.height.equalTo(16)
        }

        // titleLabel 설정
        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(folderImg.snp.trailing).offset(10)
            make.centerY.equalToSuperview()
        }

        // checkBtn 설정
        checkBtn.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.trailing.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
        }

        // 셰브론은 체크 자리를 그대로 씁니다. (컬렉션은 고를 수 없어 둘이 함께 보일 일이 없습니다)
        chevron.snp.makeConstraints { make in
            make.edges.equalTo(checkBtn)
        }
    }

    /// - Parameters:
    ///   - isSelected: 폴더 줄에서만 뜻이 있습니다.
    ///   - isExpanded: 컬렉션 줄에서만 뜻이 있습니다.
    func configure(with row: FolderSelectRow, isSelected: Bool, isExpanded: Bool) {
        titleLabel.text = row.name

        folderImgLeadingConstraint?.update(offset: 16 + (row.isNested ? Self.nestedIndent : 0))
        // 들여쓴 줄은 구분선도 썸네일에 맞춰 들어갑니다.
        separatorInset = UIEdgeInsets(top: 0, left: row.isNested ? Self.nestedIndent + 16 : 0, bottom: 0, right: 0)

        switch row.kind {
        case .folder:
            // 컬렉션 자체는 고를 수 없으니, 라디오는 폴더 줄에만 둡니다.
            checkBtn.isHidden = false
            chevron.isHidden = true
            checkBtn.image = isSelected ? Image.checkGreenCircle24 : Image.circle24

            collectionGlyph.isHidden = true
            folderImg.backgroundColor = .black_05
            folderImg.loadImage(from: row.thumbnail ?? "")
        case .collection:
            checkBtn.isHidden = true
            chevron.isHidden = false
            chevron.image = isExpanded ? Image.chevronUp24 : Image.chevronDown24

            // 썸네일을 받아 오지 않습니다. **종류로 가릅니다.**
            // 서버가 `null` 을 주기로 했지만, 혹시 값이 와도 컬렉션은 그림으로 그립니다.
            folderImg.cancelImageLoad()
            folderImg.image = nil
            folderImg.backgroundColor = .gray_50
            collectionGlyph.isHidden = false
        }
    }
}
