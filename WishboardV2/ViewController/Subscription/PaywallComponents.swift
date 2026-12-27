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
///
/// 기본은 알약이고, `cornerRadius` 를 주면 그 값으로 각진 박스가 됩니다.
/// '지금 보는 기능' 만 박스(6)이고 나머지는 알약입니다.
final class PillLabel: UIView {

    private let label = UILabel()
    private let inset: UIEdgeInsets

    /// 모서리 반경. nil 이면 높이의 절반으로 둥글려 알약 모양이 됩니다.
    private let fixedCornerRadius: CGFloat?

    convenience init(text: String,
                     typo: TypoStyle,
                     textColor: UIColor,
                     backgroundColor: UIColor,
                     inset: UIEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10),
                     cornerRadius: CGFloat? = nil) {
        self.init(text: text,
                  font: typo.font,
                  textColor: textColor,
                  backgroundColor: backgroundColor,
                  inset: inset,
                  cornerRadius: cornerRadius)
    }

    /// 디자인 시스템에 없는 조합(예: Montserrat SemiBold 12)을 쓸 때의 입구.
    init(text: String,
         font: UIFont,
         textColor: UIColor,
         backgroundColor: UIColor,
         inset: UIEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10),
         cornerRadius: CGFloat? = nil) {
        self.inset = inset
        self.fixedCornerRadius = cornerRadius
        super.init(frame: .zero)

        label.text = text
        label.font = font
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
            // 이 딱지만 알약이 아니라 살짝 각진 박스입니다.
            let badge = PillLabel(text: badgeText,
                                  typo: .SuitH5,
                                  textColor: .green_700,
                                  backgroundColor: .green_200,
                                  inset: UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8),
                                  cornerRadius: 6)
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
                    .foregroundColor: UIColor.gray_300,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ]
            )
            let questionView = UIImageView(image: Image.questionCircle)
            questionView.contentMode = .scaleAspectFit

            guideContainer.addSubview(guideLabel)
            guideContainer.addSubview(questionView)
            guideLabel.snp.makeConstraints { make in
                make.leading.centerY.equalToSuperview()
            }
            questionView.snp.makeConstraints { make in
                make.leading.equalTo(guideLabel.snp.trailing).offset(6)
                make.centerY.equalToSuperview()
                make.width.height.equalTo(14)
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

}

// MARK: - 요금제 카드

/// 연간 / 월간 카드 한 장.
final class SubscriptionPlanCard: UIControl {

    /// 평소 / 골랐을 때 테두리 두께
    private static let normalBorderWidth: CGFloat = 1
    private static let selectedBorderWidth: CGFloat = 2

    private let plan: SubscriptionPlan

    /// 테두리만 맡는 뷰.
    ///
    /// `layer.borderWidth` 는 그 레이어의 하위 뷰보다 **위에** 그려집니다.
    /// 카드에 테두리를 직접 주면, 카드 윗변에 걸친 할인 딱지를 테두리가 가로질러요.
    /// 그래서 테두리는 맨 아래 깔린 이 뷰가 맡고 딱지는 그 위에 얹습니다.
    private let borderView = UIView()

    private let titleLabel = UILabel().then {
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
    }

    private let captionLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_600
        $0.numberOfLines = 0
    }

    private let priceLabel = UILabel().then {
        $0.font = TypoStyle.SuitH1.font
        $0.textColor = .gray_700
        $0.textAlignment = .right
    }

    private let suffixLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_600
    }

    private var discountBadge: PillLabel?

    init(plan: SubscriptionPlan) {
        self.plan = plan
        super.init(frame: .zero)

        backgroundColor = .white
        layer.cornerRadius = 12

        borderView.layer.cornerRadius = 12
        borderView.layer.borderWidth = Self.normalBorderWidth
        borderView.layer.borderColor = UIColor.gray_100.cgColor
        borderView.isUserInteractionEnabled = false
        addSubview(borderView)
        borderView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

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
    ///
    /// 구독 상태나 상품 조회 결과와는 상관없지만, **연간을 고른 동안에만** 보입니다.
    /// 월간을 고르면 숨깁니다. 바뀌는 건 퍼센트 숫자뿐이라 이미 붙어 있으면 글자만 갈아 끼웁니다.
    func setDiscountBadge(_ text: String, isHidden: Bool) {
        if let discountBadge {
            discountBadge.setText(text)
            discountBadge.isHidden = isHidden
            return
        }

        let badge = PillLabel(text: text,
                              typo: .SuitH5,
                              textColor: .gray_700,
                              backgroundColor: .green_500,
                              inset: UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10))
        badge.isHidden = isHidden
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
        borderView.layer.borderColor = (selected ? UIColor.green_500 : UIColor.gray_100).cgColor
        borderView.layer.borderWidth = selected ? Self.selectedBorderWidth : Self.normalBorderWidth
    }
}

// MARK: - 점 인디케이터

/// 6x6 점을 6 간격으로 늘어놓은 인디케이터.
///
/// `UIPageControl` 은 점 크기도 간격도 정할 수 없어 직접 그립니다.
final class PageDotsView: UIView {

    static let dotSize: CGFloat = 6
    static let dotSpacing: CGFloat = 6

    private let dots: [UIView]

    var currentPage: Int = 0 {
        didSet {
            guard currentPage != oldValue else { return }
            applyColors()
        }
    }

    init(numberOfPages: Int) {
        dots = (0..<numberOfPages).map { _ in
            let dot = UIView()
            dot.layer.cornerRadius = PageDotsView.dotSize / 2
            dot.clipsToBounds = true
            return dot
        }
        super.init(frame: .zero)

        let stack = UIStackView(arrangedSubviews: dots).then {
            $0.axis = .horizontal
            $0.spacing = PageDotsView.dotSpacing
            $0.alignment = .center
        }
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        dots.forEach { dot in
            dot.snp.makeConstraints { make in
                make.width.height.equalTo(PageDotsView.dotSize)
            }
        }

        isUserInteractionEnabled = false
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func applyColors() {
        for (index, dot) in dots.enumerated() {
            dot.backgroundColor = index == currentPage ? .gray_700 : .gray_150
        }
    }
}

// MARK: - 카루셀

/// 소개 이미지 3장을 좌우로 넘겨 보는 영역.
///
/// 마지막 장에서 더 넘기면 첫 장으로 돌아갑니다. 이를 위해 앞뒤에 한 장씩 덧대
/// `3 · 1 · 2 · 3 · 1` 다섯 칸을 두고, 끝 칸에 멈추면 같은 그림의 가운데 칸으로 조용히 옮깁니다.
final class PaywallCarouselView: UIView {

    /// 이미지와 점 사이 간격
    static let dotTopSpacing: CGFloat = 12
    /// 이미지 아래 점이 차지하는 높이
    static let indicatorAreaHeight: CGFloat =
        PaywallCarouselView.dotTopSpacing + PageDotsView.dotSize

    private static let images: [UIImage] = [
        Image.plusCarousel1, Image.plusCarousel2, Image.plusCarousel3,
    ]

    /// 실제로 깔아 두는 순서. 양 끝 칸은 반대쪽 끝과 같은 그림입니다.
    private static let pageOrder: [Int] = [2, 0, 1, 2, 0]

    /// 처음 보여 줄 칸. 앞에 덧댄 칸 다음입니다.
    private static let firstRealSlot = 1

    private let scrollView = UIScrollView().then {
        $0.isPagingEnabled = true
        $0.showsHorizontalScrollIndicator = false
        $0.contentInsetAdjustmentBehavior = .never
        $0.bounces = false
    }

    private let dotsView = PageDotsView(numberOfPages: PaywallCarouselView.images.count)

    /// 지금 멈춰 있는 칸. 폭이 바뀌어도 보던 그림을 유지하려고 들고 있습니다.
    private var currentSlot = PaywallCarouselView.firstRealSlot

    /// 마지막으로 자리를 맞춘 폭. 폭이 바뀔 때만 다시 맞춥니다.
    private var lastLaidOutWidth: CGFloat = 0

    /// 자동으로 다음 장을 보여 주는 간격.
    private static let autoScrollInterval: TimeInterval = 4

    /// 자동 넘김 타이머.
    ///
    /// 화면에서 내려가면 멈춥니다. 안 멈추면 타이머가 뷰를 붙들고 있어 화면을 닫아도
    /// 계속 돌아갑니다. 사용자가 직접 넘기는 동안에도 멈췄다가, 손을 떼면 다시 켭니다.
    private var autoScrollTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)

        scrollView.delegate = self
        addSubview(scrollView)
        addSubview(dotsView)

        scrollView.snp.makeConstraints { make in
            make.horizontalEdges.top.equalToSuperview()
            make.bottom.equalToSuperview().offset(-Self.indicatorAreaHeight)
        }

        dotsView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(scrollView.snp.bottom).offset(Self.dotTopSpacing)
            make.height.equalTo(PageDotsView.dotSize)
        }

        setupPages()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 다섯 칸을 가로로 잇습니다.
    ///
    /// 스크롤뷰는 가장자리(`contentLayoutGuide`)와 보이는 창(`frameLayoutGuide`) 이 다른데,
    /// 한 덩어리를 양쪽에 섞어 걸면 폭이 어긋나 둘째 장부터 한쪽으로 밀립니다.
    /// 그래서 이어 붙이는 건 `contentLayoutGuide`, 한 칸의 폭은 `frameLayoutGuide` 로 나눠 겁니다.
    private func setupPages() {
        let content = UIView()
        scrollView.addSubview(content)
        content.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.height.equalTo(scrollView.frameLayoutGuide)
        }

        var previous: UIImageView?
        for index in Self.pageOrder {
            let imageView = UIImageView(image: Self.images[index])
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            content.addSubview(imageView)

            imageView.snp.makeConstraints { make in
                make.top.bottom.equalToSuperview()
                make.width.equalTo(scrollView.frameLayoutGuide)
                if let previous {
                    make.leading.equalTo(previous.snp.trailing)
                } else {
                    make.leading.equalToSuperview()
                }
            }
            previous = imageView
        }
        previous?.snp.makeConstraints { make in
            make.trailing.equalToSuperview()
        }

        dotsView.currentPage = Self.pageOrder[Self.firstRealSlot]
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // 폭이 정해진 뒤, 그리고 폭이 바뀔 때마다 보던 칸의 자리로 다시 맞춥니다.
        let width = scrollView.bounds.width
        guard width > 0, width != lastLaidOutWidth else { return }
        lastLaidOutWidth = width

        // 스크롤 영역이 아직 안 잡힌 채로 자리를 옮기면 끝에서 잘려 엉뚱한 곳에 섭니다.
        scrollView.layoutIfNeeded()
        scrollView.setContentOffset(CGPoint(x: width * CGFloat(currentSlot), y: 0), animated: false)
    }

    /// 화면에 붙으면 자동 넘김을 켜고, 내려가면 끕니다.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopAutoScroll()
        } else {
            startAutoScroll()
        }
    }

    deinit {
        autoScrollTimer?.invalidate()
    }

    // MARK: 자동 넘김

    func startAutoScroll() {
        stopAutoScroll()

        // `.common` 으로 넣습니다. 기본 모드로 두면 스크롤이 움직이는 동안 타이머가 멈춰 있다가
        // 끝나는 순간 밀린 것이 한꺼번에 울립니다. 사용자가 넘기는 동안 멈추는 건
        // 모드에 기대지 않고 `scrollViewWillBeginDragging` 에서 직접 끕니다.
        let timer = Timer(timeInterval: Self.autoScrollInterval, repeats: true) { [weak self] _ in
            self?.advance()
        }
        RunLoop.main.add(timer, forMode: .common)
        autoScrollTimer = timer
    }

    func stopAutoScroll() {
        autoScrollTimer?.invalidate()
        autoScrollTimer = nil
    }

    /// 다음 칸으로 한 칸 넘깁니다.
    ///
    /// 덧댄 끝 칸으로 넘어가도 괜찮습니다. 애니메이션이 끝나면
    /// `scrollViewDidEndScrollingAnimation` 에서 같은 그림의 가운데 칸으로 조용히 옮겨 줍니다.
    private func advance() {
        let width = scrollView.bounds.width
        guard width > 0, window != nil else { return }

        let next = currentSlot + 1
        guard Self.pageOrder.indices.contains(next) else { return }

        scrollView.setContentOffset(CGPoint(x: width * CGFloat(next), y: 0), animated: true)
    }
}

extension PaywallCarouselView: UIScrollViewDelegate {

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0 else { return }

        let slot = Int((scrollView.contentOffset.x / width).rounded())
        guard Self.pageOrder.indices.contains(slot) else { return }

        currentSlot = slot
        dotsView.currentPage = Self.pageOrder[slot]
    }

    /// 사용자가 직접 넘기기 시작하면 자동 넘김을 멈춥니다.
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        stopAutoScroll()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        wrapIfNeeded(scrollView)
        startAutoScroll()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        wrapIfNeeded(scrollView)
    }

    /// 천천히 끌었다 놓으면 감속이 없어 `DidEndDecelerating` 이 오지 않습니다.
    /// 그때 덧댄 칸에 멈춰 있으면 다음 스와이프가 끝으로 막히므로 여기서도 챙깁니다.
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        // 감속이 남아 있으면 `DidEndDecelerating` 에서 챙깁니다.
        guard !decelerate else { return }
        wrapIfNeeded(scrollView)
        startAutoScroll()
    }

    /// 덧댄 칸에 멈췄으면 같은 그림의 가운데 칸으로 옮깁니다. 애니메이션 없이 바꿔 티가 나지 않습니다.
    private func wrapIfNeeded(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0 else { return }

        let lastSlot = Self.pageOrder.count - 1
        let slot = Int((scrollView.contentOffset.x / width).rounded())

        let target: Int
        if slot == lastSlot {
            target = Self.firstRealSlot
        } else if slot == 0 {
            target = lastSlot - 1
        } else {
            return
        }

        currentSlot = target
        scrollView.setContentOffset(CGPoint(x: width * CGFloat(target), y: 0), animated: false)
    }
}
