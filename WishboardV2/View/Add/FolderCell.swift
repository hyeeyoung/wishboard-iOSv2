//
//  FolderCell.swift
//  WishboardV2
//
//  Created by gomin on 7/12/25.
//

import Foundation
import UIKit
import Core

final class FolderCell: UICollectionViewCell {
    static let identifier = "FolderCell"
    
    override var isSelected: Bool {
        didSet {
            pill.backgroundColor = isSelected ? .gray_600 : .gray_50
            label.textColor = isSelected ? .white : .gray_200
        }
    }

    /// 알약.
    ///
    /// 셀은 컬렉션 칩과 높이를 맞추느라 알약보다 높을 수 있습니다. 배경을 셀에 두면
    /// 알약이 셀만큼 늘어나 **컬렉션 칩과 윗변이 어긋납니다.** 그래서 안쪽에 따로 둡니다.
    private let pill = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 13
        $0.clipsToBounds = true
    }

    private let label = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_200
        $0.textAlignment = .center
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(pill)
        pill.addSubview(label)

        // 셀이 더 높아도 알약은 늘 셀 윗변에 붙습니다.
        pill.snp.makeConstraints { make in
            make.top.horizontalEdges.equalToSuperview()
            make.height.equalTo(26)
        }
        label.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(10)
            make.centerY.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    func configure(with title: String) {
        label.text = title
    }
}
