//
//  CollectionFolderGuideBottomSheet.swift
//  WishboardV2
//
//  '컬렉션과 폴더, 어떻게 다른가요' 안내 시트.
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

final class CollectionFolderGuideBottomSheet: DimmedBottomSheetViewController {

    private let closeBtn = DimmedBottomSheetViewController.closeButton()
    private let titleLabel = UILabel().then { $0.numberOfLines = 0 }

    private let treeBox = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 12
        $0.layer.borderWidth = 1
        $0.layer.borderColor = UIColor.gray_100.cgColor
    }

    private let descriptionBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }

    private let descriptionLabel = UILabel().then { $0.numberOfLines = 0 }

    override func viewDidLoad() {
        super.viewDidLoad()

        titleLabel.text = "컬렉션과 폴더, 어떻게 다른가요?"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH1)

        descriptionLabel.text = """
        컬렉션은 여러 폴더를 모아두는 공간이에요.
        컬렉션 안에는 원하는 만큼 폴더를 만들 수 있지만,
        폴더 안에 하위 폴더를 만들 수는 없어요!
        """
        descriptionLabel.textColor = .gray_300
        descriptionLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        descriptionBox.addSubview(descriptionLabel)
        descriptionLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        // 맨 위 '신발' 은 컬렉션이라 SuitH3, 그 아래 폴더들은 SuitD1 입니다.
        let treeStack = UIStackView(arrangedSubviews: [
            Self.treeRow(icon: Image.collectionBlack,
                         title: "신발", titleTypo: .SuitH3, titleColor: .gray_700,
                         indent: 0, badge: nil),
            Self.treeRow(icon: Image.folderBlack,
                         title: "로퍼", titleTypo: .SuitD1, titleColor: .gray_700,
                         indent: 32, badge: .possible),
            Self.treeRow(icon: Image.folderBlack,
                         title: "부츠", titleTypo: .SuitD1, titleColor: .gray_700,
                         indent: 32, badge: .possible),
            Self.treeRow(icon: Image.folderGray,
                         title: "미들 부츠", titleTypo: .SuitD1, titleColor: .gray_200,
                         indent: 64, badge: .impossible),
        ]).then {
            $0.axis = .vertical
            $0.spacing = 16
        }
        treeBox.addSubview(treeStack)
        treeStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(20)
        }

        [closeBtn, titleLabel, treeBox, descriptionBox].forEach { contentView.addSubview($0) }

        closeBtn.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.top.equalToSuperview().offset(20)
            make.width.height.equalTo(24)
        }
        titleLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(closeBtn.snp.bottom).offset(16)
        }
        treeBox.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
        }
        descriptionBox.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(20)
            make.top.equalTo(treeBox.snp.bottom).offset(16)
            make.bottom.equalToSuperview()
        }

        closeBtn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    }

    @objc private func closeTapped() {
        closeSheet()
    }

    // MARK: - 한 줄

    private enum TreeBadge {
        case possible
        case impossible

        var text: String { self == .possible ? "가능" : "불가" }
        var textColor: UIColor { self == .possible ? .green_700 : .pink_700 }
        var backgroundColor: UIColor { self == .possible ? .green_200 : .pink_200 }
    }

    private static func treeRow(icon: UIImage,
                                title: String,
                                titleTypo: TypoStyle,
                                titleColor: UIColor,
                                indent: CGFloat,
                                badge: TreeBadge?) -> UIView {
        let container = UIView()

        let iconView = UIImageView(image: icon).then { $0.contentMode = .scaleAspectFit }
        let titleLabel = UILabel().then {
            $0.text = title
            $0.font = titleTypo.font
            $0.textColor = titleColor
        }

        container.addSubview(iconView)
        container.addSubview(titleLabel)

        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(indent)
            make.centerY.equalToSuperview()
            make.width.equalTo(22)
            make.height.equalTo(21)
            make.top.bottom.equalToSuperview().priority(.high)
        }
        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(10)
            make.centerY.equalToSuperview()
        }

        if let badge {
            // 글씨가 커진 만큼 여백은 줄여, 다른 딱지들과 같은 22pt 높이로 맞춥니다.
            let pill = PillLabel(text: badge.text,
                                 typo: .SuitB2,
                                 textColor: badge.textColor,
                                 backgroundColor: badge.backgroundColor,
                                 inset: UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8))
            container.addSubview(pill)
            pill.snp.makeConstraints { make in
                make.leading.equalTo(titleLabel.snp.trailing).offset(12)
                make.centerY.equalToSuperview()
                make.trailing.lessThanOrEqualToSuperview()
            }
        }

        return container
    }
}
