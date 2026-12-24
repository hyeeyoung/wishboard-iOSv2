//
//  ProfileHeaderView.swift
//  WishboardV2
//
//  Created by gomin on 8/24/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

class ProfileHeaderView: UIView {
    
    // MARK: - View
    let profileImage = UIImageView().then{
        $0.image = Image.defaultProfile
        $0.clipsToBounds = true
        $0.layer.cornerRadius = 30
        $0.contentMode = .scaleAspectFill
    }
    let userNameLabel = UILabel().then{
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitH2)
        $0.numberOfLines = 1
    }
    let emailLabel = UILabel().then{
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitB3)
        $0.textColor = .gray_200
        $0.numberOfLines = 1
    }
    let modifyButton = EditPillButton().then{
        $0.configure(title: Button.edit, style: .edit)
    }
    /// 구독 중일 때만 닉네임 위에 붙는 딱지. (#228)
    private let plusBadge = PillLabel(text: "Plus",
                                      typo: .SuitH5,
                                      textColor: .white,
                                      backgroundColor: .gray_700,
                                      inset: UIEdgeInsets(top: 3, left: 7, bottom: 3, right: 7),
                                      cornerRadius: 6)
    let dividerView = UIView().then {
        $0.backgroundColor = .gray_50
    }

    /// 딱지가 없을 때와 있을 때의 닉네임 위치.
    private static let nicknameTopWithoutBadge: CGFloat = 45
    private static let nicknameTopWithBadge: CGFloat = 61
    
    // MARK: - Life Cycle
    
    public var moveModifyProfile: (() -> Void)?
    /// 프로필 이미지를 탭했을 때. 등록된 이미지가 있을 때만 불립니다.
    public var showProfileImageDetail: ((String) -> Void)?

    /// 현재 프로필 이미지 주소. 기본 이미지면 nil 이라 탭해도 아무 일이 없습니다.
    private var profileImageUrl: String?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = .white
        setupView()
        
        modifyButton.addTarget(self, action: #selector(modifyProfileTapped), for: .touchUpInside)
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }
    
    // MARK: - Methods
    private func setupView() {
        profileImage.isUserInteractionEnabled = true
        profileImage.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(profileImageTapped))
        )

        addSubview(profileImage)
        addSubview(plusBadge)
        addSubview(userNameLabel)
        addSubview(emailLabel)
        addSubview(modifyButton)
        addSubview(dividerView)
        
        // 프로필 뷰 설정 및 제약조건
        profileImage.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(34)
            make.width.height.equalTo(60)
            make.leading.equalToSuperview().offset(16)
        }
        userNameLabel.snp.makeConstraints { make in
            make.leading.equalTo(profileImage.snp.trailing).offset(16)
            make.top.equalToSuperview().offset(Self.nicknameTopWithoutBadge)
            make.trailing.equalTo(modifyButton.snp.leading).offset(-18)
        }
        plusBadge.snp.makeConstraints { make in
            make.leading.equalTo(userNameLabel)
            make.bottom.equalTo(userNameLabel.snp.top).offset(-4)
            make.trailing.lessThanOrEqualTo(modifyButton.snp.leading).offset(-18)
        }
        emailLabel.snp.makeConstraints { make in
            make.top.equalTo(userNameLabel.snp.bottom).offset(8)
            make.leading.equalTo(userNameLabel)
            make.trailing.equalTo(modifyButton.snp.leading).offset(-18)
        }
        modifyButton.snp.makeConstraints { make in
            make.width.equalTo(45)
            make.height.equalTo(24)
            make.top.equalToSuperview().offset(52)
            make.trailing.equalToSuperview().offset(-16)
        }
        dividerView.snp.makeConstraints { make in
            make.top.equalTo(profileImage.snp.bottom).offset(48)
            make.height.equalTo(6)
            make.leading.trailing.bottom.equalToSuperview()
        }
    }
    
    func configure(with user: User, membership: SubscriptionStore.MembershipState = .stored) {
        // 딱지가 붙으면 그만큼 닉네임을 아래로 내립니다.
        if let badgeText = membership.badgeText {
            plusBadge.isHidden = false
            plusBadge.setText(badgeText)
        } else {
            plusBadge.isHidden = true
        }

        userNameLabel.snp.updateConstraints { make in
            make.top.equalToSuperview().offset(
                membership.badgeText == nil ? Self.nicknameTopWithoutBadge : Self.nicknameTopWithBadge
            )
        }

        let url = user.profileImageUrl
        profileImageUrl = (url?.isEmpty == false) ? url : nil
        profileImage.loadImage(from: url ?? "", placeholder: Image.defaultProfile)
        if let tempNickName = UserManager.tempNickname, !tempNickName.isEmpty {
            userNameLabel.text = tempNickName
        } else {
            userNameLabel.text = user.nickname
        }
        emailLabel.text = user.email
    }
    
    @objc private func modifyProfileTapped() {
        self.moveModifyProfile?()
    }

    @objc private func profileImageTapped() {
        // 기본 이미지일 때는 띄울 것이 없습니다.
        guard let profileImageUrl = profileImageUrl else { return }
        self.showProfileImageDetail?(profileImageUrl)
    }
}
