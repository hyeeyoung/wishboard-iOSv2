//
//  PaywallViewController.swift
//  WishboardV2
//
//  Wish Board Plus 결제 유도 화면.
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import Combine
import Core

final class PaywallViewController: UIViewController {

    // MARK: - 설정값

    /// 좌우 여백
    private static let sideInset: CGFloat = 24
    /// 카루셀 카드 비율. 에셋이 327x451 이라 그 비율을 유지합니다.
    private static let carouselAspectRatio: CGFloat = 451.0 / 327.0
    /// 플로팅 영역 바로 위에 깔리는 그라데이션 높이
    private static let gradientHeight: CGFloat = 36

    /// 'Wish Board Plus' 딱지 글씨. 유의사항 화면도 같은 걸 씁니다.
    ///
    /// 목업에서 글자 폭과 높이를 재 보면 Montserrat SemiBold 12 입니다.
    /// TypoStyle 의 Montserrat 는 14pt 아래로 SemiBold 가 없어 여기서 직접 만듭니다.
    static let plusBadgeFont: UIFont = {
        if let font = UIFont(name: "Montserrat-SemiBold", size: 12) {
            return font
        }
        return TypoStyle.SuitH5.font
    }()

    private let entryPoint: PaywallEntryPoint
    private let store = SubscriptionStore.shared
    private var cancellables = Set<AnyCancellable>()

    private var selectedPlan: SubscriptionPlan = .yearly

    /// 구독 중인지. `store.isSubscribed` 를 직접 보지 않는 이유는, `@Published` 가 값이
    /// 바뀌기 **전에** 발행해서 sink 안에서 읽으면 옛 값이 나오기 때문입니다.
    private var isSubscribed = false
    private var isPurchasing = false
    /// 구매 복원이 도는 중인지. 두 번 누르면 같은 거래를 두 번 보냅니다.
    private var isRestoring = false

    // MARK: - 뷰

    private let scrollView = UIScrollView().then {
        $0.showsVerticalScrollIndicator = false
        $0.alwaysBounceVertical = true
    }

    private let contentView = UIView()

    /// 결제가 도는 동안 로딩이 덮을 영역.
    ///
    /// 닫기 버튼 아래쪽만 덮습니다. 아이템 등록 화면과 같은 방식이라, 결제가 길어져도
    /// 사용자가 화면을 빠져나갈 길은 남습니다.
    /// 로딩 중이 아닐 때 아래쪽 터치를 가로채지 않도록 꺼 둡니다.
    private let loadingContainerView = UIView().then {
        $0.isUserInteractionEnabled = false
    }

    private let closeButton = UIButton(type: .system).then {
        $0.setImage(Image.quit, for: .normal)
        $0.tintColor = .gray_700
    }

    private let titleLabel = UILabel().then {
        $0.numberOfLines = 0
        $0.textColor = .gray_700
    }

    private let subtitleLabel = UILabel().then {
        $0.numberOfLines = 0
        $0.textColor = .gray_600
    }

    private lazy var carouselView = PaywallCarouselView()

    private let secondSectionTitle = UILabel().then {
        $0.numberOfLines = 0
        $0.textColor = .gray_700
    }

    private let secondSectionImage = UIImageView().then {
        $0.image = Image.plusTotalPrice
        $0.contentMode = .scaleAspectFit
    }

    private let benefitTitleLabel = UILabel().then {
        $0.text = "Plus 전용 혜택이에요!"
        $0.font = TypoStyle.SuitH2.font
        $0.textColor = .gray_700
    }

    private let benefitStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 20
    }

    private let yearlyCard = SubscriptionPlanCard(plan: .yearly)
    private let monthlyCard = SubscriptionPlanCard(plan: .monthly)

    private let noticeBox = UIView().then {
        $0.backgroundColor = .gray_50
        $0.layer.cornerRadius = 12
    }

    private let noticeTitleLabel = UILabel().then {
        $0.text = "결제 전 꼭 확인해 주세요"
        $0.font = TypoStyle.SuitH2.font
        $0.textColor = .gray_700
    }

    private let noticeBulletStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 8
    }

    /// 구독 중일 때 글머리표 자리에 대신 들어가는 한 문단.
    private let noticeBodyLabel = UILabel().then {
        $0.numberOfLines = 0
        $0.textColor = .gray_600
        $0.isHidden = true
    }

    private let fullTermsButton = UIButton(type: .system)
    private let useTermButton = UIButton(type: .system)
    private let privacyTermButton = UIButton(type: .system)

    /// 구독 중인 사용자에게만 보이는 해지 버튼
    private let cancelButton = UIButton(type: .system).then {
        $0.backgroundColor = .gray_100
        // 높이 36 에 반경 12 입니다. 반경을 높이의 절반(18)으로 두면 알약이 됩니다.
        $0.layer.cornerRadius = 12
        $0.isHidden = true
    }

    // MARK: 하단 플로팅

    /// 배경을 깔지 않습니다. 흰 배경은 그라데이션 아래쪽(`floatingBackground`)만 맡습니다.
    private let floatingContainer = UIView()

    /// 그라데이션 아래를 덮는 흰 바탕.
    private let floatingBackground = UIView().then {
        $0.backgroundColor = .white
    }

    private let gradientView = UIView()
    private let gradientLayer = CAGradientLayer()

    private let floatingNoticeLabel = UILabel().then {
        $0.numberOfLines = 0
        $0.textAlignment = .center
        $0.textColor = .gray_600
    }

    private let ctaButton = UIButton(type: .system).then {
        $0.backgroundColor = .gray_700
        $0.layer.cornerRadius = 14
    }

    private let restoreButton = UIButton(type: .system)

    // MARK: - 생성

    init(entryPoint: PaywallEntryPoint) {
        self.entryPoint = entryPoint
        super.init(nibName: nil, bundle: nil)
    }

    /// 띄울 때 쓰는 입구.
    ///
    /// 유의사항·약관 화면이 이 화면 위로 쌓이고 각자 뒤로가기를 갖고 있어서,
    /// 내비게이션 컨트롤러에 담아 띄웁니다. 상단바는 화면마다 직접 그리므로 숨깁니다.
    static func makePresentable(entryPoint: PaywallEntryPoint) -> UIViewController {
        let nav = UINavigationController(rootViewController: PaywallViewController(entryPoint: entryPoint))
        nav.isNavigationBarHidden = true
        nav.modalPresentationStyle = .fullScreen
        return nav
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 생명주기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        navigationController?.isNavigationBarHidden = true

        setupLayout()
        setupTexts()
        setupActions()
        bindStore()

        _Concurrency.Task {
            await store.loadProducts()
            await store.refreshStatus()
        }
    }

    /// 카루셀 자동 넘김은 이 화면이 보이는 동안에만 돌립니다.
    ///
    /// 뷰가 창에서 빠지는 건 카루셀이 스스로 알아채지만, 유의사항·약관 화면이 **위로 덮는**
    /// 경우는 뷰가 창에 그대로 남아 알아채지 못합니다. 그동안에도 4초마다 넘어가 버리므로
    /// 화면 단위로도 꺼 줍니다.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        carouselView.startAutoScroll()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        carouselView.stopAutoScroll()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        gradientLayer.frame = gradientView.bounds
        // 플로팅이 가리는 만큼 스크롤 내용 아래에 여유를 둡니다.
        let inset = store.isSubscribed ? 0 : floatingContainer.bounds.height
        scrollView.contentInset.bottom = inset
        scrollView.verticalScrollIndicatorInsets.bottom = inset
    }

    // MARK: - 레이아웃

    private func setupLayout() {
        view.addSubview(scrollView)
        view.addSubview(closeButton)
        view.addSubview(floatingContainer)
        scrollView.addSubview(contentView)

        // 결제하기 버튼(플로팅)까지 덮어야 해서 가장 마지막에 올립니다.
        view.addSubview(loadingContainerView)
        loadingContainerView.snp.makeConstraints { make in
            make.top.equalTo(closeButton.snp.bottom).offset(8)
            make.horizontalEdges.bottom.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.width.height.equalTo(32)
        }

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(closeButton.snp.bottom).offset(8)
            make.horizontalEdges.bottom.equalToSuperview()
        }

        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(scrollView)
        }

        // 목업에서 재 보면 Montserrat SemiBold 12 입니다. TypoStyle 에 같은 조합이 없어 직접 만듭니다.
        let plusBadge = PillLabel(text: "Wish Board Plus",
                                  font: Self.plusBadgeFont,
                                  textColor: .white,
                                  backgroundColor: .gray_700,
                                  inset: UIEdgeInsets(top: 7, left: 11, bottom: 7, right: 11))

        // cancelButton 은 setupTermLinks 의 스택뷰가 품습니다.
        [plusBadge, titleLabel, subtitleLabel, carouselView, secondSectionTitle,
         secondSectionImage, benefitTitleLabel, benefitStack, yearlyCard, monthlyCard,
         noticeBox].forEach { contentView.addSubview($0) }

        let inset = Self.sideInset

        plusBadge.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(inset)
            make.top.equalToSuperview().offset(24)
        }

        titleLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(plusBadge.snp.bottom).offset(22)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
        }

        carouselView.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(subtitleLabel.snp.bottom).offset(36)
            // 카드 높이 + 인디케이터 영역
            make.height.equalTo(carouselView.snp.width).multipliedBy(Self.carouselAspectRatio).offset(PaywallCarouselView.indicatorAreaHeight)
        }

        secondSectionTitle.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(carouselView.snp.bottom).offset(72)
        }

        secondSectionImage.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(secondSectionTitle.snp.bottom).offset(36)
            make.height.equalTo(secondSectionImage.snp.width).multipliedBy(319.0 / 327.0)
        }

        benefitTitleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(inset)
            make.top.equalTo(secondSectionImage.snp.bottom).offset(72)
        }

        benefitStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(benefitTitleLabel.snp.bottom).offset(20)
        }

        yearlyCard.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(benefitStack.snp.bottom).offset(44)
        }

        monthlyCard.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(yearlyCard.snp.bottom).offset(12)
        }

        noticeBox.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.top.equalTo(monthlyCard.snp.bottom).offset(36)
        }

        setupNoticeBox()
        setupTermLinks()

        cancelButton.snp.makeConstraints { make in
            make.height.equalTo(36)
            make.width.greaterThanOrEqualTo(96)
        }

        setupFloatingArea()
    }

    private func setupNoticeBox() {
        fullTermsButton.setAttributedTitle(
            Self.underlined("구독 유의사항 전체 보기", typo: .SuitH4, color: .gray_700), for: .normal)
        fullTermsButton.contentHorizontalAlignment = .leading

        // 글머리표(미구독)와 한 문단(구독 중) 중 한쪽만 보입니다. 스택에 담아 두면
        // 숨긴 쪽의 자리와 그 뒤 간격까지 같이 접혀, 아래 링크가 알아서 따라 올라옵니다.
        let noticeStack = UIStackView(arrangedSubviews: [
            noticeTitleLabel, noticeBulletStack, noticeBodyLabel, fullTermsButton,
        ]).then {
            $0.axis = .vertical
            $0.alignment = .fill
        }
        noticeStack.setCustomSpacing(12, after: noticeTitleLabel)
        noticeStack.setCustomSpacing(20, after: noticeBulletStack)
        noticeStack.setCustomSpacing(20, after: noticeBodyLabel)

        noticeBox.addSubview(noticeStack)
        noticeStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(20)
        }
    }

    private func setupTermLinks() {
        useTermButton.setAttributedTitle(
            Self.underlined("이용약관", typo: .SuitB4, color: .gray_600), for: .normal)
        privacyTermButton.setAttributedTitle(
            Self.underlined("개인정보처리방침", typo: .SuitB4, color: .gray_600), for: .normal)

        let linkStack = UIStackView(arrangedSubviews: [useTermButton, privacyTermButton]).then {
            $0.axis = .horizontal
            $0.spacing = 20
        }

        // 해지 버튼은 구독 중일 때만 보입니다. 스택뷰에 담아 두면 숨겼을 때 자리도 같이 접힙니다.
        let tailStack = UIStackView(arrangedSubviews: [linkStack, cancelButton]).then {
            $0.axis = .vertical
            $0.alignment = .center
            $0.spacing = 28
        }
        contentView.addSubview(tailStack)

        tailStack.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(noticeBox.snp.bottom).offset(28)
            make.bottom.equalToSuperview().offset(-40)
        }
    }

    private func setupFloatingArea() {
        floatingContainer.addSubview(floatingBackground)
        floatingContainer.addSubview(gradientView)
        floatingContainer.addSubview(floatingNoticeLabel)
        floatingContainer.addSubview(ctaButton)
        floatingContainer.addSubview(restoreButton)

        // 위쪽이 투명한 흰색에서 아래로 갈수록 불투명해지면서 스크롤 내용을 덮습니다.
        gradientLayer.colors = [UIColor.white.withAlphaComponent(0).cgColor,
                                UIColor.white.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        gradientView.layer.addSublayer(gradientLayer)
        gradientView.isUserInteractionEnabled = false

        floatingContainer.snp.makeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
        }

        gradientView.snp.makeConstraints { make in
            make.horizontalEdges.top.equalToSuperview()
            make.height.equalTo(Self.gradientHeight)
        }

        // 그라데이션이 흰 배경 위에 깔려 있으면 흰색 위에 흰색이라 아무것도 안 보입니다.
        // 그라데이션 구간은 비워 두고, 그 아래부터만 흰색으로 덮습니다.
        floatingBackground.snp.makeConstraints { make in
            make.horizontalEdges.bottom.equalToSuperview()
            make.top.equalTo(gradientView.snp.bottom)
        }

        floatingNoticeLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(Self.sideInset)
            make.top.equalTo(gradientView.snp.bottom)
        }

        ctaButton.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(Self.sideInset)
            make.top.equalTo(floatingNoticeLabel.snp.bottom).offset(12)
            make.height.equalTo(56)
        }

        restoreButton.setAttributedTitle(
            Self.underlined("구매 복원", typo: .SuitB4, color: .gray_600), for: .normal)
        restoreButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(ctaButton.snp.bottom).offset(12)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-8)
            make.height.equalTo(24)
        }
    }

    // MARK: - 문구

    private func setupTexts() {
        titleLabel.text = "컬렉션으로 여러 폴더를\n하나로 모아 정리해 보세요"
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitH0)

        subtitleLabel.text = "신발 › 부츠 · 로퍼처럼 카테고리를 한 단계 더 나눠\n정리할 수 있어요."
        subtitleLabel.textColor = .gray_600
        subtitleLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD1)

        secondSectionTitle.text = "위시템은 모두 얼마일까?\n폴더 내 아이템의 총 가격을\n확인해 보세요"
        secondSectionTitle.textColor = .gray_700
        secondSectionTitle.setTypoStyleWithMultiLine(typoStyle: .SuitH0)

        setupBenefits()
        setupNoticeBullets()
        updatePlanCards()
        updateFloatingTexts()
    }

    private func setupBenefits() {
        let rows: [(String, String, Bool, PaywallEntryPoint)] = [
            ("컬렉션으로 폴더 모으기",
             "컬렉션 안에 여러 폴더를 만들고, 위시템을 나눠 정리해요.",
             true, .collection),
            ("폴더별 총 가격 확인",
             "폴더에 담긴 아이템의 가격을 합산해 보여줘요.",
             false, .folderTotalPrice),
            ("아이템 저장 후 광고 제거",
             "아이템을 저장할 때 광고 없이 즉시 저장해요.",
             false, .myPage),
        ]

        for (title, description, showsGuide, matchingEntry) in rows {
            // 마이페이지로 들어왔을 때는 어떤 줄에도 딱지를 붙이지 않습니다.
            let showsBadge = entryPoint != .myPage && entryPoint == matchingEntry
            let row = PaywallBenefitRow(title: title,
                                        description: description,
                                        showsGuideLink: showsGuide,
                                        badgeText: showsBadge ? "지금 보는 기능" : nil)
            row.onGuideTapped = { [weak self] in
                self?.presentCollectionFolderGuide()
            }
            benefitStack.addArrangedSubview(row)
        }
    }

    private func setupNoticeBullets() {
        let bullets = [
            "구독은 결제한 App Store 에서 해지할 수 있어요.",
            "결제 후 7일 이내이고 Plus 기능을 쓰지 않았다면 청약철회(전액 환불)를 요청할 수 있어요. 컬렉션 생성·총 가격 확인 등 기능을 쓴 뒤에는 철회가 제한될 수 있어요.",
            "구독이 끝나면 컬렉션 내 하위 폴더는 지워지지 않고 조회·삭제만 할 수 있어요. 다시 구독하면 바로 복원돼요.",
        ]
        bullets.forEach { noticeBulletStack.addArrangedSubview(Self.bulletRow($0)) }
    }

    // MARK: - 동작

    private func setupActions() {
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        yearlyCard.addTarget(self, action: #selector(yearlyTapped), for: .touchUpInside)
        monthlyCard.addTarget(self, action: #selector(monthlyTapped), for: .touchUpInside)
        ctaButton.addTarget(self, action: #selector(purchaseTapped), for: .touchUpInside)
        restoreButton.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)
        fullTermsButton.addTarget(self, action: #selector(fullTermsTapped), for: .touchUpInside)
        useTermButton.addTarget(self, action: #selector(useTermTapped), for: .touchUpInside)
        privacyTermButton.addTarget(self, action: #selector(privacyTermTapped), for: .touchUpInside)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
    }

    private func bindStore() {
        store.$products
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updatePlanCards()
                self?.updateFloatingTexts()
                self?.updateCTAAvailability()
            }
            .store(in: &cancellables)

        // `isEligibleForTrial` 은 `products` 가 채워진 **뒤에** 비동기로 정해집니다.
        // `$products` 만 구독하면 문구가 옛 값으로 굳으므로 따로 받습니다.
        store.$isEligibleForTrial
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updatePlanCards()
                self?.updateFloatingTexts()
            }
            .store(in: &cancellables)

        // 위시보드 계정의 체험 이력은 서버 응답이 와야 압니다. 화면을 먼저 띄운 뒤
        // 답이 오는 경우가 있어, 그때 문구를 다시 그립니다.
        // `membership` 의 `.none(trialAvailable:)` 이 그 이력을 담고 있습니다.
        store.$membership
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updatePlanCards()
                self?.updateFloatingTexts()
            }
            .store(in: &cancellables)

        store.$isLoadingProducts
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateCTAAvailability() }
            .store(in: &cancellables)

        store.$isSubscribed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isSubscribed in
                self?.applySubscribedState(isSubscribed)
            }
            .store(in: &cancellables)
    }

    /// 가격을 못 받은 상태에서 결제를 누르면 오류만 나므로, 받을 때까지 버튼을 잠급니다.
    private func updateCTAAvailability() {
        guard !isPurchasing else { return }
        ctaButton.isEnabled = store.product(for: selectedPlan) != nil
        ctaButton.alpha = ctaButton.isEnabled ? 1 : 0.4
    }

    /// 구독 중이면 플로팅 영역 대신 해지 버튼을 보여 줍니다.
    private func applySubscribedState(_ isSubscribed: Bool) {
        self.isSubscribed = isSubscribed
        floatingContainer.isHidden = isSubscribed
        cancelButton.isHidden = !isSubscribed

        cancelButton.setAttributedTitle(
            NSAttributedString(string: "해지하기", attributes: [
                .font: TypoStyle.SuitB2.font as Any,
                .foregroundColor: UIColor.gray_700,
            ]), for: .normal)

        // 이미 구독 중이면 요금제를 고를 일이 없습니다.
        // 터치를 막고, 테두리도 두 장 다 회색으로 둡니다.
        yearlyCard.isUserInteractionEnabled = !isSubscribed
        monthlyCard.isUserInteractionEnabled = !isSubscribed
        updatePlanCards()
        updateNoticeBox(isSubscribed)

        view.setNeedsLayout()
    }

    /// 콜아웃 상자의 내용을 상태에 맞춰 바꿉니다.
    ///
    /// 미구독일 때는 결제 전 확인 사항을 글머리표로 늘어놓고, 구독 중일 때는
    /// 요금제를 바꾸는 방법을 한 문단으로 안내합니다. 바뀌는 건 내용뿐이고
    /// 글씨(제목 `SuitH2`, 본문 `SuitD3`)와 아래 '구독 유의사항 전체 보기' 는 그대로입니다.
    private func updateNoticeBox(_ isSubscribed: Bool) {
        noticeBulletStack.isHidden = isSubscribed
        noticeBodyLabel.isHidden = !isSubscribed

        if isSubscribed {
            noticeTitleLabel.text = "요금제를 바꾸고 싶다면"

            noticeBodyLabel.text = "지금 구독을 해지하고, 이용 기간이 끝난 뒤 새 요금제로 구독해 주세요. "
                + "해지해도 남은 기간에는 Plus를 계속 쓸 수 있어요."
            noticeBodyLabel.textColor = .gray_600
            noticeBodyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        } else {
            noticeTitleLabel.text = "결제 전 꼭 확인해 주세요"
        }
    }

    private func updatePlanCards() {
        let monthlyEquivalent = store.monthlyEquivalentText()

        var yearlyCaption = ""
        if let monthlyEquivalent {
            yearlyCaption = "월 \(monthlyEquivalent) · "
        }
        yearlyCaption += Self.planCaption(for: .yearly, store: store, suffix: "매년 결제")

        yearlyCard.configure(price: store.priceText(for: .yearly), caption: yearlyCaption)

        monthlyCard.configure(price: store.priceText(for: .monthly),
                              caption: Self.planCaption(for: .monthly, store: store, suffix: "매월 결제"))

        // 딱지는 연간을 고른 동안에만 띄웁니다. 월간을 고르면 테두리만 옮겨 가고 딱지는 숨깁니다.
        //
        // 이미 Plus 를 쓰는 중(구독·체험)이면 띄우지 않습니다. 지금 결제할 일이 없는데
        // 할인을 권하는 말이 남아 있으면 곧 결제되는 것처럼 보입니다. 이때는 카드도
        // 고를 수 없게 꺼 두므로(`showsSelection`), 딱지만 남으면 더 어색합니다.
        //
        // 체험 이력 유무와는 무관합니다. 아직 Plus 가 아니면 결제할 수 있으니 띄웁니다.
        // 퍼센트 숫자는 상품을 받으면 바뀝니다.
        let percent = store.yearlyDiscountPercent() ?? SubscriptionStore.defaultYearlyDiscountPercent
        yearlyCard.setDiscountBadge("약 \(percent)% 할인 🎉",
                                    isHidden: isSubscribed || selectedPlan != .yearly)

        // 구독 중이면 고를 일이 없으니 어느 쪽도 고르지 않은 모양(회색 테두리)으로 둡니다.
        let showsSelection = !isSubscribed
        yearlyCard.setSelected(showsSelection && selectedPlan == .yearly)
        monthlyCard.setSelected(showsSelection && selectedPlan == .monthly)
    }

    /// 요금제 카드의 설명 문구.
    ///
    /// 체험 문구는 **실제로 체험이 붙을 때만** 보여 줍니다. `trialDays(for:)` 만 보면
    /// 안 됩니다. 그 값은 App Store 상품에 혜택이 달려 있는지만 알려 주기 때문에,
    /// 이미 체험을 써 본 계정에도 "7일 무료 체험" 이 그대로 뜹니다.
    ///
    /// 위시보드 계정의 체험 이력은 **서버만** 알고, `canStartFreeTrial(for:)` 이
    /// 서버 이력과 스토어 자격을 합쳐서 판단합니다. 아래 플로팅 영역도 같은 함수를
    /// 보기 때문에, 한 화면에서 카드와 안내 문구가 서로 어긋나는 일이 없습니다.
    private static func planCaption(for plan: SubscriptionPlan,
                                    store: SubscriptionStore,
                                    suffix: String) -> String {
        guard store.canStartFreeTrial(for: plan) else { return suffix }
        let days = store.trialDays(for: plan) ?? 7
        return "\(days)일 무료 체험 후 \(suffix)"
    }

    /// 고른 요금제에 맞춰 플로팅 영역 문구와 버튼 글씨를 바꿉니다.
    private func updateFloatingTexts() {
        let plan = selectedPlan
        let price = store.priceText(for: plan) ?? "-"

        // 굵게 보여 줄 구간, 안내 문구, 버튼 글씨가 체험 대상이냐에 따라 함께 갈립니다.
        //
        // 굵은 구간이 **여럿일 수 있어** 배열입니다. 체험 문구는 할 일(결제 동의)과
        // 그 결과(언제 얼마가 빠지는지)를 각각 짚어 줘야 해서 두 군데입니다.
        let emphases: [String]
        let notice: String
        let buttonTitle: String

        if store.canStartFreeTrial(for: plan) {
            let endDate = store.trialEndDateText(for: plan) ?? "-"
            // **동의는 스토어에서 애플이 받습니다.** 한국은 체험에서 정가로 넘어갈 때
            // 고객 동의가 필요해서, 동의하지 않으면 유료로 이어지지 않고 그냥 끝납니다.
            // 그래서 '자동으로 전환된다' 가 아니라 '동의해야 이어진다' 로 적습니다.
            let action = "스토어에서 결제에 동의"
            let schedule = "\(endDate)부터 \(plan.chargeCyclePhrase) \(price)"
            emphases = [action, schedule]
            notice = """
            체험이 끝난 뒤에도 계속 이용하려면
            \(action)해 주세요.
            동의하면 \(schedule)이 자동 결제돼요.
            """
            let days = store.trialDays(for: plan) ?? 7
            buttonTitle = "\(days)일 무료 체험 후 \(plan.title) Plus 시작하기"
        } else {
            // 체험 이력이 있어 **첫 결제부터 돈이 빠지는** 경우입니다.
            // '체험 후' 라고 하면 안 됩니다. 이 사람은 체험 없이 바로 결제됩니다.
            //
            // 지금 빠지는 금액을 앞에 두고, 이후 주기를 뒤에 붙입니다.
            // (`지금 19,000원이 결제되고, 이후 매년 자동 결제돼요.`)
            //
            // **'유료 전환에 동의' 문구는 넣지 않습니다.** 체험이 없어 전환이랄 것도
            // 없고, 지금 바로 결제된다는 사실이 이미 앞 문장에 다 들어 있습니다.
            let charge = "\(price)이 결제"
            emphases = [charge]
            notice = "지금 \(charge)되고, 이후 \(plan.chargeCyclePhrase) 자동 결제돼요."
            buttonTitle = "\(plan.title) Plus 시작하기"
        }

        floatingNoticeLabel.text = notice
        floatingNoticeLabel.textColor = .gray_600
        floatingNoticeLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        Self.centerAlign(floatingNoticeLabel)
        // 한 구간씩 이어서 굵게 합니다. `emphasize` 가 라벨의 현재 값을 읽어 다시 쓰기
        // 때문에, 두 번째 호출이 첫 번째 결과를 지우지 않습니다.
        emphases.forEach { Self.emphasize(floatingNoticeLabel, substring: $0, typo: .SuitH5) }

        ctaButton.setAttributedTitle(
            NSAttributedString(string: buttonTitle, attributes: [
                .font: TypoStyle.SuitH3.font as Any,
                .foregroundColor: UIColor.white,
            ]), for: .normal)

        view.setNeedsLayout()
    }

    // MARK: - 액션

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func yearlyTapped() {
        selectedPlan = .yearly
        updatePlanCards()
        updateFloatingTexts()
        updateCTAAvailability()
    }

    @objc private func monthlyTapped() {
        selectedPlan = .monthly
        updatePlanCards()
        updateFloatingTexts()
        updateCTAAvailability()
    }

    @objc private func purchaseTapped() {
        // 스크린 타임에서 인앱 구입을 꺼 둔 기기입니다. 눌러 봐야 결제가 안 돼서
        // 시트를 띄우는 대신 왜 안 되는지 알려 줍니다.
        guard store.canMakePayments else {
            SnackBar.shared.show(type: .purchaseRestricted)
            return
        }

        guard !isPurchasing else { return }
        isPurchasing = true
        ctaButton.isEnabled = false
        showPurchaseLoading()

        _Concurrency.Task { @MainActor in
            defer {
                self.isPurchasing = false
                self.updateCTAAvailability()
                self.hidePurchaseLoading()
            }
            do {
                let outcome = try await store.purchase(selectedPlan)
                switch outcome {
                case .success:
                    // 여기까지 왔으면 서버 반영까지 끝났습니다(`purchase` 안에서 `/verify`
                    // 응답의 membership 을 이미 입혔습니다). `$membership` 구독으로 들어오는
                    // 값은 메인 큐를 한 번 더 타서, 그걸 기다리면 그 사이 **결제가 끝난 화면에
                    // 결제하기 버튼이 그대로 살아 있습니다.** 기다리지 않고 바로 맞춥니다.
                    applySubscribedState(store.isSubscribed)

                    // 애플 결제 시트가 닫히는 중에 바로 띄우면 UIKit 이 그냥 무시합니다.
                    // 한 턴 미뤄 닫힘이 끝난 뒤에 올립니다.
                    let snackBar = purchaseSnackBar()
                    DispatchQueue.main.async { [weak self] in
                        self?.presentUsageConsentIfNeeded {
                            SnackBar.shared.show(type: snackBar)
                        }
                    }
                case .cancelled:
                    break

                case .unknown:
                    // 여기까지 오면 결제가 됐는지조차 모릅니다. 구독 상태를 다시 맞춰 두면
                    // 실제로는 결제가 끝난 경우에 결제하기 버튼이 그대로 남지 않습니다.
                    applySubscribedState(store.isSubscribed)
                    SnackBar.shared.show(type: .errorMessage)

                case .pending:
                    // 구입 요청(Ask to Buy) 승인 대기입니다. 보호자 승인이 필요한 자녀 계정에서
                    // 생깁니다. 아무 반응이 없으면 실패한 줄 알고 또 누릅니다.
                    SnackBar.shared.show(type: .purchasePending)

                case .verifyPending:
                    // 결제는 됐습니다. 거래를 남겨 뒀으니 다음 실행 때 서버에 다시 보냅니다.
                    // 서버가 아직 몰라도 StoreKit 기준으로는 구독 중이라, 화면도 맞춰 둡니다.
                    // 그러지 않으면 결제가 끝났는데 결제하기 버튼이 다시 눌립니다.
                    applySubscribedState(store.isSubscribed)
                    SnackBar.shared.show(type: .verifyRetrying)

                case .verifyRejected(let isConflict, let message):
                    SnackBar.shared.show(type: Self.rejectionSnackBar(isConflict: isConflict,
                                                                      message: message))
                }
            } catch {
                SnackBar.shared.show(type: .errorMessage)
            }
        }
    }

    /// 결제가 도는 동안 로딩을 덮습니다.
    ///
    /// 아이템 등록·수정과 같은 공용 로딩뷰이고, 입력한 내용이 비쳐 보이도록 딤드로 덮습니다.
    private func showPurchaseLoading() {
        loadingContainerView.isUserInteractionEnabled = true
        LoadingView.show(in: loadingContainerView, background: .dimmed)
    }

    private func hidePurchaseLoading() {
        LoadingView.hide(in: loadingContainerView)
        loadingContainerView.isUserInteractionEnabled = false
    }

    /// 서버가 받아 주지 않았을 때 띄울 스낵바를 고릅니다.
    ///
    /// 409 는 서버 문구를 그대로 보여 줍니다. "다른 계정에서 이용 중인 구독이에요" 와
    /// "다른 요청이 같은 데이터를 수정 중입니다" 가 같은 409 로 오는데, 코드로는 못 가르고
    /// 서버 문구는 각각 맞는 말이라 그대로 띄우는 쪽이 정확합니다.
    ///
    /// 400·401 문구는 사용자에게 보여 줄 말이 아니라 일반 오류로 갈음합니다.
    private static func rejectionSnackBar(isConflict: Bool, message: String?) -> SnackBarType {
        guard isConflict else { return .errorMessage }
        guard let message, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .verifyConflict
        }
        return .custom(message)
    }

    @objc private func restoreTapped() {
        // 복원은 이 Apple 계정의 거래를 하나씩 서버에 보내 확인합니다. 거래가 여럿이면
        // `/verify` 도 그만큼 돌아서 몇 초씩 걸립니다. 그동안 아무 변화가 없으면
        // **눌리지 않은 줄 알고 또 누르게 되므로** 결제와 같은 로딩으로 덮습니다.
        guard !isRestoring else { return }
        isRestoring = true
        restoreButton.isEnabled = false
        showPurchaseLoading()

        _Concurrency.Task { @MainActor in
            defer {
                self.isRestoring = false
                self.restoreButton.isEnabled = true
                self.hidePurchaseLoading()
            }
            do {
                switch try await store.restore() {
                case .restored:
                    // 결제 때와 같은 이유로, `$membership` 을 기다리지 않고 바로 맞춥니다.
                    // 기다리면 복원이 끝난 화면에 결제하기 버튼이 잠깐 그대로 남습니다.
                    applySubscribedState(store.isSubscribed)
                    SnackBar.shared.show(type: .restoreSubscriptionSuccess)
                case .empty:
                    // 복원할 게 없었을 때도 알려 줘야 사용자가 다시 누르지 않습니다.
                    SnackBar.shared.show(type: .restoreSubscriptionEmpty)
                case .rejected(let message):
                    SnackBar.shared.show(type: Self.rejectionSnackBar(isConflict: true,
                                                                      message: message))
                case .cancelled:
                    // 로그인 창을 닫았습니다. 직접 그만둔 것이라 알릴 말이 없습니다.
                    break
                }
            } catch {
                SnackBar.shared.show(type: .errorMessage)
            }
        }
    }

    @objc private func fullTermsTapped() {
        navigationController?.pushViewController(SubscriptionTermsViewController(), animated: true)
    }

    @objc private func useTermTapped() {
        presentWebView(Storage.plusUseTermURL.rawValue, title: "이용약관")
    }

    @objc private func privacyTermTapped() {
        presentWebView(Storage.plusPrivacyTermURL.rawValue, title: "개인정보 처리방침")
    }

    @objc private func cancelTapped() {
        // 해지는 결제한 스토어에서만 됩니다. 다른 스토어에서 결제한 구독을 애플 구독 관리
        // 화면으로 보내면 아무것도 없는 화면만 보게 됩니다.
        //
        // 서버 답을 아직 못 받았으면(nil) 이 기기에서 결제한 것으로 봅니다.
        // 구독 중으로 보이는 근거가 StoreKit 권한뿐인 상황이라 그쪽이 맞습니다.
        switch store.purchasedStore {
        case .none, .some(.apple):
            break
        case .some(.google):
            SnackBar.shared.show(type: .cancelOnGooglePlay)
            return
        case .some(.other):
            SnackBar.shared.show(type: .cancelOnOtherStore)
            return
        }

        let sheet = CancelSubscriptionBottomSheet()
        sheet.onConfirmCancel = { [weak self] in
            _Concurrency.Task { @MainActor in
                guard let self else { return }
                await self.store.openManageSubscriptions()

                // 시트가 닫힌 뒤 서버 DB 를 맞춥니다. 아래 판단과 마이페이지 카드가
                // 모두 이 결과를 봅니다.
                self.showPurchaseLoading()
                await self.store.syncServerAfterStoreChange()
                self.hidePurchaseLoading()

                // 해지해도 결제한 기간이 끝날 때까지는 구독 권한이 남습니다.
                // 그래서 권한이 아니라 자동 갱신이 꺼졌는지를 봅니다.
                guard await self.store.willAutoRenew() == false else { return }

                // 해지한 뒤에는 이 화면에서 더 할 일이 없어 닫고 마이페이지에서 알립니다.
                self.dismiss(animated: true) {
                    SnackBar.shared.show(type: .subscriptionCancelled)
                }
            }
        }
        sheet.modalPresentationStyle = .overFullScreen
        present(sheet, animated: false)
    }

    // MARK: - 화면 이동

    private func presentCollectionFolderGuide() {
        let sheet = CollectionFolderGuideBottomSheet()
        sheet.modalPresentationStyle = .overFullScreen
        present(sheet, animated: false)
    }

    /// 결제 직후 동의 시트를 띄웁니다.
    ///
    /// 띄울지는 서버가 정합니다. 결제가 막 끝난 참이라 보통 `needsConsent` 가 `true` 로
    /// 내려오지만, 이미 답했거나 서버가 아직 결제를 반영하지 못했으면 뜨지 않습니다.
    /// 그 경우는 앱을 다시 켤 때 탭바에서 한 번 더 물어봅니다.
    /// 이용 기록 제공 동의 시트를 띄우고, **그 뒤에** `then` 을 실행합니다.
    ///
    /// 순서가 중요합니다. 시트는 같은 창에 나중에 붙는 쪽이 위로 올라오는데,
    /// 토스트를 먼저 띄우면 시트에 가려 보이지 않습니다. 시트가 붙은 뒤에 띄우면
    /// 토스트가 창의 맨 마지막 자식이 되어 시트 위에 남습니다.
    ///
    /// 시트를 띄울 필요가 없을 때도(이미 동의했거나, 다른 것이 떠 있거나) `presentIfNeeded`
    /// 는 그냥 돌아오므로 `then` 은 어느 쪽이든 실행됩니다.
    private func presentUsageConsentIfNeeded(then: (() -> Void)? = nil) {
        _Concurrency.Task { @MainActor in
            await UsageConsentBottomSheet.presentIfNeeded(from: self)
            then?()
        }
    }

    /// 결제가 끝난 직후 띄울 토스트.
    ///
    /// 체험으로 시작했는지 곧바로 결제됐는지는 **서버가 준 값**으로 가릅니다. StoreKit 의
    /// 체험 자격은 기기에 로그인된 Apple 계정 기준이라 위시보드 계정과 어긋날 수 있습니다.
    /// 여기까지 왔으면 `/verify` 응답이 이미 들어와 있어 바로 읽어도 됩니다.
    private func purchaseSnackBar() -> SnackBarType {
        guard store.membership == .freeTrial else { return .subscriptionStarted }
        // 며칠짜리인지는 스토어의 상품 정보에서 꺼냅니다. 숫자를 박아 두면 상품 설정이
        // 바뀌었을 때 문구만 사실과 달라집니다.
        return .freeTrialStarted(days: store.trialDays(for: selectedPlan))
    }

    private func presentWebView(_ urlString: String, title: String) {
        let vc = WebViewController()
        vc.webURL = urlString
        vc.setUpTitle(title)
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: - 작은 도구

    /// 가운데 정렬을 다시 입힙니다.
    ///
    /// `setTypoStyleWithMultiLine` 은 줄 간격을 맞추려고 문단 설정을 통째로 덮어쓰는데
    /// 그 설정에는 정렬이 없어서, 먼저 지정해 둔 `textAlignment` 가 묻혀 왼쪽으로 붙습니다.
    static func centerAlign(_ label: UILabel) {
        guard let attributed = label.attributedText else { return }

        let mutable = NSMutableAttributedString(attributedString: attributed)
        let range = NSRange(location: 0, length: mutable.length)
        mutable.enumerateAttribute(.paragraphStyle, in: range) { value, subRange, _ in
            let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
                ?? NSMutableParagraphStyle()
            style.alignment = .center
            mutable.addAttribute(.paragraphStyle, value: style, range: subRange)
        }
        label.attributedText = mutable
    }

    /// 문구 일부만 굵게 바꿉니다.
    ///
    /// `setTypoStyleWithMultiLine` 이 글꼴을 문구 전체에 한 번 입힌 뒤에 부르세요.
    /// 줄 간격과 `baselineOffset` 은 그대로 두고 글꼴만 갈아 끼웁니다.
    /// (같은 크기의 SUIT 끼리는 `lineHeight` 가 같아 줄 위치가 흔들리지 않습니다.)
    static func emphasize(_ label: UILabel, substring: String, typo: TypoStyle) {
        guard let attributed = label.attributedText,
              let range = attributed.string.range(of: substring) else { return }

        let nsRange = NSRange(range, in: attributed.string)
        let mutable = NSMutableAttributedString(attributedString: attributed)
        mutable.addAttribute(.font, value: typo.font, range: nsRange)
        label.attributedText = mutable
    }

    static func underlined(_ text: String, typo: TypoStyle, color: UIColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: typo.font as Any,
            .foregroundColor: color,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
    }

    /// 가운뎃점과 본문을 나란히 둔 한 줄. 두 번째 줄부터도 본문 왼쪽에 맞춰 들어갑니다.
    static func bulletRow(_ text: String) -> UIView {
        markedRow(marker: "•", text: text, typo: .SuitD3, color: .gray_600, markerWidth: 14)
    }

    /// 기호나 번호를 앞에 둔 한 줄. 유의사항 화면도 같은 걸 씁니다.
    ///
    /// `markerWidth` 는 기호와 본문 사이 간격까지 포함한 왼쪽 칸 전체의 너비입니다.
    /// 폭 없이 두면 본문이 길어질 때 레이아웃이 기호 쪽을 0 으로 눌러 버려,
    /// 긴 항목만 기호가 통째로 사라집니다.
    /// 세로는 `firstBaseline` 으로 맞춥니다. 위를 맞추면 본문의 줄 상자가 기호보다
    /// 높아서 기호만 한 줄 위로 떠 보입니다.
    static func markedRow(marker: String,
                          text: String,
                          typo: TypoStyle,
                          color: UIColor,
                          markerWidth: CGFloat) -> UIView {
        let container = UIView()

        let markerLabel = UILabel().then {
            $0.text = marker
            $0.textColor = color
        }
        markerLabel.setTypoStyleWithMultiLine(typoStyle: typo)

        let body = UILabel().then {
            $0.numberOfLines = 0
            $0.text = text
            $0.textColor = color
        }
        body.setTypoStyleWithMultiLine(typoStyle: typo)

        container.addSubview(markerLabel)
        container.addSubview(body)

        // 세로 위치는 본문이 정하고, 기호는 본문 첫 줄의 밑선에만 맞춥니다.
        markerLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.width.equalTo(markerWidth)
            make.firstBaseline.equalTo(body.snp.firstBaseline)
        }
        body.snp.makeConstraints { make in
            make.leading.equalTo(markerLabel.snp.trailing)
            make.trailing.top.bottom.equalToSuperview()
        }
        return container
    }
}
