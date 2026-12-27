//
//  ToolBar.swift
//  WishboardV2
//
//  Created by gomin on 8/12/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

public protocol ToolBarDelegate: AnyObject {
    func leftNaviItemTap()
    func itemSelectNaviItemTap()
    func addNaviItemTap()
}

public extension ToolBarDelegate {
    /// 우측 아이템 다중 선택 버튼을 사용하는 화면에서만 구현합니다.
    func itemSelectNaviItemTap() {}
    /// 우측 '+' 버튼을 사용하는 화면(컬렉션 상세)에서만 구현합니다.
    func addNaviItemTap() {}
}

final public class ToolBar: UIView {
    
    weak public var delegate: ToolBarDelegate?
    
    // MARK: - Views
    private let backButton = UIButton().then {
        $0.setImage(Image.goBack, for: .normal)
    }
    
    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
        $0.textAlignment = .center
        $0.numberOfLines = 1
        $0.lineBreakMode = .byTruncatingTail
    }
    
    /// 아이템 다중 선택 진입 버튼 (사용하는 화면에서만 노출)
    private let itemSelectButton = UIButton().then {
        $0.setImage(Image.tabBarCheck, for: .normal)
        $0.isHidden = true
    }

    /// 폴더 추가 '+' 버튼 (컬렉션 상세에서만 노출)
    ///
    /// 다중 선택 버튼과 같은 자리에 둡니다. 두 버튼을 함께 쓰는 화면은 없습니다.
    private let addButton = UIButton().then {
        $0.setImage(Image.newFolder, for: .normal)
        $0.isHidden = true
    }
    
    // MARK: - Initializer
    public init() {
        super.init(frame: .zero)
        self.backgroundColor = .white
        
        setupViews()
        setupConstraints()
        setupActions()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Setup
    private func setupViews() {
        addSubview(backButton)
        addSubview(titleLabel)
        addSubview(itemSelectButton)
        addSubview(addButton)
    }
    
    private func setupConstraints() {
        backButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(13)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }
        
        titleLabel.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.centerX.equalToSuperview().priority(.high)
            // 폴더명처럼 유저가 지은 긴 제목이 양옆 버튼을 덮지 않도록 막아 둡니다.
            // 길면 가운데 정렬이 풀리고 말줄임으로 잘립니다.
            make.leading.greaterThanOrEqualTo(backButton.snp.trailing).offset(8)
            make.trailing.lessThanOrEqualTo(itemSelectButton.snp.leading).offset(-8)
        }
        
        itemSelectButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-13)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        addButton.snp.makeConstraints { make in
            make.trailing.equalTo(itemSelectButton)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }
    }
    
    // MARK: - Setup Actions
    private func setupActions() {
        backButton.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)
        itemSelectButton.addTarget(self, action: #selector(itemSelectButtonTapped), for: .touchUpInside)
        addButton.addTarget(self, action: #selector(addButtonTapped), for: .touchUpInside)
    }

    // MARK: - Button Actions
    @objc private func backButtonTapped() {
        delegate?.leftNaviItemTap()
    }
    
    @objc private func itemSelectButtonTapped() {
        delegate?.itemSelectNaviItemTap()
    }

    @objc private func addButtonTapped() {
        delegate?.addNaviItemTap()
    }
    
    /// 가운데 제목을 보이거나 숨깁니다.
    ///
    /// 폴더 상세처럼 큰 제목이 본문 맨 위에 따로 있는 화면에서, 그 제목이 스크롤로
    /// 올라가 사라질 때만 상단바에 제목을 띄우려고 씁니다. 자리를 접지 않고 투명도만
    /// 바꾸는 이유는, 글자가 들고 날 때 양옆 버튼이 따라 움직이지 않게 하기 위해서입니다.
    public func setTitleHidden(_ hidden: Bool, animated: Bool) {
        let target: CGFloat = hidden ? 0 : 1
        guard titleLabel.alpha != target else { return }

        guard animated else {
            titleLabel.alpha = target
            return
        }
        UIView.animate(withDuration: 0.2) {
            self.titleLabel.alpha = target
        }
    }

    public func configure(title: String,
                          showsItemSelectButton: Bool = false,
                          showsAddButton: Bool = false) {
        self.titleLabel.text = title
        self.itemSelectButton.isHidden = !showsItemSelectButton
        self.addButton.isHidden = !showsAddButton
        
        // 아직 화면에 붙기 전이면 제약을 걸지 않습니다.
        //
        // 여기서 `equalToSuperview()` 를 쓰기 때문에, 상위 뷰가 없는 상태로 부르면
        // SnapKit 이 그 자리에서 앱을 멈춰 세웁니다. 상단바를 직접 배치하는 화면
        // (결제 내역·결제 상세) 은 붙이기 전에 제목부터 넣으므로, 그런 화면에서는
        // 아무것도 하지 않고 화면이 건 제약을 그대로 둡니다.
        guard superview != nil else { return }

        self.snp.makeConstraints { make in
            make.height.equalTo(42)
            make.top.leading.trailing.equalToSuperview()
        }
    }
}
