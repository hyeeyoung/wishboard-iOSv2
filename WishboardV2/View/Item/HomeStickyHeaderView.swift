//
//  HomeStickyHeaderView.swift
//  WishboardV2
//
//  Created by gomin on 2026/08/26.
//

import Foundation
import UIKit
import CoreImage
import SnapKit
import Then
import Core

protocol HomeStickyHeaderDelegate: AnyObject {
    /// '소장템 제외' 체크박스를 쓰는 화면에서만 구현합니다. (폴더 상세)
    func didToggleExcludeOwned()
    /// 필터 딱지를 쓰는 화면에서만 구현합니다. (홈화면)
    func didTapFilterChip()
    func didChangeGridColumn(_ column: GridColumnType)
    /// 가려진 총 가격을 탭했을 때. 폴더 상세에서만 구현합니다.
    func didTapLockedTotalPrice()
}

extension HomeStickyHeaderDelegate {
    func didToggleExcludeOwned() {}
    func didTapFilterChip() {}
    func didTapLockedTotalPrice() {}
}

final class HomeStickyHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "HomeStickyHeaderView"

    weak var delegate: HomeStickyHeaderDelegate?

    // MARK: - Views

    private let totalCountLabel = UILabel().then {
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitD3)
        $0.textColor = .gray_200
    }

    // MARK: 가려진 총 가격 (폴더 상세 전용)

    /// 가려진 숫자·'원'·물음표를 담는 상자. 통째로 탭을 받습니다.
    private let lockedPriceContainer = UIView().then {
        $0.isHidden = true
    }

    /// 흐리게 만든 숫자 그림.
    ///
    /// iOS 에는 레이어에 흐림을 거는 공개 API 가 없습니다. 그래서 글자를 한 번 그린 뒤
    /// 그 그림을 흐리게 만들어 붙입니다.
    private let lockedPriceImageView = UIImageView().then {
        $0.contentMode = .center
    }

    /// '원' 은 가리지 않습니다. 디자인에서 숫자만 흐려져 있습니다.
    ///
    /// 개수(`전체 N개`)는 SuitD3 인데 가격은 SuitH5 입니다. 서체가 서로 다릅니다.
    private let wonLabel = UILabel().then {
        $0.text = "원"
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitH5)
        $0.textColor = .gray_200
    }

    /// 구독 중이면 숨깁니다.
    private let priceQuestionIcon = UIImageView().then {
        $0.image = Image.questionCircle
        $0.contentMode = .scaleAspectFit
    }

    private let checkboxButton = UIButton(type: .custom).then {
        $0.setImage(.ownedCircle, for: .normal)
        $0.setImage(.ownedCircleCheck, for: .selected)
    }

    private let excludeOwnedLabel = UILabel().then {
        $0.text = "소장템 제외"
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitD3)
        $0.textColor = .gray_200
    }

    /// 홈화면에서 '소장템 제외' 체크박스 대신 노출되는 필터 딱지
    private let filterChipView = UIView().then {
        // 이 화면에서만 쓰는 색이라 디자인 시스템에는 넣지 않습니다.
        $0.backgroundColor = UIColor(red: 243/255, green: 243/255, blue: 243/255, alpha: 1)
        $0.layer.cornerRadius = 8
        $0.clipsToBounds = true
        $0.isHidden = true
    }

    private let filterChipLabel = UILabel().then {
        $0.font = TypoStyle.SuitB5.font
        $0.textColor = .gray_600
        $0.isUserInteractionEnabled = false
    }

    private let filterChipArrow = UIImageView().then {
        $0.image = Image.arrowDown
        // 에셋을 템플릿으로 넣는 경우에도 색이 맞도록 틴트를 함께 둡니다.
        $0.tintColor = .gray_300
        $0.contentMode = .scaleAspectFit
        $0.isUserInteractionEnabled = false
    }

    private let gridButton = UIButton(type: .custom).then {
        $0.tintColor = .gray_300
    }

    // MARK: - Properties

    /// 디자인(피그마)의 Layer blur 값.
    private static let priceBlurRadius: CGFloat = 4

    /// 흐림이 그림 가장자리에서 잘리지 않도록 글자 둘레에 두는 여백.
    ///
    /// 제약에서 이만큼 그대로 다시 빼 주므로, 화면에 보이는 간격은 여백이 없을 때와 같습니다.
    private static let priceBlurPadding: CGFloat = 12

    /// 미구독 유저에게 보여 줄 숫자. **실제 합계가 아니라 고정된 임의의 값입니다.**
    ///
    /// 진짜 합계는 서버가 내려 줘야 합니다. 지금 응답에는 폴더의 가격 합계가 없고,
    /// 목록이 10개씩 나뉘어 와서 앱이 가진 아이템만 더하면 틀린 값이 나옵니다.
    private static let lockedPriceText = "793,000"

    private(set) var currentColumn: GridColumnType = {
        GridColumnType(rawValue: UserManager.gridColumnType) ?? .two
    }()

    // MARK: - Initializer

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        setupViews()
        setupConstraints()
        setupActions()
        updateGridButtonIcon()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupViews() {
        addSubview(totalCountLabel)
        addSubview(lockedPriceContainer)
        lockedPriceContainer.addSubview(lockedPriceImageView)
        lockedPriceContainer.addSubview(wonLabel)
        lockedPriceContainer.addSubview(priceQuestionIcon)
        addSubview(checkboxButton)
        addSubview(excludeOwnedLabel)
        addSubview(filterChipView)
        filterChipView.addSubview(filterChipLabel)
        filterChipView.addSubview(filterChipArrow)
        addSubview(gridButton)
    }

    private func setupConstraints() {
        totalCountLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
        }

        lockedPriceContainer.snp.makeConstraints { make in
            make.leading.equalTo(totalCountLabel.snp.trailing).offset(4)
            // 자식이 모두 `centerY` 만 잡고 있어 높이를 정해 주지 않으면 **0** 이 됩니다.
            // 높이가 0 이면 눌러도 탭이 들어오지 않아, 결제 화면으로 가지 못했습니다.
            // 줄 높이를 그대로 쓰면 보이는 건 그대로면서 누를 자리가 넉넉해집니다.
            make.top.bottom.equalToSuperview()
        }

        lockedPriceImageView.snp.makeConstraints { make in
            // 그림에 둘러 둔 여백만큼 당겨서, 글자가 상자의 왼쪽 끝에서 시작하게 합니다.
            make.leading.equalToSuperview().offset(-Self.priceBlurPadding)
            make.centerY.equalToSuperview()
        }

        wonLabel.snp.makeConstraints { make in
            make.leading.equalTo(lockedPriceImageView.snp.trailing)
                .offset(-Self.priceBlurPadding + 3)
            make.centerY.equalToSuperview()
        }

        priceQuestionIcon.snp.makeConstraints { make in
            make.leading.equalTo(wonLabel.snp.trailing).offset(4)
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(14)
        }

        gridButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        excludeOwnedLabel.snp.makeConstraints { make in
            make.trailing.equalTo(gridButton.snp.leading).offset(-10)
            make.centerY.equalToSuperview()
        }

        checkboxButton.snp.makeConstraints { make in
            make.trailing.equalTo(excludeOwnedLabel.snp.leading).offset(-5)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(14)
        }

        // 딱지의 크기는 글자와 여백으로 정해집니다.
        filterChipView.snp.makeConstraints { make in
            make.trailing.equalTo(gridButton.snp.leading).offset(-10)
            make.centerY.equalToSuperview()
        }

        filterChipLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(8)
            make.verticalEdges.equalToSuperview().inset(4)
        }

        filterChipArrow.snp.makeConstraints { make in
            make.leading.equalTo(filterChipLabel.snp.trailing).offset(6)
            make.trailing.equalToSuperview().offset(-8)
            make.centerY.equalTo(filterChipLabel)
            make.width.equalTo(8)
            make.height.equalTo(4)
        }
    }

    private func setupActions() {
        checkboxButton.addTarget(self, action: #selector(toggleExcludeOwned), for: .touchUpInside)
        gridButton.addTarget(self, action: #selector(gridButtonTapped), for: .touchUpInside)

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(toggleExcludeOwned))
        excludeOwnedLabel.isUserInteractionEnabled = true
        excludeOwnedLabel.addGestureRecognizer(tapGesture)

        let chipTapGesture = UITapGestureRecognizer(target: self, action: #selector(filterChipTapped))
        filterChipView.addGestureRecognizer(chipTapGesture)

        let priceTapGesture = UITapGestureRecognizer(target: self, action: #selector(lockedPriceTapped))
        lockedPriceContainer.isUserInteractionEnabled = true
        lockedPriceContainer.addGestureRecognizer(priceTapGesture)
    }

    private func updateGridButtonIcon() {
        var gridIconImage: UIImage = .icGrid2
        switch currentColumn {
        case .one:
            gridIconImage = .icGrid1
        case .two:
            gridIconImage = .icGrid2
        case .three:
            gridIconImage = .icGrid3
        }
        gridButton.setImage(gridIconImage, for: .normal)
    }

    // MARK: - Public Methods

    /// '소장템 제외' 체크박스를 쓰는 화면용 (폴더 상세)
    ///
    /// - Parameter showsLockedTotalPrice: 개수 뒤에 가려진 총 가격을 붙일지 여부.
    ///   미구독 유저에게만 true 입니다.
    func configure(totalCount: Int, isExcludingOwned: Bool, showsLockedTotalPrice: Bool) {
        // 폴더가 비어 있으면 합산할 가격도 없습니다. 가릴 것이 없는데 가린 척하면
        // 구독하면 0원이 보인다는 말이 되어, 아예 띄우지 않습니다.
        let showsPrice = showsLockedTotalPrice && totalCount > 0
        totalCountLabel.text = showsPrice ? "전체 \(totalCount)개 ·" : "전체 \(totalCount)개"
        setLockedTotalPriceVisible(showsPrice)
        checkboxButton.isSelected = isExcludingOwned
        setUsesFilterChip(false)
    }

    /// 필터 딱지를 쓰는 화면용 (홈화면)
    func configure(totalCount: Int, filter: HomeItemFilter) {
        totalCountLabel.text = "전체 \(totalCount)개"
        // 총 가격은 폴더 상세에만 있습니다. 셀이 재사용되어도 홈화면에 따라오지 않게 끕니다.
        setLockedTotalPriceVisible(false)
        filterChipLabel.text = filter.chipTitle
        setUsesFilterChip(true)
    }

    /// 셀이 재사용되어도 두 가지가 같이 보이지 않도록 한쪽만 남깁니다.
    private func setUsesFilterChip(_ usesFilterChip: Bool) {
        filterChipView.isHidden = !usesFilterChip
        checkboxButton.isHidden = usesFilterChip
        excludeOwnedLabel.isHidden = usesFilterChip
    }

    // MARK: - Actions

    @objc private func toggleExcludeOwned() {
        delegate?.didToggleExcludeOwned()
    }

    @objc private func lockedPriceTapped() {
        delegate?.didTapLockedTotalPrice()
    }

    @objc private func filterChipTapped() {
        delegate?.didTapFilterChip()
    }

    /// 가려진 총 가격을 켜고 끕니다. 그림은 처음 켤 때 한 번만 만듭니다.
    private func setLockedTotalPriceVisible(_ visible: Bool) {
        lockedPriceContainer.isHidden = !visible
        guard visible, lockedPriceImageView.image == nil else { return }
        lockedPriceImageView.image = Self.makeBlurredPriceImage(Self.lockedPriceText)
    }

    /// 숫자를 그린 뒤 흐리게 만들어 돌려줍니다.
    ///
    /// 흐림이 가장자리에서 잘리지 않도록 사방에 여백을 두고 그립니다. 그 여백은
    /// 제약에서 그대로 빼므로 화면에 보이는 자리는 달라지지 않습니다.
    /// 흐리게 만들지 못하면 그냥 그린 그림을 돌려줍니다. 가려지지 않은 숫자가
    /// 보이더라도 어차피 임의의 값이라 새는 정보는 없습니다.
    private static func makeBlurredPriceImage(_ text: String) -> UIImage? {
        // 숫자도 '원' 과 한 덩어리라 같은 SuitH5 로 그립니다.
        let attributes: [NSAttributedString.Key: Any] = [
            .font: TypoStyle.SuitH5.font as Any,
            .foregroundColor: UIColor.gray_200,
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let pad = priceBlurPadding
        let canvas = CGSize(width: ceil(textSize.width) + pad * 2,
                            height: ceil(textSize.height) + pad * 2)

        let drawn = UIGraphicsImageRenderer(size: canvas).image { _ in
            (text as NSString).draw(at: CGPoint(x: pad, y: pad), withAttributes: attributes)
        }

        guard let input = CIImage(image: drawn),
              let filter = CIFilter(name: "CIGaussianBlur") else { return drawn }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(priceBlurRadius, forKey: kCIInputRadiusKey)

        // 흐림은 원본보다 넓게 번집니다. 원본 크기로 잘라야 자리가 틀어지지 않습니다.
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output, from: input.extent) else {
            return drawn
        }
        return UIImage(cgImage: cgImage, scale: drawn.scale, orientation: .up)
    }

    @objc private func gridButtonTapped() {
        currentColumn = currentColumn.next
        UserManager.gridColumnType = currentColumn.rawValue
        updateGridButtonIcon()
        delegate?.didChangeGridColumn(currentColumn)
    }
}
