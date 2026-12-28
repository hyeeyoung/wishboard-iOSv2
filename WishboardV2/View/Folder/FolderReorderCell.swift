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

    /// 컬렉션 줄에서 썸네일 자리에 들어가는 그림.
    ///
    /// 컬렉션은 썸네일을 쓰지 않습니다. 빈 동그라미 대신 컬렉션임을 알리는 그림을
    /// 가운데 둡니다. 전에는 제목 오른쪽에 작은 뱃지를 붙였는데, 그 자리는 비웁니다.
    private let collectionGlyph = UIImageView().then {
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
        iconImageView.addSubview(collectionGlyph)
        addSubview(titleLabel)
        addSubview(dragIcon)

        // 제목이 길어지면 제목만 줄입니다. 손잡이는 잘리면 안 됩니다.
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        iconImageView.snp.makeConstraints {
            $0.leading.equalToSuperview().offset(16)
            $0.centerY.equalToSuperview()
            $0.size.equalTo(40)
        }

        // 40 짜리 동그라미 한가운데에 그림만 올립니다. (목업에서 지름의 0.42)
        collectionGlyph.snp.makeConstraints {
            $0.center.equalToSuperview()
            $0.width.equalTo(17)
            $0.height.equalTo(16)
        }

        titleLabel.snp.makeConstraints {
            $0.leading.equalTo(iconImageView.snp.trailing).offset(10)
            $0.centerY.equalToSuperview()
            // 뱃지가 막아 주던 자리라, 제목이 손잡이를 밀고 들어가지 않게 직접 막습니다.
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
        iconImageView.image = nil
    }
    
    /// 폴더와 컬렉션을 같은 줄로 보여 줍니다.
    ///
    /// 정렬 화면에서는 **`hidden` 을 거르지 않습니다.** 구독이 끝나도 순서는 바꿀 수 있어서,
    /// 담을 수 없는 컬렉션도 그대로 보여 줘야 합니다. (아이템 담는 화면만 숨깁니다)
    func configure(with entry: FolderOrCollectionInfo) {
        titleLabel.text = entry.name

        // 썸네일을 받아 올지 **종류로 가릅니다.** 컬렉션은 값이 와도 그림으로 그립니다.
        switch entry {
        case .folder(let info):
            collectionGlyph.isHidden = true

            if let thumbnail = info.thumbnail {
                iconImageView.loadImage(from: thumbnail)
            } else {
                // 썸네일이 없습니다. 앞 줄의 이미지가 남지 않도록 정리합니다.
                iconImageView.cancelImageLoad()
                iconImageView.image = nil
            }

        case .collection:
            collectionGlyph.isHidden = false
            iconImageView.cancelImageLoad()
            iconImageView.image = nil

        case .unknown:
            // 모르는 종류에 컬렉션 그림을 씌우면 거짓말이 됩니다. 빈 동그라미로 둡니다.
            collectionGlyph.isHidden = true
            iconImageView.cancelImageLoad()
            iconImageView.image = nil
        }
    }
}
