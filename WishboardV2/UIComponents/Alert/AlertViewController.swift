//
//  AlertViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/25/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import Core
import WBNetwork

final class AlertViewController: UIViewController {

    private let backgroundView = UIView().then {
        $0.backgroundColor = .black_4
        $0.alpha = 0.0
    }
    private let alertView = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = 16
        $0.clipsToBounds = true
    }
    private let titleLabel = UILabel().then {
        $0.textColor = .gray_600
        $0.textAlignment = .center
        $0.font = TypoStyle.SuitH3.font
    }
    private let messageLabel = UILabel().then {
        $0.text = "message"
        $0.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        $0.textAlignment = .center
        $0.textColor = .gray_300
        $0.numberOfLines = 0
    }
    private let separatorLine = UIView().then {
        $0.backgroundColor = .gray_100
    }
    public let emailTextField = UITextField().then {
        $0.layer.cornerRadius = 6
        $0.backgroundColor = .gray_50
        $0.placeholder = Placeholder.email
        $0.isHidden = true // 기본적으로 숨김, 필요 시 표시
        $0.setLeftPaddingPoints(12)
        $0.autocapitalizationType = .none
        $0.autocorrectionType = .no
        $0.clipsToBounds = true
        $0.clearButtonMode = .whileEditing
        $0.font = TypoStyle.SuitD1.font
        $0.spellCheckingType = .no
    }
    public let errorMessageLabel = UILabel().then {
        $0.text = ErrorMessage.email
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitD3)
        $0.textAlignment = .left
        $0.textColor = .pink_700
        $0.isHidden = true
    }
    private let verticalSeparatorLine = UIView().then {
        $0.backgroundColor = .gray_100
    }
    private var buttons: [UIButton] = []

    var alertType: AlertType
    var customTitle: String?
    var customMessage: String?
    /// 본문 일부만 굵게 하는 등 서식이 필요할 때. 있으면 `customMessage` 보다 먼저 씁니다.
    var customAttributedMessage: NSAttributedString?
    var customButtonTitles: [String] = []
    var customButtonColors: [UIColor] = []
    var buttonHandlers: [(UIButton) -> Void] = []
    
    init(alertType: AlertType) {
        self.alertType = alertType
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.modalTransitionStyle = .crossDissolve
        self.modalPresentationStyle = .overFullScreen
        
        setupViews()
        setupConstraints()
        animateAlertPresentation()
    }

    private func setupViews() {
        view.addSubview(backgroundView)
        view.addSubview(alertView)

        alertView.addSubview(titleLabel)
        alertView.addSubview(messageLabel)
        alertView.addSubview(separatorLine)
        
        titleLabel.text = customTitle ?? alertType.title
        if let attributedMessage = customAttributedMessage {
            messageLabel.attributedText = attributedMessage
        } else {
            messageLabel.text = customMessage ?? alertType.message
        }
        
        // Email TextField는 회원탈퇴일 경우에만 표시
        emailTextField.attributedPlaceholder = NSAttributedString(
            string: Placeholder.email,
            attributes: [
                .foregroundColor: UIColor.gray_300
            ]
        )
        
        if alertType == .accountDeletion {
            emailTextField.isHidden = false
            alertView.addSubview(emailTextField)
            alertView.addSubview(errorMessageLabel)
        }

        let titles = customButtonTitles.isEmpty ? alertType.buttonTitles : customButtonTitles
        let colors = customButtonColors.isEmpty ? alertType.buttonColors : customButtonColors

        for (index, title) in titles.enumerated() {
            let button = UIButton(type: .system).then {
                $0.setTitle(title, for: .normal)
                $0.setTitleColor(colors[index], for: .normal)
                $0.tag = index
                if alertType == .accountDeletion {
                    $0.addTarget(self, action: #selector(buttonTapped(_:)), for: .touchUpInside)
                } else {
                    $0.addTarget(self, action: #selector(buttonTappedWithDismiss(_:)), for: .touchUpInside)
                }
            }
            buttons.append(button)
            alertView.addSubview(button)
        }

        if buttons.count == 2 {
            alertView.addSubview(verticalSeparatorLine)
        }
    }

    private func setupConstraints() {
        backgroundView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        alertView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(30)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(alertView).offset(24)
            make.leading.trailing.equalToSuperview().inset(16)
        }

        messageLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview().inset(16)
        }

        if alertType == .accountDeletion {
            emailTextField.snp.makeConstraints { make in
                make.top.equalTo(messageLabel.snp.bottom).offset(20)
                make.leading.trailing.equalToSuperview().inset(16)
                make.height.equalTo(42)
            }
            
            errorMessageLabel.snp.makeConstraints { make in
                make.top.equalTo(emailTextField.snp.bottom).offset(6)
                make.leading.equalTo(emailTextField)
            }

            separatorLine.snp.makeConstraints { make in
                make.top.equalTo(emailTextField.snp.bottom).offset(32)
                make.leading.trailing.equalTo(alertView)
                make.height.equalTo(0.5)
            }
        } else {
            separatorLine.snp.makeConstraints { make in
                make.top.equalTo(messageLabel.snp.bottom).offset(32)
                make.leading.trailing.equalTo(alertView)
                make.height.equalTo(0.5)
            }
        }

        if buttons.count == 1 {
            let button = buttons[0]
            button.snp.makeConstraints { make in
                make.height.equalTo(48)
                make.top.equalTo(separatorLine.snp.bottom)
                make.leading.trailing.bottom.equalToSuperview()
            }
        }

        if buttons.count == 2 {
            verticalSeparatorLine.snp.makeConstraints { make in
                make.top.equalTo(separatorLine.snp.bottom)
                make.bottom.centerX.equalTo(alertView)
                make.width.equalTo(0.5)
            }
            
            let leftButton = buttons[0]
            let righttButton = buttons[1]
            
            leftButton.snp.makeConstraints { make in
                make.height.equalTo(48)
                make.top.equalTo(separatorLine.snp.bottom)
                make.leading.bottom.equalToSuperview()
                make.trailing.equalTo(verticalSeparatorLine.snp.leading)
            }
            righttButton.snp.makeConstraints { make in
                make.height.equalTo(48)
                make.top.equalTo(separatorLine.snp.bottom)
                make.trailing.bottom.equalToSuperview()
                make.leading.equalTo(verticalSeparatorLine.snp.trailing)
            }
        }
    }

    @objc private func buttonTappedWithDismiss(_ sender: UIButton) {
        UIDevice.vibrate()
        self.dismissAlert {
            self.buttonHandlers[sender.tag](sender)
        }
    }
    
    @objc private func buttonTapped(_ sender: UIButton) {
        UIDevice.vibrate()
        self.buttonHandlers[sender.tag](sender)
    }

    private func animateAlertPresentation() {
        self.backgroundView.alpha = 1.0
        
        alertView.transform = CGAffineTransform(scaleX: 1.2, y: 1.2)
        UIView.animate(withDuration: 0.2, animations: {
            self.alertView.transform = CGAffineTransform.identity
        })
    }

    func dismissAlert(completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.2, animations: {
            self.alertView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            self.alertView.alpha = 0.0
        }, completion: { _ in
            self.backgroundView.alpha = 0.0
            self.dismiss(animated: false, completion: completion)
        })
    }
}

// MARK: - 서비스 점검 알럿
extension AlertViewController {

    /// 지금 떠 있는 점검 알럿. 여러 API 가 한꺼번에 503 을 받아도 한 번만 띄우려고 둡니다.
    private(set) static weak var presentedMaintenanceAlert: AlertViewController?

    /// 서비스 점검 알럿
    ///
    /// 문구는 앱에 고정이고, 예상 종료 시각만 서버 값으로 채웁니다. 종료 시각이 없으면 그 줄을 뺍니다.
    /// 버튼은 '앱 종료' 하나입니다.
    static func maintenance(_ notice: MaintenanceNotice) -> AlertViewController {
        let alert = AlertViewController(
            alertType: .custom(
                title: MaintenanceText.title,
                message: MaintenanceText.body,
                buttonTitles: [MaintenanceText.quitButton],
                buttonColors: [.pink_700]
            )
        )
        alert.customAttributedMessage = maintenanceMessage(endAt: notice.endAt)
        alert.buttonHandlers = [
            { _ in
                // 홈으로 내리는 방법은 비공개 API 라, 심사를 생각해 쓰지 않습니다.
                exit(0)
            }
        ]
        alert.modalTransitionStyle = .crossDissolve
        alert.modalPresentationStyle = .overFullScreen
        presentedMaintenanceAlert = alert
        return alert
    }

    /// 본문 + (있으면) `⏳ 점검 종료 시간 : 12월 7일 오전 6시`
    ///
    /// 본문은 SuitD2, 시각만 SuitH4(굵게) 입니다.
    static func maintenanceMessage(endAt: Date?) -> NSAttributedString {
        let regular = TypoStyle.SuitD2
        let bold = TypoStyle.SuitH4

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.minimumLineHeight = regular.labelDescription.multiLineHeight
        paragraphStyle.maximumLineHeight = regular.labelDescription.multiLineHeight
        paragraphStyle.alignment = .center

        func attributes(_ style: TypoStyle) -> [NSAttributedString.Key: Any] {
            let lineHeight = regular.labelDescription.multiLineHeight
            return [
                .font: style.font,
                .foregroundColor: UIColor.gray_300,
                .paragraphStyle: paragraphStyle,
                .baselineOffset: (lineHeight - style.font.lineHeight) / 4
            ]
        }

        let message = NSMutableAttributedString(string: MaintenanceText.body, attributes: attributes(regular))

        if let endAt = endAt {
            message.append(NSAttributedString(string: "\n\n\(MaintenanceText.endAtLabel)", attributes: attributes(regular)))
            message.append(NSAttributedString(string: formatEndAt(endAt), attributes: attributes(bold)))
        }
        return message
    }

    /// `12월 7일 오전 6시`. 분이 0 이 아니면 `12월 7일 오전 6시 30분`.
    ///
    /// 기기 시간대와 상관없이 서버 기준인 `Asia/Seoul` 로 보여 줍니다.
    static func formatEndAt(_ date: Date) -> String {
        let minute = endAtCalendar.component(.minute, from: date)
        let base = endAtFormatter.string(from: date)
        return minute == 0 ? base : "\(base) \(minute)분"
    }

    private static let endAtCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    private static let endAtFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "M월 d일 a h시"
        return formatter
    }()

    private enum MaintenanceText {
        static let title = "서비스 점검 안내"
        static let body = "더 나은 서비스 경험을\n제공하기 위해 점검 중이에요!\n보다 안정적인 위시보드로 돌아올게요"
        static let endAtLabel = "⏳ 점검 종료 시간 : "
        static let quitButton = "앱 종료"
    }
}
