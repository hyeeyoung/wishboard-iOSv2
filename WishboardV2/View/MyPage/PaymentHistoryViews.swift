//
//  PaymentHistoryViews.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import UIKit
import SnapKit
import Then
import Core
import WBNetwork

// MARK: - 상단 구독 요약 카드

/// 목록 맨 위에 붙는, 지금 구독 상태를 알려 주는 카드. (#228)
///
/// 구독 중이 아니면 이 카드는 아예 보이지 않습니다. 지난 결제 내역만 남은 사람에게는
/// 알려 줄 '다음' 이 없기 때문입니다.
final class PaymentSummaryCardView: UIView {

    /// 카드에 채울 내용.
    struct Model {
        /// `무료 체험 중` 처럼 맨 위에 붙는 검은 딱지. 구독 중이면 nil 입니다.
        let badge: String?
        let title: String
        /// 제목 아래 줄들. 체험 중이면 두 줄, 구독 중이면 한 줄입니다.
        let lines: [String]
        /// 맨 아래 안내 문구. 없으면 그 자리를 비웁니다.
        let notice: String?
    }

    /// 카드의 최소 높이 = 가로 × 이 값.
    private static let minHeightRatio: CGFloat = 0.4

    /// 제목 아래 두 글씨('다음 결제일…' 과 맨 아래 안내)의 공통 색.
    /// 둘은 같은 색이어야 합니다. 글씨 크기만 다릅니다. (SuitD2 / SuitD3)
    private static let subTextColor: UIColor = .gray_300

    /// 딱지는 글자만큼만 넓어야 해서, 한 줄을 통째로 쓰는 묶음에 왼쪽으로 붙여 담습니다.
    private let badgeRow = UIView()
    private let titleLabel = UILabel()
    private let lineStack = UIStackView().then {
        $0.axis = .vertical
        $0.spacing = 2
    }
    private let noticeLabel = UILabel().then { $0.numberOfLines = 0 }

    /// 카드가 제 내용보다 높을 때, 남는 자리를 혼자 먹는 빈칸.
    ///
    /// 카드에는 최소 높이(가로 x 0.4)가 걸려 있어서 내용보다 높아질 때가 많습니다.
    /// 이게 없으면 남는 높이가 글씨 묶음에 **고루 퍼져서**, 제목과 '다음 결제일'
    /// 사이까지 같이 벌어집니다. 남는 자리는 맨 아래 안내 문구 위에만 생겨야 합니다.
    private let spacer = UIView()
    private let contentStack = UIStackView().then {
        $0.axis = .vertical
        $0.alignment = .fill
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = .white
        layer.cornerRadius = 12
        layer.borderWidth = 1
        layer.borderColor = UIColor.gray_100.cgColor

        addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        // 목업 기준 카드의 최소 높이는 가로의 0.4 입니다.
        // 내용이 짧아도 이만큼은 차지하고, 길어지면 내용만큼 늘어납니다.
        //
        // **SnapKit 으로 걸면 안 됩니다.** 이 카드를 다는 쪽(`updateSummaryCard`)이
        // `snp.remakeConstraints` 를 쓰는데, 그것이 SnapKit 으로 건 제약을 모두 지워
        // 이 최소 높이까지 같이 날아갑니다.
        heightAnchor.constraint(greaterThanOrEqualTo: widthAnchor,
                                multiplier: Self.minHeightRatio).isActive = true
        [badgeRow, titleLabel, lineStack, spacer, noticeLabel].forEach {
            contentStack.addArrangedSubview($0)
        }

        // 글씨는 제 높이를 지키고, 남는 자리는 빈칸만 먹습니다.
        [badgeRow, titleLabel, lineStack, noticeLabel].forEach {
            $0.setContentHuggingPriority(.required, for: .vertical)
        }
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        // 묶음 사이 간격이 저마다 달라 낱개로 띄웁니다.
        contentStack.setCustomSpacing(8, after: badgeRow)
        contentStack.setCustomSpacing(6, after: titleLabel)
        // 빈칸 앞뒤로 나눠 담지 않습니다. 16 은 '다음 결제일' 과 빈칸 사이의 최소 간격이고,
        // 카드가 내용보다 높으면 그 아래로 빈칸이 더 벌어집니다.
        contentStack.setCustomSpacing(16, after: lineStack)
        contentStack.setCustomSpacing(0, after: spacer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(with model: Model) {
        // `PillLabel` 은 만들 때 글씨가 정해져서, 바뀔 때마다 새로 답니다.
        badgeRow.subviews.forEach { $0.removeFromSuperview() }
        badgeRow.isHidden = model.badge == nil
        if let badge = model.badge {
            let pill = PillLabel(text: badge,
                                 typo: .SuitB4,
                                 textColor: .white,
                                 backgroundColor: .gray_700,
                                 inset: UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8),
                                 cornerRadius: 4)
            badgeRow.addSubview(pill)
            pill.snp.makeConstraints { make in
                make.leading.top.bottom.equalToSuperview()
                make.trailing.lessThanOrEqualToSuperview()
            }
        }

        titleLabel.text = model.title
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithSingleLine(typoStyle: .SuitH2)

        lineStack.arrangedSubviews.forEach {
            lineStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        model.lines.forEach { text in
            let label = UILabel()
            label.numberOfLines = 0
            label.text = text
            label.textColor = Self.subTextColor
            label.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
            lineStack.addArrangedSubview(label)
        }
        lineStack.isHidden = model.lines.isEmpty

        // 묶음에서 빠지므로 위에 둔 빈칸이 그만큼 더 늘어납니다. 카드 높이는 그대로입니다.
        noticeLabel.isHidden = model.notice == nil
        if let notice = model.notice {
            noticeLabel.text = notice
            noticeLabel.textColor = Self.subTextColor
            noticeLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD3)
        }
    }
}

// MARK: - 월 구분 머리글

/// `2026년 12월` 머리글.
final class PaymentHistorySectionHeaderView: UITableViewHeaderFooterView {

    static let reuseIdentifier = "PaymentHistorySectionHeaderView"

    private let titleLabel = UILabel()

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)

        // 기본 배경은 흐릿한 회색이라, 본문과 같은 흰색으로 덮습니다.
        let background = UIView()
        background.backgroundColor = .white
        backgroundView = background

        contentView.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
            make.top.equalToSuperview().offset(20)
            make.bottom.equalToSuperview().offset(-8)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String) {
        titleLabel.text = title
        titleLabel.textColor = .gray_200
        titleLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD2)
    }
}

// MARK: - 결제 내역 한 줄

final class PaymentHistoryCell: UITableViewCell {

    static let reuseIdentifier = "PaymentHistoryCell"

    private let titleLabel = UILabel()
    private let priceLabel = UILabel().then { $0.textAlignment = .right }
    private let subtitleLabel = UILabel()
    private let statusLabel = UILabel().then { $0.textAlignment = .right }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        selectionStyle = .none
        backgroundColor = .white
        contentView.backgroundColor = .white

        [titleLabel, priceLabel, subtitleLabel, statusLabel].forEach { contentView.addSubview($0) }

        // 제목이 길어지면 제목이 줄고 금액은 그대로 둡니다. 금액이 잘리면 안 됩니다.
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        priceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.top.equalToSuperview().offset(12)
        }
        priceLabel.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.leading.greaterThanOrEqualTo(titleLabel.snp.trailing).offset(8)
            make.firstBaseline.equalTo(titleLabel.snp.firstBaseline)
        }
        subtitleLabel.snp.makeConstraints { make in
            make.leading.equalTo(titleLabel)
            make.top.equalTo(titleLabel.snp.bottom).offset(4)
            make.bottom.equalToSuperview().offset(-12)
        }
        statusLabel.snp.makeConstraints { make in
            make.trailing.equalTo(priceLabel)
            make.leading.greaterThanOrEqualTo(subtitleLabel.snp.trailing).offset(8)
            make.firstBaseline.equalTo(subtitleLabel.snp.firstBaseline)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(with payment: MembershipPaymentResponse) {
        let status = payment.status.flatMap { PaymentStatus(rawValue: $0.uppercased()) }

        titleLabel.text = PaymentFormat.listTitle(period: payment.period, status: status)
        titleLabel.textColor = .gray_700
        titleLabel.setTypoStyleWithSingleLine(typoStyle: .SuitB1)

        let priceText = PaymentFormat.price(payment.price, currency: payment.currency) ?? "-"
        // 환불된 건은 금액에 줄을 긋습니다. 빠져나간 돈이 아니라는 뜻입니다.
        if status?.isRefunded == true {
            priceLabel.attributedText = NSAttributedString(string: priceText, attributes: [
                .font: TypoStyle.SuitH3.font,
                .foregroundColor: UIColor.gray_200,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: UIColor.gray_200,
            ])
        } else {
            priceLabel.attributedText = nil
            priceLabel.text = priceText
            priceLabel.textColor = .gray_700
            priceLabel.setTypoStyleWithSingleLine(typoStyle: .SuitH3)
        }

        let day = PaymentFormat.parse(payment.paidAt).map { PaymentFormat.shortDate($0) }
        let store = PaymentFormat.storeName(payment.store)
        subtitleLabel.text = [day, store].compactMap { $0 }.joined(separator: " · ")
        subtitleLabel.textColor = .gray_300
        subtitleLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD3)

        let label = status?.listLabel
        statusLabel.isHidden = label == nil
        statusLabel.text = label
        statusLabel.textColor = (status?.isRefunded == true) ? .pink_700 : .gray_300
        statusLabel.setTypoStyleWithSingleLine(typoStyle: .SuitD3)
    }
}
