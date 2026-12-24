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

/// 컬렉션과 폴더에 쓰는 아이콘.
///
/// 디자인에 첨부된 svg 를 아직 프로젝트에 넣지 못해, 탭바의 폴더 글리프를 색만 바꿔 쓰고
/// 컬렉션 아이콘은 그 글리프를 두 번 겹쳐 그려 만듭니다. 원본 svg 가 들어오면 이 부분은
/// `Image` 네임스페이스에서 꺼내 쓰도록 바꾸면 됩니다.
enum SubscriptionIcons {

    private static let glyph = Image.folderTab.withRenderingMode(.alwaysTemplate)

    /// 폴더 하나.
    static func folder(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 20, height: 19)
        return UIGraphicsImageRenderer(size: size).image { _ in
            color.set()
            glyph.draw(in: CGRect(origin: .zero, size: size))
        }.withRenderingMode(.alwaysOriginal)
    }

    /// 폴더 두 개를 겹친 컬렉션 아이콘. 겹치는 자리에 흰 테두리를 둬 경계를 보이게 합니다.
    static func collection(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 20, height: 19)
        return UIGraphicsImageRenderer(size: size).image { _ in
            // 뒤쪽 폴더
            color.set()
            glyph.draw(in: CGRect(x: 3, y: 0, width: 17, height: 15))

            // 앞쪽 폴더를 조금 키워 흰색으로 먼저 깔면 테두리처럼 보입니다.
            UIColor.white.set()
            glyph.draw(in: CGRect(x: -1.2, y: 2.6, width: 19.4, height: 17.6))

            color.set()
            glyph.draw(in: CGRect(x: 0, y: 4, width: 17, height: 15))
        }.withRenderingMode(.alwaysOriginal)
    }
}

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
        descriptionLabel.textColor = .gray_200
        descriptionLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        descriptionBox.addSubview(descriptionLabel)
        descriptionLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        let treeStack = UIStackView(arrangedSubviews: [
            Self.treeRow(icon: SubscriptionIcons.collection(.gray_700),
                         title: "신발", titleColor: .gray_700, indent: 0, badge: nil),
            Self.treeRow(icon: SubscriptionIcons.folder(.gray_700),
                         title: "로퍼", titleColor: .gray_700, indent: 32, badge: .possible),
            Self.treeRow(icon: SubscriptionIcons.folder(.gray_700),
                         title: "부츠", titleColor: .gray_700, indent: 32, badge: .possible),
            Self.treeRow(icon: SubscriptionIcons.folder(.gray_150),
                         title: "미들 부츠", titleColor: .gray_200, indent: 64, badge: .impossible),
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
                                titleColor: UIColor,
                                indent: CGFloat,
                                badge: TreeBadge?) -> UIView {
        let container = UIView()

        let iconView = UIImageView(image: icon).then { $0.contentMode = .scaleAspectFit }
        let titleLabel = UILabel().then {
            $0.text = title
            $0.font = TypoStyle.SuitH4.font
            $0.textColor = titleColor
        }

        container.addSubview(iconView)
        container.addSubview(titleLabel)

        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(indent)
            make.centerY.equalToSuperview()
            make.width.equalTo(20)
            make.height.equalTo(19)
            make.top.bottom.equalToSuperview().priority(.high)
        }
        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(10)
            make.centerY.equalToSuperview()
        }

        if let badge {
            let pill = PillLabel(text: badge.text,
                                 typo: .SuitH5,
                                 textColor: badge.textColor,
                                 backgroundColor: badge.backgroundColor,
                                 inset: UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10))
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
