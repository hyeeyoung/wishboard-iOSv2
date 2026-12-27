//
//  NativeAdFullScreenViewController.swift
//  WishboardV2
//
//  네이티브 광고를 전면으로 보여 주는 화면.
//
//  Created by gomin on 12/27/26.
//

import Foundation
import UIKit
import SnapKit
import Then
import GoogleMobileAds
import Core

/// 네이티브 광고를 전체 화면으로 보여 줍니다.
///
/// 구글이 그려 주는 일반 전면광고와 달리, 화면은 우리가 직접 만들고 구글이 준 재료
/// (제목·본문·아이콘·미디어·버튼)를 끼워 넣습니다. 별도의 광고 형식이 있는 게 아니라
/// Native Advanced 를 전면 크기로 배치하는 것입니다.
///
/// 지켜야 하는 것들이 정책에 정해져 있어, 바꿀 때 주의가 필요합니다.
///   - '광고' 딱지는 SDK 가 넣어 주지 않아 우리가 직접 그립니다. 최소 15pt.
///   - AdChoices 는 SDK 가 그립니다. 우리는 자리만 잡아 줍니다.
///   - 빈 배경은 눌리면 안 됩니다. 그래서 재료 뷰만 등록합니다.
///   - 미디어 비율을 늘리거나 찌그러뜨리면 안 됩니다.
final class NativeAdFullScreenViewController: UIViewController {

    // MARK: - 설정값

    private static let sideInset: CGFloat = 16
    private static let iconSize: CGFloat = 48
    private static let ctaHeight: CGFloat = 56
    /// 미디어가 화면을 다 먹지 않도록 둡니다. 세로로 긴 광고가 오면 폭이 줄어듭니다.
    private static let mediaMaxHeightRatio: CGFloat = 0.5

    private let nativeAd: NativeAd
    private let onClose: () -> Void
    /// 닫기를 두 번 눌러도 `onClose` 가 두 번 불리지 않게 합니다.
    private var hasClosed = false

    // MARK: - 뷰

    /// 재료를 끼워 넣는 틀. 이 안에 넣고 아웃렛으로 이어 줘야 클릭이 집계됩니다.
    private let adView = NativeAdView()

    private let closeButton = UIButton(type: .system).then {
        $0.setImage(Image.quit, for: .normal)
        $0.tintColor = .gray_700
    }

    /// 광고임을 알리는 딱지. SDK 가 아니라 우리가 그려야 합니다.
    private let adBadgeContainer = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 4
        $0.layer.borderWidth = 1
        $0.layer.borderColor = UIColor.gray_150.cgColor
    }

    private let adBadgeLabel = UILabel().then {
        $0.text = "광고"
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_600
    }

    /// AdChoices 가 그려질 자리. 내용은 SDK 가 채웁니다.
    private let adChoicesView = AdChoicesView()

    private let mediaContainer = UIView()
    private let mediaView = MediaView()

    private let iconImageView = UIImageView().then {
        $0.contentMode = .scaleAspectFill
        $0.clipsToBounds = true
        $0.layer.cornerRadius = 8
        $0.backgroundColor = .gray_50
    }

    private let headlineLabel = UILabel().then {
        $0.font = TypoStyle.SuitH3.font
        $0.textColor = .gray_700
        $0.numberOfLines = 2
    }

    private let advertiserLabel = UILabel().then {
        $0.font = TypoStyle.SuitD3.font
        $0.textColor = .gray_300
        $0.numberOfLines = 1
    }

    private let bodyLabel = UILabel().then {
        $0.textColor = .gray_600
        $0.numberOfLines = 2
    }

    /// 아이콘과 글자를 한 줄로 묶습니다.
    ///
    /// 스택으로 묶는 이유는, 광고에 따라 아이콘이나 광고주 이름이 아예 안 오기 때문입니다.
    /// 제약으로 직접 이으면 안 온 재료의 자리가 빈 채로 남습니다. 스택은 감추면 자리까지 접습니다.
    private let infoRow = UIStackView().then {
        $0.axis = .horizontal
        $0.alignment = .center
        $0.spacing = 12
    }

    private let textStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .fill
        $0.spacing = 2
    }

    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .fill
    }

    private let ctaButton = UIButton(type: .system).then {
        $0.backgroundColor = .gray_700
        $0.layer.cornerRadius = 14
        // 정책 문서가 요구합니다.
        // "In order for the SDK to process touch events properly,
        //  user interaction should be disabled."
        // 버튼이 직접 터치를 먹으면 SDK 가 클릭을 집계하지 못합니다.
        $0.isUserInteractionEnabled = false
    }

    // MARK: - 생성

    init(nativeAd: NativeAd, onClose: @escaping () -> Void) {
        self.nativeAd = nativeAd
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 생명주기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white

        setupLayout()
        bindAd()

        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    }

    // MARK: - 레이아웃

    private func setupLayout() {
        // 닫기 버튼은 틀 **밖**에 둡니다. 안에 넣으면 광고 영역과 겹쳐 무효 클릭으로 잡힐 수 있습니다.
        view.addSubview(adView)
        view.addSubview(closeButton)

        [adBadgeContainer, adChoicesView, mediaContainer, contentStack]
            .forEach { adView.addSubview($0) }

        adBadgeContainer.addSubview(adBadgeLabel)
        mediaContainer.addSubview(mediaView)

        [headlineLabel, advertiserLabel].forEach { textStack.addArrangedSubview($0) }
        [iconImageView, textStack].forEach { infoRow.addArrangedSubview($0) }
        [infoRow, bodyLabel].forEach { contentStack.addArrangedSubview($0) }
        contentStack.setCustomSpacing(16, after: infoRow)

        let inset = Self.sideInset

        adView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(inset)
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.width.height.equalTo(24)
        }

        adBadgeContainer.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-inset)
            make.centerY.equalTo(closeButton)
            // 정책이 정한 최소 크기입니다.
            make.height.greaterThanOrEqualTo(15)
            make.width.greaterThanOrEqualTo(15)
        }

        adBadgeLabel.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(3)
            make.horizontalEdges.equalToSuperview().inset(7)
        }

        adChoicesView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(inset)
            make.top.equalTo(closeButton.snp.bottom).offset(8)
            make.width.height.equalTo(20)
        }

        iconImageView.snp.makeConstraints { make in
            make.width.height.equalTo(Self.iconSize)
        }

        ctaButton.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-34)
            make.height.equalTo(Self.ctaHeight)
        }

        contentStack.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview().inset(inset)
            make.bottom.equalTo(ctaButton.snp.top).offset(-24)
        }

        mediaContainer.snp.makeConstraints { make in
            make.horizontalEdges.equalToSuperview()
            make.top.equalTo(adChoicesView.snp.bottom).offset(12)
            make.bottom.equalTo(contentStack.snp.top).offset(-24)
        }
    }

    /// 미디어 뷰 크기를 광고가 알려 준 비율에 맞춥니다.
    ///
    /// 비율을 바꿔 늘리거나 찌그러뜨리는 건 정책 위반이라, 비율은 그대로 두고
    /// 남는 자리 안에 들어가도록 폭이나 높이 중 하나를 줄입니다.
    private func layoutMediaView() {
        let ratio = CGFloat(nativeAd.mediaContent.aspectRatio)

        mediaView.snp.remakeConstraints { make in
            make.center.equalToSuperview()
            make.width.lessThanOrEqualToSuperview().offset(-Self.sideInset * 2)
            make.height.lessThanOrEqualToSuperview()
            make.height.lessThanOrEqualTo(view).multipliedBy(Self.mediaMaxHeightRatio)

            if ratio > 0 {
                make.width.equalTo(mediaView.snp.height).multipliedBy(ratio)
                // 자리가 허락하는 한 가로를 꽉 채웁니다. 모자라면 위의 상한이 이깁니다.
                make.width.equalToSuperview().offset(-Self.sideInset * 2).priority(.high)
            } else {
                // 비율을 모르면 가로만 맞추고 높이는 상한까지 씁니다.
                // 높이는 '되도록' 입니다. 본문이 길어 남는 자리가 좁으면 위의 상한이
                // 이겨야 하는데, 여기서도 꼭 그만큼이라고 하면 서로 부딪칩니다.
                make.width.equalToSuperview().offset(-Self.sideInset * 2)
                make.height.equalTo(view).multipliedBy(Self.mediaMaxHeightRatio).priority(.high)
            }
        }
    }

    // MARK: - 광고 끼워 넣기

    private func bindAd() {
        headlineLabel.text = nativeAd.headline
        bodyLabel.text = nativeAd.body
        bodyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        advertiserLabel.text = nativeAd.advertiser
        iconImageView.image = nativeAd.icon?.image
        mediaView.mediaContent = nativeAd.mediaContent

        ctaButton.setAttributedTitle(
            NSAttributedString(string: nativeAd.callToAction ?? "자세히 보기", attributes: [
                .font: TypoStyle.SuitH3.font as Any,
                .foregroundColor: UIColor.white,
            ]), for: .normal)

        // 내려오지 않는 재료는 자리까지 접습니다. 아이콘은 '오면 반드시 보여야' 하는 재료라
        // 숨기는 건 안 왔을 때뿐입니다.
        iconImageView.isHidden = nativeAd.icon == nil
        advertiserLabel.isHidden = (nativeAd.advertiser ?? "").isEmpty
        bodyLabel.isHidden = (nativeAd.body ?? "").isEmpty

        layoutMediaView()

        // 어느 뷰가 어느 재료인지 알려 줍니다. 이걸 해야 SDK 가 클릭을 집계합니다.
        adView.headlineView = headlineLabel
        adView.bodyView = bodyLabel
        adView.iconView = iconImageView
        adView.advertiserView = advertiserLabel
        adView.callToActionView = ctaButton
        adView.mediaView = mediaView
        // AdChoices 는 반드시 `nativeAd` 를 넣기 **전에** 이어 줘야 합니다.
        // 늦으면 SDK 가 우리가 잡아 둔 자리를 무시하고 기본 모서리에 그립니다.
        adView.adChoicesView = adChoicesView

        // 누르면 열리는 화면을 띄울 주인입니다. 광고를 미리 받아 둘 때는 이 화면이
        // 아직 없어서, 띄우기 직전인 여기서 넘겨 줍니다.
        nativeAd.rootViewController = self

        // 반드시 **맨 마지막**입니다.
        // "Note: this should always be done after populating the ad views."
        adView.nativeAd = nativeAd
    }

    // MARK: - 동작

    @objc private func closeTapped() {
        guard !hasClosed else { return }
        hasClosed = true

        dismiss(animated: true) { [weak self] in
            self?.onClose()
        }
    }
}
