//
//  SubscriptionTermsViewController.swift
//  WishboardV2
//
//  구독 유의사항 전문 화면. 웹뷰가 아니라 네이티브로 그립니다.
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import MessageUI
import Combine
import Core

final class SubscriptionTermsViewController: UIViewController {

    private static let sideInset: CGFloat = 20

    private let store = SubscriptionStore.shared
    private var cancellables = Set<AnyCancellable>()

    // 상품 응답이 늦게 와도 화면이 '-' 로 굳지 않도록 들고 있습니다.
    private let monthlyPriceLabel = UILabel()
    private let yearlyPriceLabel = UILabel()
    private let footnoteLabel = UILabel().then { $0.numberOfLines = 0 }

    // MARK: - 상단바

    private let navigationBar = UIView().then { $0.backgroundColor = .white }

    private let backButton = UIButton(type: .system).then {
        $0.setImage(Image.goBack, for: .normal)
        $0.tintColor = .gray_700
    }

    private let navigationTitleLabel = UILabel().then {
        $0.text = "구독 유의사항"
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
        $0.textAlignment = .center
    }

    // MARK: - 본문

    private let scrollView = UIScrollView().then {
        $0.showsVerticalScrollIndicator = false
    }

    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        // 섹션 사이에 구분선이 한 줄 들어가므로 위아래로 같은 간격을 둡니다.
        $0.spacing = 20
    }

    // MARK: - 생명주기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        navigationController?.isNavigationBarHidden = true

        setupLayout()
        buildContent()
        bindStore()

        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
    }

    // MARK: - 레이아웃

    private func setupLayout() {
        view.addSubview(navigationBar)
        view.addSubview(scrollView)
        navigationBar.addSubview(backButton)
        navigationBar.addSubview(navigationTitleLabel)
        scrollView.addSubview(contentStack)

        navigationBar.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(51)
        }
        backButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
            make.width.equalTo(18)
            make.height.equalTo(14)
        }
        navigationTitleLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(navigationBar.snp.bottom)
            make.horizontalEdges.bottom.equalToSuperview()
        }
        contentStack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.bottom.equalToSuperview().offset(-40)
            make.horizontalEdges.equalToSuperview().inset(Self.sideInset)
            make.width.equalTo(scrollView).offset(-Self.sideInset * 2)
        }
    }

    // MARK: - 내용

    private func buildContent() {
        contentStack.addArrangedSubview(makePriceHeader())

        // 섹션끼리는 구분선으로 나눕니다. 가격 안내와 맨 아래 링크 앞에는 넣지 않습니다.
        var sectionViews: [UIView] = Self.sections.map { makeSection($0) }
        // '구독이 끝나면' 은 라벨 + 설명 두 열이라 따로 만듭니다.
        sectionViews.append(makeAfterEndSection())
        sectionViews.append(contentsOf: Self.trailingSections.map { makeSection($0) })

        for (index, sectionView) in sectionViews.enumerated() {
            if index > 0 {
                contentStack.addArrangedSubview(Self.separator())
            }
            contentStack.addArrangedSubview(sectionView)
        }

        contentStack.addArrangedSubview(makeFooter())
    }

    /// 섹션 사이를 가르는 1pt 선.
    private static func separator() -> UIView {
        let line = UIView()
        line.backgroundColor = .gray_100
        line.snp.makeConstraints { make in
            make.height.equalTo(1)
        }
        return line
    }

    /// 회색 카드 안의 가격 안내. 금액은 모두 App Store 가 내려준 값입니다.
    private func makePriceHeader() -> UIView {
        let box = UIView().then {
            $0.backgroundColor = .gray_50
            $0.layer.cornerRadius = 12
        }

        let badge = PillLabel(text: "Wish Board Plus",
                              font: PaywallViewController.plusBadgeFont,
                              textColor: .white,
                              backgroundColor: .gray_700,
                              inset: UIEdgeInsets(top: 7, left: 11, bottom: 7, right: 11))

        let monthlyCard = Self.priceCard(title: "월간 구독",
                                         priceLabel: monthlyPriceLabel,
                                         caption: "매월 자동 결제")
        let yearlyCard = Self.priceCard(title: "연간 구독",
                                        priceLabel: yearlyPriceLabel,
                                        caption: "1년마다 자동 결제")

        let cardStack = UIStackView(arrangedSubviews: [monthlyCard, yearlyCard]).then {
            $0.axis = .horizontal
            $0.spacing = 8
            $0.distribution = .fillEqually
        }

        let footnote = footnoteLabel
        footnote.textColor = .gray_600

        box.addSubview(badge)
        box.addSubview(cardStack)
        box.addSubview(footnote)

        badge.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.top.equalToSuperview().offset(16)
        }
        cardStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(16)
            make.top.equalTo(badge.snp.bottom).offset(16)
        }
        footnote.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(16)
            make.top.equalTo(cardStack.snp.bottom).offset(16)
            make.bottom.equalToSuperview().offset(-16)
        }

        applyPrices()
        return box
    }

    /// App Store 응답을 기다렸다가 받는 대로 금액을 다시 씁니다.
    private func bindStore() {
        store.$products
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyPrices() }
            .store(in: &cancellables)

        _Concurrency.Task { @MainActor in
            await store.loadProducts()
        }
    }

    /// 아직 상품을 못 받았으면 금액 자리에 '-' 를 둡니다.
    private func applyPrices() {
        monthlyPriceLabel.text = store.priceText(for: .monthly) ?? "-"
        yearlyPriceLabel.text = store.priceText(for: .yearly) ?? "-"

        footnoteLabel.text = priceFootnoteText()
        footnoteLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
    }

    /// 두 요금제를 비교하는 한 문장.
    ///
    /// 비교 문장은 항상 붙입니다. 월간 상품을 못 받았을 때만 괄호 안 금액을 빼요.
    /// (금액은 App Store 가 내려준 값이라 지어낼 수 없습니다.)
    private func priceFootnoteText() -> String {
        let base = "표시 가격은 부가세가 포함된 금액이에요."
        let percent = store.yearlyDiscountPercent() ?? SubscriptionStore.defaultYearlyDiscountPercent

        guard let monthly = store.product(for: .monthly) else {
            return "\(base) 연간 구독은 월간 12개월보다 약 \(percent)% 저렴해요."
        }

        let twelveMonths = SubscriptionStore.formattedPrice(monthly.price * 12,
                                                            style: monthly.priceFormatStyle)
        return "\(base) 연간 구독은 월간 12개월(\(twelveMonths))보다 약 \(percent)% 저렴해요."
    }

    private static func priceCard(title: String, priceLabel: UILabel, caption: String) -> UIView {
        let card = UIView().then {
            $0.backgroundColor = .white
            $0.layer.cornerRadius = 10
        }

        let titleLabel = UILabel().then {
            $0.text = title
            $0.font = TypoStyle.SuitD3.font
            $0.textColor = .gray_600
        }
        priceLabel.font = TypoStyle.SuitH1.font
        priceLabel.textColor = .black_10
        priceLabel.adjustsFontSizeToFitWidth = true
        priceLabel.minimumScaleFactor = 0.7
        let captionLabel = UILabel().then {
            $0.text = caption
            $0.font = TypoStyle.SuitD3.font
            $0.textColor = .gray_300
        }

        [titleLabel, priceLabel, captionLabel].forEach { card.addSubview($0) }

        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(14)
            make.top.equalToSuperview().offset(14)
            make.trailing.lessThanOrEqualToSuperview().offset(-14)
        }
        priceLabel.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(14)
            make.top.equalTo(titleLabel.snp.bottom).offset(6)
        }
        captionLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(14)
            make.top.equalTo(priceLabel.snp.bottom).offset(6)
            make.bottom.equalToSuperview().offset(-14)
            make.trailing.lessThanOrEqualToSuperview().offset(-14)
        }
        return card
    }

    private func makeSection(_ section: Section) -> UIView {
        let container = UIView()

        let titleLabel = UILabel().then {
            $0.text = section.title
            $0.font = TypoStyle.SuitH3.font
            $0.textColor = .black_10
        }

        let itemStack = UIStackView().then {
            $0.axis = .vertical
            // 항목 사이는 4. 한 항목이 여러 줄이면 줄 간격(20)으로 이어집니다.
            $0.spacing = 4
        }

        for (index, text) in section.items.enumerated() {
            let marker = section.isNumbered ? "\(index + 1)." : "•"
            itemStack.addArrangedSubview(Self.markedRow(marker: marker, text: text))
        }

        container.addSubview(titleLabel)
        container.addSubview(itemStack)

        titleLabel.snp.makeConstraints { make in
            make.leading.top.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
        }
        itemStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.bottom.equalToSuperview()
        }
        return container
    }

    private func makeAfterEndSection() -> UIView {
        let container = UIView()

        let titleLabel = UILabel().then {
            $0.text = "구독이 끝나면"
            $0.font = TypoStyle.SuitH3.font
            $0.textColor = .black_10
        }

        let rowStack = UIStackView(arrangedSubviews: SubscriptionAfterEndRow.allRows.map {
            SubscriptionAfterEndRow.makeView($0)
        }).then {
            $0.axis = .vertical
            $0.spacing = 4
        }

        container.addSubview(titleLabel)
        container.addSubview(rowStack)

        titleLabel.snp.makeConstraints { make in
            make.leading.top.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
        }
        rowStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.bottom.equalToSuperview()
        }
        return container
    }

    private func makeFooter() -> UIView {
        let useTerm = UIButton(type: .system)
        let privacyTerm = UIButton(type: .system)
        let contact = UIButton(type: .system)

        useTerm.setAttributedTitle(
            PaywallViewController.underlined("이용약관", typo: .SuitD3, color: .gray_600), for: .normal)
        privacyTerm.setAttributedTitle(
            PaywallViewController.underlined("개인정보처리방침", typo: .SuitD3, color: .gray_600), for: .normal)
        contact.setAttributedTitle(
            PaywallViewController.underlined("문의하기", typo: .SuitD3, color: .gray_600), for: .normal)

        useTerm.addTarget(self, action: #selector(useTermTapped), for: .touchUpInside)
        privacyTerm.addTarget(self, action: #selector(privacyTermTapped), for: .touchUpInside)
        contact.addTarget(self, action: #selector(contactTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [useTerm, privacyTerm, contact]).then {
            $0.axis = .horizontal
            $0.spacing = 16
            $0.alignment = .center
        }

        let container = UIView()
        container.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
        }
        return container
    }

    /// 기호 또는 번호가 앞에 붙는 한 줄.
    private static func markedRow(marker: String, text: String) -> UIView {
        PaywallViewController.markedRow(marker: marker,
                                        text: text,
                                        typo: .SuitD2,
                                        color: .gray_600,
                                        markerWidth: 18)
    }

    // MARK: - 액션

    @objc private func backTapped() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func useTermTapped() {
        pushWebView(Storage.plusUseTermURL.rawValue, title: "이용약관")
    }

    @objc private func privacyTermTapped() {
        pushWebView(Storage.plusPrivacyTermURL.rawValue, title: "개인정보 처리방침")
    }

    private func pushWebView(_ urlString: String, title: String) {
        let vc = WebViewController()
        vc.webURL = urlString
        vc.setUpTitle(title)
        navigationController?.pushViewController(vc, animated: true)
    }
}

// MARK: - 문구

extension SubscriptionTermsViewController {

    struct Section {
        let title: String
        let items: [String]
        var isNumbered: Bool = false
    }

    /// '구독이 끝나면' 앞에 오는 문단들.
    ///
    /// 다른 스토어 안내는 빼고 App Store 기준으로만 적었습니다(#228 의 워딩 지침).
    static let sections: [Section] = [
        Section(title: "Plus 혜택", items: [
            "아이템 저장 후 나오는 광고 제거",
            "컬렉션(폴더 안 하위 폴더) 만들기 및 이용",
            "폴더별 아이템 총 가격 확인",
            "그 밖에 회사가 Plus 혜택으로 정해 미리 안내하는 기능",
        ], isNumbered: true),

        Section(title: "자동 갱신과 해지", items: [
            "이용 기간이 끝나면 같은 금액으로 자동 결제돼요.",
            "해지는 결제한 스토어에서 할 수 있어요. App Store 는 설정 › Apple 계정 › 구독 에서 해지해요.",
            "해지해도 이미 결제한 기간이 끝날 때까지 Plus를 쓸 수 있어요. 다음 결제를 막으려면 결제일 24시간 전까지 해지해 주세요.",
            "위시보드 회원 탈퇴만으로는 스토어 구독이 해지되지 않아요. 탈퇴 전에 꼭 구독을 해지해 주세요.",
        ]),

        Section(title: "무료 체험", items: [
            "처음 구독할 때 7일 동안 무료로 이용할 수 있어요. 체험 여부는 위시보드 계정 기준으로 정해져요.",
            "체험이 끝나면 선택한 요금제로 자동 결제돼요.",
            "결제를 원하지 않으면 체험이 끝나기 24시간 전까지 App Store 에서 해지해 주세요.",
            "체험 중 만든 컬렉션도 구독이 끝나면 아래 \"구독이 끝나면\" 기준대로 보관돼요.",
        ]),

        Section(title: "청약철회와 환불", items: [
            "결제일로부터 7일 이내이고 Plus 혜택을 한 번도 이용하지 않았다면 청약철회(전액 환불)를 요청할 수 있어요.",
            "무료 체험 후 결제된 경우 7일은 첫 결제일부터 계산하고, 체험 중 이용은 이용한 것으로 보지 않아요.",
            "컬렉션 만들기, 폴더별 총 가격 확인처럼 디지털 콘텐츠 제공이 시작된 경우에는 「전자상거래법」 제17조 제2항에 따라 청약철회가 제한될 수 있어요.",
            "환불은 결제한 스토어의 절차를 따라요. App Store 결제는 Apple 환불 요청 페이지에서 신청할 수 있어요. 해결되지 않으면 메일로 문의해 주세요.",
        ]),

        Section(title: "결제에 실패했을 때", items: [
            "스토어가 정한 유예 기간 동안은 Plus 혜택이 유지됩니다.",
            "결제가 되지 않으면 즉시 구독이 종료돼요.",
        ]),
    ]

    /// '구독이 끝나면' 뒤에 오는 문단들.
    static let trailingSections: [Section] = [
        Section(title: "다시 구독하면", items: [
            "보관 중이던 하위 폴더와 아이템의 제한이 바로 풀리고, Plus 혜택이 모두 복원돼요.",
            "보관된 데이터는 회원 탈퇴 전까지 삭제하지 않아요.",
        ]),

        Section(title: "가격 변경", items: [
            "구독 가격이 오르면 미리 알려 드리고, 바뀐 가격이 적용되기 전 30일 이내에 동의를 받아요. 동의하지 않으면 바뀐 가격으로 결제되지 않고, 이용 기간이 끝나면 구독이 종료돼요.",
        ]),
    ]
}

// MARK: - 문의하기

extension SubscriptionTermsViewController: MFMailComposeViewControllerDelegate {

    /// 마이페이지의 문의 메일과 같은 형식으로 띄웁니다.
    @objc private func contactTapped() {
        guard MFMailComposeViewController.canSendMail() else {
            let alert = UIAlertController(title: "메일을 전송 실패",
                                          message: "아이폰 이메일 설정을 확인하고 다시 시도해주세요.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "확인", style: .default))
            present(alert, animated: true)
            return
        }

        let composeVC = MFMailComposeViewController()
        composeVC.mailComposeDelegate = self

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let accountEmail = UserManager.email ?? "unknown"

        let messageBody = """
                        안녕하세요. 위시보드 입니다. 🔫
                        문의 내용을 하단에 작성해 주세요.
                        답변은 전송주신 메일로 회신드리겠습니다. 💌
                        감사합니다. 😉
                        -------------




                        -------------
                        Account: \(accountEmail)
                        Device: \(UIDevice.current.modelName)
                        App version: \(appVersion)
                        OS Version: \(UIDevice.current.systemVersion)
                        """

        composeVC.setToRecipients(["wishboard2022@gmail.com"])
        composeVC.setSubject("위시보드에게 문의하기")
        composeVC.setMessageBody(messageBody, isHTML: false)
        present(composeVC, animated: true)
    }

    func mailComposeController(_ controller: MFMailComposeViewController,
                               didFinishWith result: MFMailComposeResult,
                               error: Error?) {
        controller.dismiss(animated: true)
    }
}
