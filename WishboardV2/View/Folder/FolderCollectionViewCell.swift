//
//  FolderCollectionViewCell.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import WBNetwork
import Core

final class FolderCollectionViewCell: UICollectionViewCell {
    
    static let reuseIdentifier = "FolderCollectionViewCell"
    
    // MARK: - Views
    private let folderThumbnailImg = UIImageView().then {
        $0.contentMode = .scaleAspectFill
        $0.layer.cornerRadius = 10
        $0.clipsToBounds = true
        $0.backgroundColor = .black_04
    }
    /// 컬렉션일 때만 쓰는 2x2 격자. 폴더 썸네일과 같은 정사각형 자리를 그대로 씁니다.
    private let collectionGridView = CollectionThumbnailGridView().then {
        $0.isHidden = true
    }
    private let folderNameLabel = UILabel().then {
        $0.text = "폴더이름"
        $0.font = TypoStyle.SuitB2.font
        $0.textColor = .gray_700
        $0.numberOfLines = 2
        $0.lineBreakMode = .byTruncatingTail
    }
    private let itemCountLabel = UILabel().then {
        $0.text = "12 아이템"
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_300
        $0.numberOfLines = 1
        $0.lineBreakMode = .byTruncatingTail
    }
    private let etcBtn = UIButton().then {
        $0.setImage(Image.more, for: .normal)
    }
    
    // MARK: - Properties
    var etcButtonAction: (() -> Void)?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        setupViews()
        setupConstraints()
        setupActions()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        folderNameLabel.text = nil
        itemCountLabel.text = nil
        // 받아 오던 이미지를 취소하지 않으면 재사용된 셀에 뒤늦게 그려집니다.
        folderThumbnailImg.cancelImageLoad(placeholder: Image.logoIcon.withTintColor(.gray_100))
        collectionGridView.prepareForReuse()
        // 컬렉션 자리에 폴더가 들어오는 재사용도 있어, 어느 쪽을 보여 줄지는 매번 다시 정합니다.
        showGrid(false)
    }
    
    private func setupViews() {
        contentView.addSubview(folderThumbnailImg)
        contentView.addSubview(collectionGridView)
        contentView.addSubview(folderNameLabel)
        contentView.addSubview(itemCountLabel)
        contentView.addSubview(etcBtn)
    }
    
    private func setupConstraints() {
        folderThumbnailImg.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(folderThumbnailImg.snp.width)
        }
        collectionGridView.snp.makeConstraints { make in
            make.edges.equalTo(folderThumbnailImg)
        }
        folderNameLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.trailing.lessThanOrEqualTo(etcBtn.snp.leading).offset(-4.5)
            make.top.equalTo(folderThumbnailImg.snp.bottom).offset(10)
        }
        itemCountLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.top.equalTo(folderNameLabel.snp.bottom).offset(6)
            make.bottom.lessThanOrEqualToSuperview().offset(-16)
        }
        etcBtn.snp.makeConstraints { make in
            make.width.height.equalTo(24)
            make.trailing.equalTo(folderThumbnailImg)
            make.top.equalTo(folderThumbnailImg.snp.bottom)
        }
    }
    
    private func setupActions() {
        etcBtn.addTarget(self, action: #selector(etcButtonTapped), for: .touchUpInside)
    }
    
    func configure(with folder: FolderListResponse) {
        showGrid(false)
        configureFolderThumbnail(folder.folderThumbnail)
        configureFolderName(folder.folderName)
        configureItemCount(folder.itemCount)
    }

    /// 폴더 탭의 한 칸. 폴더와 컬렉션이 섞여 오므로 종류에 따라 다르게 그립니다.
    ///
    /// - 폴더: 대표 사진 한 장과 `{n} 아이템`
    /// - 컬렉션: 안의 폴더 대표 사진을 모은 2x2 격자와 `{n} 폴더`
    func configure(with entry: FolderOrCollection) {
        switch entry {
        case .folder(let folder):
            showGrid(false)
            // 폴더의 `thumbnails` 는 항상 한 칸이고, 사진이 없으면 그 칸이 nil 입니다.
            configureFolderThumbnail(folder.thumbnails?.first ?? nil)
            configureFolderName(folder.name)
            configureItemCount(folder.itemCount)
        case .collection(let collection):
            showGrid(true)
            collectionGridView.configure(thumbnails: collection.thumbnails ?? [])
            configureFolderName(collection.name)
            configureFolderCount(collection.folderCount)
        case .unknown:
            // 아직 모르는 종류입니다. 목록이 깨지지 않게 빈 칸으로 둡니다.
            showGrid(false)
            configureFolderThumbnail(nil)
            folderNameLabel.text = nil
            itemCountLabel.text = nil
        }
    }

    /// 컬렉션 격자와 폴더 썸네일 중 한쪽만 보여 줍니다.
    private func showGrid(_ showsGrid: Bool) {
        collectionGridView.isHidden = !showsGrid
        folderThumbnailImg.isHidden = showsGrid
    }
    
    private func configureFolderThumbnail(_ url: String?) {
        if let url = url {
            folderThumbnailImg.loadImage(from: url, placeholder: Image.logoIcon.withTintColor(.gray_100))
        } else {
            folderThumbnailImg.cancelImageLoad(placeholder: Image.logoIcon.withTintColor(.gray_100))
        }
    }
    
    private func configureFolderName(_ name: String?) {
        if let name = name {
            folderNameLabel.text = name
        }
    }
    
    private func configureItemCount(_ count: Int?) {
        if let count = count {
            itemCountLabel.text = "\(count) 아이템"
        }
    }

    /// 컬렉션은 담긴 아이템이 아니라 **안의 폴더 개수**를 보여 줍니다.
    private func configureFolderCount(_ count: Int?) {
        itemCountLabel.text = "\(count ?? 0) 폴더"
    }
    
    @objc private func etcButtonTapped() {
        etcButtonAction?()
    }
}

// MARK: - 컬렉션 2x2 격자

/// 컬렉션 한 칸에 들어가는 2x2 썸네일 격자.
///
/// 칸은 늘 네 개이고, 서버가 준 썸네일 수만큼만 채웁니다.
/// - 사진이 있으면 사진
/// - 폴더는 있는데 대표 사진이 없으면(= 배열의 그 칸이 nil) W 플레이스홀더
/// - 폴더 자체가 없는 칸은 흰 빈칸
final class CollectionThumbnailGridView: UIView {

    /// 칸 사이 간격. 목업(375 기준)에서 잰 값입니다.
    private static let spacing: CGFloat = 8
    private static let tileCount = 4

    private let tiles: [CollectionThumbnailTileView]

    override init(frame: CGRect) {
        tiles = (0..<Self.tileCount).map { _ in CollectionThumbnailTileView() }
        super.init(frame: frame)

        tiles.forEach { addSubview($0) }
        setupConstraints()
        prepareForReuse()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupConstraints() {
        let spacing = Self.spacing

        // 칸 크기는 정하지 않고 네 칸이 간격을 두고 자리를 나눠 갖게 둡니다.
        // 바깥 자리가 정사각형이라 칸도 따라서 정사각형이 됩니다.
        tiles[0].snp.makeConstraints { make in
            make.top.leading.equalToSuperview()
        }
        tiles[1].snp.makeConstraints { make in
            make.top.trailing.equalToSuperview()
            make.leading.equalTo(tiles[0].snp.trailing).offset(spacing)
            make.width.height.equalTo(tiles[0])
        }
        tiles[2].snp.makeConstraints { make in
            make.leading.bottom.equalToSuperview()
            make.top.equalTo(tiles[0].snp.bottom).offset(spacing)
            make.width.height.equalTo(tiles[0])
        }
        tiles[3].snp.makeConstraints { make in
            make.trailing.bottom.equalToSuperview()
            make.top.equalTo(tiles[1].snp.bottom).offset(spacing)
            make.leading.equalTo(tiles[2].snp.trailing).offset(spacing)
            make.width.height.equalTo(tiles[0])
        }
    }

    /// 서버가 준 썸네일을 앞에서부터 채우고, 남는 칸은 빈칸으로 둡니다.
    ///
    /// - Parameter thumbnails: 최대 네 칸. 폴더가 넷보다 적으면 그만큼만 옵니다.
    func configure(thumbnails: [String?]) {
        for (index, tile) in tiles.enumerated() {
            guard index < thumbnails.count else {
                tile.configureAsEmpty()
                continue
            }
            tile.configure(thumbnail: thumbnails[index])
        }
    }

    func prepareForReuse() {
        tiles.forEach { $0.configureAsEmpty() }
    }
}

/// 격자 한 칸.
final class CollectionThumbnailTileView: UIView {

    private static let cornerRadius: CGFloat = 8

    private let imageView = UIImageView().then {
        $0.contentMode = .scaleAspectFill
        $0.clipsToBounds = true
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        layer.cornerRadius = Self.cornerRadius
        layer.borderWidth = 1
        clipsToBounds = true

        addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 폴더가 있는 칸. 사진이 없으면 W 플레이스홀더를 보여 줍니다.
    func configure(thumbnail: String?) {
        backgroundColor = .black_04
        layer.borderColor = UIColor.clear.cgColor
        imageView.isHidden = false

        if let thumbnail = thumbnail {
            imageView.loadImage(from: thumbnail, placeholder: Image.logoIcon.withTintColor(.gray_100))
        } else {
            imageView.cancelImageLoad(placeholder: Image.logoIcon.withTintColor(.gray_100))
        }
    }

    /// 폴더가 아예 없는 칸. 흰 빈칸으로 두되 자리가 보이도록 옅은 테두리를 남깁니다.
    func configureAsEmpty() {
        // 받아 오던 이미지가 뒤늦게 그려지지 않도록 여기서도 취소합니다.
        imageView.cancelImageLoad(placeholder: nil)
        imageView.isHidden = true
        backgroundColor = .white
        layer.borderColor = UIColor.gray_100.cgColor
    }
}
