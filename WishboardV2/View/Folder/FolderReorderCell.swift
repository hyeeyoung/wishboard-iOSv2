//
//  FolderReorderCell.swift
//  WishboardV2
//
//  Created by gomin on 3/14/26.
//


import UIKit
import SnapKit
import Then
import Core
import WBNetwork

final class FolderReorderCell: UITableViewCell {

    static let reuseIdentifier = "FolderReorderCell"

    private let iconImageView = UIImageView().then {
        $0.layer.cornerRadius = 20
        $0.clipsToBounds = true
        $0.contentMode = .scaleToFill
        $0.backgroundColor = .gray_50
    }

    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitD2.font
        $0.textColor = .gray_700
    }

    /// 컬렉션일 때만 제목 오른쪽에 붙습니다. 폴더면 띄우지 않습니다.
    private let collectionBadge = UIImageView().then {
        $0.image = Image.collectionBadge
        $0.contentMode = .scaleAspectFit
        $0.isHidden = true
    }

    private let dragIcon = UIImageView().then {
        $0.image = Image.drag
        $0.tintColor = .gray_300
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        addSubview(iconImageView)
        addSubview(titleLabel)
        addSubview(collectionBadge)
        addSubview(dragIcon)

        // 제목이 길어지면 제목만 줄입니다. 뱃지와 손잡이는 잘리면 안 됩니다.
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        collectionBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        iconImageView.snp.makeConstraints {
            $0.leading.equalToSuperview().offset(16)
            $0.centerY.equalToSuperview()
            $0.size.equalTo(40)
        }

        titleLabel.snp.makeConstraints {
            $0.leading.equalTo(iconImageView.snp.trailing).offset(10)
            $0.centerY.equalToSuperview()
        }

        collectionBadge.snp.makeConstraints {
            $0.leading.equalTo(titleLabel.snp.trailing).offset(8)
            $0.centerY.equalTo(titleLabel)
            $0.width.equalTo(15)
            $0.height.equalTo(14)
            $0.trailing.lessThanOrEqualTo(dragIcon.snp.leading).offset(-8)
        }

        dragIcon.snp.makeConstraints {
            $0.trailing.equalToSuperview().offset(-16)
            $0.centerY.equalToSuperview()
            $0.width.height.equalTo(24)
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        // image = nil 만으로는 받아 오던 작업이 취소되지 않습니다.
        iconImageView.cancelImageLoad()
    }
    
    /// 폴더와 컬렉션을 같은 줄로 보여 줍니다.
    ///
    /// 정렬 화면에서는 **`hidden` 을 거르지 않습니다.** 구독이 끝나도 순서는 바꿀 수 있어서,
    /// 담을 수 없는 컬렉션도 그대로 보여 줘야 합니다. (아이템 담는 화면만 숨깁니다)
    func configure(with entry: FolderOrCollectionInfo) {
        titleLabel.text = entry.name
        collectionBadge.isHidden = (entry.type != .collection)

        let thumbnail: String?
        switch entry {
        case .folder(let info): thumbnail = info.thumbnail
        case .collection(let info): thumbnail = info.thumbnail
        case .unknown: thumbnail = nil
        }

        if let thumbnail {
            iconImageView.loadImage(from: thumbnail)
        } else {
            // 썸네일이 없습니다. 앞 줄의 이미지가 남지 않도록 정리합니다.
            iconImageView.cancelImageLoad()
        }
    }
}
