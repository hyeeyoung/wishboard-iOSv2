//
//  PaywallComponents.swift
//  WishboardV2
//
//  결제 유도 화면에서 쓰는 작은 조각들을 모아 둔 파일입니다.
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core

// MARK: - 진입점

/// 결제 유도 화면에 어디서 들어왔는지.
///
/// 혜택 목록의 '지금 보는 기능' 딱지를 어디에 붙일지 결정합니다.
enum PaywallEntryPoint {
    /// 새 폴더/컬렉션 추가 바텀시트
    case collection
    /// 폴더 상세의 가려진 총 가격
    case folderTotalPrice
    /// 마이페이지 > Wish Board Plus 사용해 보기 (딱지를 붙이지 않습니다)
    case myPage
}

// MARK: - 알약 딱지

/// 글자 둘레에 여백을 둔 둥근 딱지. 'Wish Board Plus', '지금 보는 기능', '약 17% 할인' 에 씁니다.
final class PillLabel: UIView {

    private let label = UILabel()
    private let inset: UIEdgeInsets

    /// 모서리 반경. nil 이면 높이의 절반으로 둥글려 알약 모양이 됩니다.
    private let fixedCornerRadius: CGFloat?

    init(text: String,
         typo: TypoStyle,
         textColor: UIColor,
         backgroundColor: UIColor,
         inset: UIEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10),
         cornerRadius: CGFloat? = nil) {
        self.inset = inset
        self.fixedCornerRadius = cornerRadius
        super.init(frame: .zero)

        label.text = text
        label.font = typo.font
        label.textColor = textColor
        label.textAlignment = .center

        self.backgroundColor = backgroundColor
        clipsToBounds = true

        addSubview(label)
        label.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(inset)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = fixedCornerRadius ?? (bounds.height / 2)
    }

    func setText(_ text: String) {
        label.text = text
    }
}

// MARK: - 혜택 한 줄

/// 검정 동그라미 체크 + 제목(+딱지) + 설명(+링크) 한 묶음.
final class PaywallBenefitRow: UIView {

    /// '컬렉션과 폴더, 어떻게 다른가요' 를 눌렀을 때.
    var onGuideTapped: (() -> Void)?

    private let iconView = UIImageView().then {
        $0.image = PaywallBenefitRow.checkIcon
        $0.contentMode = .scaleAspectFit
    }

    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
    }

    private let descriptionLabel = UILabel().then {
        $0.font = TypoStyle.SuitD2.font
        $0.textColor = .gray_300
        $0.numberOfLines = 0
    }

    /// '컬렉션과 폴더, 어떻게 다른가요 ?' 묶음. 버튼의 이미지 여백 API 가 사용 중단돼
    /// 라벨과 아이콘을 직접 배치하고 탭 제스처를 겁니다.
    private let guideContainer = UIView()

    init(title: String, description: String, showsGuideLink: Bool, badgeText: String?) {
        super.init(frame: .zero)

        titleLabel.text = title
        // 줄 간격은 text 와 textColor 를 넣은 뒤에 적용해야 반영됩니다.
        descriptionLabel.text = description
        descriptionLabel.textColor = .gray_300
        descriptionLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(descriptionLabel)

        iconView.snp.makeConstraints { make in
            make.leading.top.equalToSuperview()
            make.width.height.equalTo(20)
        }

        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(10)
            make.centerY.equalTo(iconView)
        }

        // '지금 보는 기능' 은 어디서 들어왔는지에 따라 한 줄에만 붙습니다.
        if let badgeText {
            let badge = PillLabel(text: badgeText,
                                  typo: .SuitH5,
                                  textColor: .green_700,
                                  backgroundColor: .green_200,
                                  inset: UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8))
            addSubview(badge)
            badge.snp.makeConstraints { make in
                make.leading.equalTo(titleLabel.snp.trailing).offset(6)
                make.trailing.lessThanOrEqualToSuperview()
                make.centerY.equalTo(titleLabel)
            }
        }

        descriptionLabel.snp.makeConstraints { make in
            make.leading.equalTo(titleLabel)
            make.trailing.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(6)
        }

        if showsGuideLink {
            let guideLabel = UILabel()
            guideLabel.attributedText = NSAttributedString(
                string: "컬렉션과 폴더, 어떻게 다른가요",
                attributes: [
                    .font: TypoStyle.SuitD2.font as Any,
                    .foregroundColor: UIColor.gray_600,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ]
            )
            let questionView = UIImageView(image: PaywallBenefitRow.questionIcon)
            questionView.contentMode = .scaleAspectFit

            guideContainer.addSubview(guideLabel)
            guideContainer.addSubview(questionView)
            guideLabel.snp.makeConstraints { make in
                make.leading.centerY.equalToSuperview()
            }
            questionView.snp.makeConstraints { make in
                make.leading.equalTo(guideLabel.snp.trailing).offset(6)
                make.centerY.equalToSuperview()
                make.width.height.equalTo(16)
                make.trailing.equalToSuperview()
            }
            guideContainer.addGestureRecognizer(
                UITapGestureRecognizer(target: self, action: #selector(guideTapped))
            )

            addSubview(guideContainer)
            guideContainer.snp.makeConstraints { make in
                make.leading.equalTo(titleLabel)
                make.top.equalTo(descriptionLabel.snp.bottom).offset(8)
                make.height.equalTo(22)
                make.bottom.equalToSuperview()
            }
        } else {
            descriptionLabel.snp.makeConstraints { make in
                make.bottom.equalToSuperview()
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func guideTapped() {
        onGuideTapped?()
    }

    // MARK: 아이콘

    /// 검정 동그라미 안에 흰 체크. 에셋으로 들어와 있지 않아 그려서 씁니다.
    static let checkIcon: UIImage = {
        let size = CGSize(width: 20, height: 20)
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            UIColor.gray_700.setFill()
            cg.fillEllipse(in: CGRect(origin: .zero, size: size))

            let path = UIBezierPath()
            path.move(to: CGPoint(x: 5.5, y: 10.2))
            path.addLine(to: CGPoint(x: 8.7, y: 13.4))
            path.addLine(to: CGPoint(x: 14.5, y: 6.8))
            path.lineWidth = 2
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            UIColor.white.setStroke()
            path.stroke()
        }.withRenderingMode(.alwaysOriginal)
    }()

    /// 회색 동그라미 안의 물음표.
    static let questionIcon: UIImage = {
        let size = CGSize(width: 16, height: 16)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.gray_200.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))

            let text = "?" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 11),
                .foregroundColor: UIColor.white,
            ]
            let textSize = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2,
                                  y: (size.height - textSize.height) / 2),
                      withAttributes: attributes)
        }.withRenderingMode(.alwaysOriginal)
    }()
}

// MARK: - 요금제 카드

/// 연간 / 월간 카드 한 장.
final class SubscriptionPlanCard: UIControl {

    private let plan: SubscriptionPlan

    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
    }

    private let captionLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_300
        $0.numberOfLines = 0
    }

    private let priceLabel = UILabel().then {
        $0.font = TypoStyle.SuitH1.font
        $0.textColor = .gray_700
        $0.textAlignment = .right
    }

    private let suffixLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_300
    }

    private var discountBadge: PillLabel?

    init(plan: SubscriptionPlan) {
        self.plan = plan
        super.init(frame: .zero)

        backgroundColor = .white
        layer.cornerRadius = 12
        layer.borderWidth = 1
        layer.borderColor = UIColor.gray_100.cgColor

        titleLabel.text = plan.title
        suffixLabel.text = plan.priceSuffix

        addSubview(titleLabel)
        addSubview(captionLabel)
        addSubview(priceLabel)
        addSubview(suffixLabel)

        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.top.equalToSuperview().offset(16)
        }

        captionLabel.snp.makeConstraints { make in
            make.leading.equalTo(titleLabel)
            make.top.equalTo(titleLabel.snp.bottom).offset(4)
            make.bottom.equalToSuperview().offset(-16)
            make.trailing.lessThanOrEqualTo(priceLabel.snp.leading).offset(-12)
        }

        suffixLabel.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-16)
            make.firstBaseline.equalTo(priceLabel)
        }

        priceLabel.snp.makeConstraints { make in
            make.trailing.equalTo(suffixLabel.snp.leading)
            make.centerY.equalToSuperview()
        }

        // 터치가 카드 전체에서 먹도록 내부 뷰는 이벤트를 받지 않습니다.
        [titleLabel, captionLabel, priceLabel, suffixLabel].forEach {
            $0.isUserInteractionEnabled = false
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 가격과 설명을 채웁니다. 상품을 아직 못 받았으면 가격 자리를 비워 둡니다.
    func configure(price: String?, caption: String) {
        priceLabel.text = price ?? "-"
        captionLabel.text = caption
    }

    /// 카드 위에 걸치는 '약 17% 할인 🎉' 딱지.
    func setDiscountBadge(_ text: String?) {
        discountBadge?.removeFromSuperview()
        discountBadge = nil

        guard let text else { return }

        let badge = PillLabel(text: text,
                              typo: .SuitH5,
                              textColor: .gray_700,
                              backgroundColor: .green_500,
                              inset: UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10))
        addSubview(badge)
        badge.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(12)
            // 카드 윗변에 반쯤 걸쳐 놓습니다.
            make.centerY.equalTo(self.snp.top)
        }
        discountBadge = badge
    }

    /// 고른 카드에만 초록 테두리를 두릅니다.
    ///
    /// 목업에서 찍어 보면 테두리와 할인 딱지 배경이 같은 연한 초록이라 둘 다 `green_500` 을 씁니다.
    func setSelected(_ selected: Bool) {
        layer.borderColor = (selected ? UIColor.green_500 : UIColor.gray_100).cgColor
        layer.borderWidth = selected ? 1.5 : 1
    }
}

// MARK: - 카루셀

/// 소개 이미지 3장을 좌우로 넘겨 보는 영역.
///
/// 마지막 장에서 더 넘기면 첫 장으로 돌아갑니다. 이를 위해 앞뒤에 한 장씩 덧대
/// `3 · 1 · 2 · 3 · 1` 다섯 장을 두고, 끝에 닿으면 같은 그림의 가운데 자리로 조용히 옮깁니다.
final class PaywallCarouselView: UIView {

    /// 카드 아래 인디케이터가 차지하는 높이
    static let indicatorAreaHeight: CGFloat = 26

    private static let images: [UIImage] = [
        Image.plusCarousel1, Image.plusCarousel2, Image.plusCarousel3,
    ]

    /// 실제로 깔아 두는 순서. 양 끝은 반대쪽 끝과 같은 그림입니다.
    private static let pageOrder: [Int] = [2, 0, 1, 2, 0]

    private let scrollView = UIScrollView().then {
        $0.isPagingEnabled = true
        $0.showsHorizontalScrollIndicator = false
        $0.contentInsetAdjustmentBehavior = .never
    }

    private let pageControl = UIPageControl().then {
        $0.numberOfPages = PaywallCarouselView.images.count
        $0.currentPageIndicatorTintColor = .gray_600
        $0.pageIndicatorTintColor = .gray_150
        $0.isUserInteractionEnabled = false
    }

    private let stack = UIStackView().then {
        $0.axis = .horizontal
        $0.distribution = .fillEqually
    }

    private var hasSetInitialPage = false

    override init(frame: CGRect) {
        super.init(frame: frame)

        scrollView.delegate = self
        addSubview(scrollView)
        addSubview(pageControl)
        scrollView.addSubview(stack)

        scrollView.snp.makeConstraints { make in
            make.horizontalEdges.top.equalToSuperview()
            make.bottom.equalToSuperview().offset(-Self.indicatorAreaHeight)
        }

        pageControl.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(scrollView.snp.bottom)
            make.height.equalTo(Self.indicatorAreaHeight)
        }

        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalTo(scrollView)
        }

        for index in Self.pageOrder {
            let imageView = UIImageView(image: Self.images[index])
            imageView.contentMode = .scaleAspectFit
            imageView.clipsToBounds = true
            stack.addArrangedSubview(imageView)
            imageView.snp.makeConstraints { make in
                make.width.equalTo(scrollView)
            }
        }

        pageControl.currentPage = 0
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 폭이 정해진 뒤에 첫 장(앞에 덧댄 장 다음) 자리로 옮깁니다.
        guard !hasSetInitialPage, scrollView.bounds.width > 0 else { return }
        hasSetInitialPage = true
        scrollView.setContentOffset(CGPoint(x: scrollView.bounds.width, y: 0), animated: false)
    }
}

extension PaywallCarouselView: UIScrollViewDelegate {

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.bounds.width > 0 else { return }
        let page = Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())
        guard PaywallCarouselView.pageOrder.indices.contains(page) else { return }
        pageControl.currentPage = PaywallCarouselView.pageOrder[page]
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        wrapIfNeeded(scrollView)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        wrapIfNeeded(scrollView)
    }

    /// 덧댄 장에 멈췄으면 같은 그림의 가운데 자리로 옮깁니다. 애니메이션 없이 바꿔 티가 나지 않습니다.
    private func wrapIfNeeded(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0 else { return }
        let page = Int((scrollView.contentOffset.x / width).rounded())

        if page == PaywallCarouselView.pageOrder.count - 1 {
            scrollView.setContentOffset(CGPoint(x: width, y: 0), animated: false)
        } else if page == 0 {
            scrollView.setContentOffset(CGPoint(x: width * CGFloat(PaywallCarouselView.pageOrder.count - 2), y: 0), animated: false)
        }
    }
}
