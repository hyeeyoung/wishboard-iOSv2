//
//  FolderCollectionViewCell.swift
//  Share Extension
//
//  Created by gomin on 8/25/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import WBNetwork
import Core

/// 링크 공유 폴더 목록의 한 칸.
///
/// 폴더는 대표 사진 한 장, 컬렉션은 안의 폴더 사진을 모은 2x2 격자를 보여 줍니다.
/// 이름은 사진 **아래**에 두고, 고른 칸만 사진을 어둡게 덮고 체크를 올립니다.
final class FolderCollectionViewCell: UICollectionViewCell {

    public static let reuseIdentifier = "FolderCollectionViewCell"

    /// 사진 한 변. 목업(375pt 기준)에서 잰 값입니다.
    static let thumbnailSize: CGFloat = 72
    /// 사진 아래 이름까지의 간격
    private static let labelTopSpacing: CGFloat = 10
    /// 이름과 그 아래 보조 문구 사이의 간격
    private static let subLabelSpacing: CGFloat = 4
    /// 12pt 글씨 한 줄 높이
    private static let lineHeight: CGFloat = 14

    /// 한 칸 전체 크기. 보조 문구(컬렉션의 '폴더 n개') 자리까지 늘 잡아 둡니다.
    ///
    /// 폴더만 있는 목록에서도 높이가 같아야, 컬렉션에 들어갔다 나올 때 목록이 들썩이지 않습니다.
    static var itemSize: CGSize {
        CGSize(width: thumbnailSize,
               height: thumbnailSize + labelTopSpacing + lineHeight + subLabelSpacing + lineHeight)
    }

    // MARK: - Views
    private let thumbnailContainer = UIView().then {
        $0.layer.cornerRadius = 10
        $0.clipsToBounds = true
        $0.backgroundColor = .black_05
    }
    private let folderThumbnailImg = UIImageView().then {
        $0.contentMode = .scaleAspectFill
        $0.clipsToBounds = true
    }
    /// 컬렉션일 때만 쓰는 2x2 격자. 폴더 사진과 같은 정사각형 자리를 그대로 씁니다.
    private let collectionGridView = ShareCollectionThumbnailGridView().then {
        $0.isHidden = true
    }
    /// 고른 칸을 어둡게 덮습니다. 고르지 않은 칸은 사진을 그대로 보여 줍니다.
    private let dimmedView = UIView().then {
        $0.backgroundColor = .black_55
        $0.isHidden = true
    }
    private let selectedCheckImg = UIImageView().then {
        $0.image = Image.checkWhite
        $0.contentMode = .scaleAspectFit
        $0.isHidden = true
    }
    /// 이름과 '들어가기' 셰브론을 한 덩어리로 묶어 가운데에 둡니다.
    private let nameStack = UIStackView().then {
        $0.axis = .horizontal
        $0.alignment = .center
        $0.spacing = 2
    }
    private let folderNameLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_300
        $0.numberOfLines = 1
        $0.lineBreakMode = .byTruncatingTail
        $0.textAlignment = .center
    }
    /// 컬렉션에만 붙는 '>'. 눌러서 안으로 들어갈 수 있다는 표시입니다.
    ///
    /// `arrowRight` 는 24pt 상자 한가운데에 5x10 짜리 꺾쇠만 들어 있습니다.
    /// `scaleAspectFit` 으로 두면 **빈 여백까지 같이 줄어들어** 꺾쇠가 3x6 쯤으로
    /// 쪼그라듭니다. 줄이지 말고 상자를 잘라, 꺾쇠를 원래 크기로 보여 줍니다.
    private let enterChevron = UIImageView().then {
        $0.image = Image.arrowRight.withTintColor(.gray_300, renderingMode: .alwaysOriginal)
        $0.contentMode = .center
        $0.clipsToBounds = true
        $0.isHidden = true
    }
    /// 컬렉션에만 쓰는 둘째 줄. '폴더 n개' 또는 고른 폴더 이름.
    private let subLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_300
        $0.numberOfLines = 1
        $0.lineBreakMode = .byTruncatingTail
        $0.textAlignment = .center
        $0.isHidden = true
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        setupViews()
        setupConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        // image = nil 만으로는 받아 오던 작업이 취소되지 않아, 재사용된 칸에 뒤늦게 그려집니다.
        folderThumbnailImg.cancelImageLoad()
        collectionGridView.prepareForReuse()
        folderNameLabel.text = nil
        subLabel.text = nil
    }

    private func setupViews() {
        contentView.addSubview(thumbnailContainer)
        thumbnailContainer.addSubview(folderThumbnailImg)
        thumbnailContainer.addSubview(collectionGridView)
        thumbnailContainer.addSubview(dimmedView)
        thumbnailContainer.addSubview(selectedCheckImg)

        nameStack.addArrangedSubview(folderNameLabel)
        nameStack.addArrangedSubview(enterChevron)
        contentView.addSubview(nameStack)
        contentView.addSubview(subLabel)
    }

    private func setupConstraints() {
        thumbnailContainer.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(thumbnailContainer.snp.width)
        }
        folderThumbnailImg.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        collectionGridView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        dimmedView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        selectedCheckImg.snp.makeConstraints { make in
            make.width.height.equalTo(28)
            make.center.equalToSuperview()
        }
        nameStack.snp.makeConstraints { make in
            make.top.equalTo(thumbnailContainer.snp.bottom).offset(Self.labelTopSpacing)
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
            make.height.equalTo(Self.lineHeight)
        }
        // 꺾쇠 그림만큼만 자릅니다. 앱의 컬렉션 칩(`CollectionChipCell`) 과 같은 크기입니다.
        enterChevron.snp.makeConstraints { make in
            make.width.equalTo(6)
            make.height.equalTo(11)
        }
        subLabel.snp.makeConstraints { make in
            make.top.equalTo(nameStack.snp.bottom).offset(Self.subLabelSpacing)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(Self.lineHeight)
        }
    }

    // MARK: - 그리기

    /// 폴더 한 칸.
    func configure(folder: ShareFolder, isSelected: Bool) {
        collectionGridView.isHidden = true
        collectionGridView.prepareForReuse()
        folderThumbnailImg.isHidden = false
        folderThumbnailImg.loadImage(from: folder.thumbnail ?? "")

        folderNameLabel.text = folder.name
        enterChevron.isHidden = true
        subLabel.isHidden = true
        subLabel.text = nil

        applySelectedState(isSelected)
    }

    /// 컬렉션 한 칸.
    ///
    /// - Parameter selectedFolderName: 이 컬렉션 안에서 고른 폴더 이름. 고른 것이 없으면 nil.
    ///   고른 것이 있으면 둘째 줄이 '폴더 n개' 대신 그 **폴더 이름**으로 바뀝니다.
    func configure(collection: ShareCollection, selectedFolderName: String?) {
        folderThumbnailImg.isHidden = true
        folderThumbnailImg.cancelImageLoad()
        collectionGridView.isHidden = false
        collectionGridView.configure(thumbnails: collection.folders.map { $0.thumbnail })

        folderNameLabel.text = collection.name
        enterChevron.isHidden = false
        subLabel.isHidden = false

        if let selectedFolderName = selectedFolderName {
            // 이름만 둡니다. 초록 글씨와 알약의 선택 표시가 이미 고른 상태를 말해 주어서,
            // '선택됨' 까지 붙이면 긴 폴더 이름이 그만큼 일찍 잘립니다.
            subLabel.text = selectedFolderName
            subLabel.textColor = .green_700
        } else {
            subLabel.text = "폴더 \(collection.folders.count)개"
            subLabel.textColor = .gray_300
        }

        applySelectedState(selectedFolderName != nil)
    }

    /// 고른 칸은 사진을 어둡게 덮고 이름을 진하게, 아닌 칸은 사진 그대로에 회색 이름입니다.
    private func applySelectedState(_ isSelected: Bool) {
        dimmedView.isHidden = !isSelected
        selectedCheckImg.isHidden = !isSelected

        folderNameLabel.font = isSelected ? TypoStyle.SuitH5.font : TypoStyle.SuitB5.font
        folderNameLabel.textColor = isSelected ? .gray_700 : .gray_300
        enterChevron.image = Image.arrowRight
            .withTintColor(isSelected ? .gray_700 : .gray_300, renderingMode: .alwaysOriginal)
    }
}

// MARK: - 컬렉션 2x2 격자

/// 컬렉션 한 칸에 들어가는 2x2 사진 격자.
///
/// 폴더 탭의 격자와 달리 칸 사이를 띄우지 않습니다. 72pt 짜리 작은 자리라
/// 간격을 주면 사진이 너무 작아집니다.
final class ShareCollectionThumbnailGridView: UIView {

    private static let tileCount = 4

    private let tiles: [UIImageView]

    override init(frame: CGRect) {
        tiles = (0..<Self.tileCount).map { _ in
            UIImageView().then {
                $0.contentMode = .scaleAspectFill
                $0.clipsToBounds = true
                $0.backgroundColor = .gray_100
            }
        }
        super.init(frame: frame)

        tiles.forEach { addSubview($0) }
        setupConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupConstraints() {
        // 칸 크기는 정하지 않고 네 칸이 자리를 반씩 나눠 갖게 둡니다.
        // 바깥 자리가 정사각형이라 칸도 따라서 정사각형이 됩니다.
        tiles[0].snp.makeConstraints { make in
            make.top.leading.equalToSuperview()
        }
        tiles[1].snp.makeConstraints { make in
            make.top.trailing.equalToSuperview()
            make.leading.equalTo(tiles[0].snp.trailing)
            make.width.height.equalTo(tiles[0])
        }
        tiles[2].snp.makeConstraints { make in
            make.leading.bottom.equalToSuperview()
            make.top.equalTo(tiles[0].snp.bottom)
            make.width.height.equalTo(tiles[0])
        }
        tiles[3].snp.makeConstraints { make in
            make.trailing.bottom.equalToSuperview()
            make.top.equalTo(tiles[1].snp.bottom)
            make.leading.equalTo(tiles[2].snp.trailing)
            make.width.height.equalTo(tiles[0])
        }
    }

    /// 안의 폴더 사진을 앞에서부터 채우고, 남는 칸은 빈칸으로 둡니다.
    func configure(thumbnails: [String?]) {
        for (index, tile) in tiles.enumerated() {
            guard index < thumbnails.count else {
                tile.cancelImageLoad()
                tile.image = nil
                continue
            }
            // 폴더는 있는데 대표 사진이 없으면 W 플레이스홀더를 보여 줍니다.
            if let thumbnail = thumbnails[index] {
                tile.loadImage(from: thumbnail, placeholder: Image.logoIcon.withTintColor(.white_10))
            } else {
                tile.cancelImageLoad(placeholder: Image.logoIcon.withTintColor(.white_10))
            }
        }
    }

    func prepareForReuse() {
        tiles.forEach {
            $0.cancelImageLoad()
            $0.image = nil
        }
    }
}
