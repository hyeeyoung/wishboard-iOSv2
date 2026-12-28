//
//  CollectionDetailView.swift
//  WishboardV2
//
//  컬렉션 상세 화면의 뷰. 컬렉션 안의 **폴더**를 폴더 탭과 같은 2열 격자로 보여 줍니다. (#222)
//
//  Created by gomin on 12/27/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

final class CollectionDetailView: UIView, LoadingPresentable {

    // MARK: - Views

    public let toolBar = ToolBar()
    /// 로딩뷰가 덮을 영역. 상단바는 가리지 않습니다.
    let loadingContainerView = UIView().then {
        $0.isUserInteractionEnabled = false
    }
    public let collectionView: UICollectionView

    /// 폴더가 하나도 없을 때 보여 주는 안내와 버튼.
    private let emptyContainer = UIView().then {
        $0.isHidden = true
    }
    private let emptyLabel = UILabel().then {
        $0.text = "앗, 컬렉션이 비어있어요!\n폴더를 추가해서 컬렉션을 채워보세요"
        $0.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        $0.textColor = .gray_200
        $0.numberOfLines = 0
        $0.textAlignment = .center
    }
    /// 우측 상단 '+' 와 같은 일을 합니다.
    public let emptyAddButton = UIButton().then {
        $0.setTitle("폴더 추가하기", for: .normal)
        $0.setTitleColor(.white, for: .normal)
        $0.titleLabel?.font = TypoStyle.SuitH4.font
        $0.backgroundColor = .gray_700
        // 높이 36 에 반경 12 입니다. 반경을 높이의 절반(18)으로 두면 알약이 됩니다.
        $0.layer.cornerRadius = 12
        $0.clipsToBounds = true
        $0.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
    }

    public let refreshControl = UIRefreshControl()
    public var refreshAction: (() -> Void)?

    /// 상단바에 띄울 컬렉션 이름. 조회 뒤 서버 값으로 바뀔 수 있습니다.
    private var collectionTitle: String = ""

    // MARK: - Initializers

    override init(frame: CGRect) {
        // 폴더 탭과 같은 격자입니다. 한 줄에 둘, 양옆과 가운데 여백이 16 입니다.
        let layout = UICollectionViewFlowLayout()
        let cellWidth = (UIScreen.main.bounds.width - 16 * 3) / 2
        layout.itemSize = CGSize(width: cellWidth, height: cellWidth + 80)
        layout.minimumLineSpacing = 16

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .white
        collectionView.showsVerticalScrollIndicator = false

        super.init(frame: frame)
    }

    convenience init(collectionTitle: String) {
        self.init(frame: .zero)
        self.collectionTitle = collectionTitle

        setupViews()
        setupConstraints()
        setupRefreshControl()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        backgroundColor = .white

        addSubview(toolBar)
        addSubview(collectionView)
        addSubview(emptyContainer)
        emptyContainer.addSubview(emptyLabel)
        emptyContainer.addSubview(emptyAddButton)
        addSubview(loadingContainerView)

        collectionView.register(FolderCollectionViewCell.self,
                                forCellWithReuseIdentifier: FolderCollectionViewCell.reuseIdentifier)
    }

    private func setupConstraints() {
        // 상단바는 제목과 함께 자기 제약을 겁니다. 두 번 부르면 같은 제약이 쌓여 한 번만 부릅니다.
        toolBar.configure(title: collectionTitle, showsAddButton: true)

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(toolBar.snp.bottom)
            make.horizontalEdges.bottom.equalToSuperview().inset(16)
        }

        emptyContainer.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.horizontalEdges.equalToSuperview().inset(16)
        }

        emptyLabel.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
        }

        emptyAddButton.snp.makeConstraints { make in
            make.top.equalTo(emptyLabel.snp.bottom).offset(12)
            make.centerX.equalToSuperview()
            make.height.equalTo(36)
            make.bottom.equalToSuperview()
        }

        loadingContainerView.snp.makeConstraints { make in
            make.top.equalTo(toolBar.snp.bottom)
            make.horizontalEdges.bottom.equalToSuperview()
        }
    }

    private func setupRefreshControl() {
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl
    }

    @objc private func handleRefresh() {
        self.refreshAction?()
    }

    // MARK: - Public Methods

    /// 상단바 제목(컬렉션 이름)을 바꿉니다. 조회로 받은 이름이 들어올 때 씁니다.
    func updateTitle(_ title: String) {
        guard title != collectionTitle else { return }
        collectionTitle = title
        toolBar.configure(title: title, showsAddButton: true)
    }

    func setEmpty(_ isEmpty: Bool) {
        emptyContainer.isHidden = !isEmpty
    }
}
