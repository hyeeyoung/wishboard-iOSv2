//
//  PaymentHistoryViewController.swift
//  WishboardV2
//
//  Created by gomin on 12/27/26.
//

import UIKit
import SnapKit
import Then
import Core

/// 마이페이지 > 결제 내역. (#228)
///
/// **아직 목록은 없습니다.** 서버에 결제 내역 API 가 없어서, 지금은 어떤 상태든
/// 빈 화면만 보여 줍니다. API 가 나오면 이 화면에 목록을 얹으면 됩니다.
///
/// 빈 화면에 '구매 복원' 을 둔 이유는, 결제는 했는데 내역이 안 보이는 사람이
/// 가장 먼저 눌러 볼 곳이기 때문입니다. 기기를 바꿨거나 앱을 지웠다 깐 경우입니다.
final class PaymentHistoryViewController: UIViewController, ToolBarDelegate {

    private let toolBar = ToolBar()

    private let emptyLabel = UILabel().then {
        $0.text = """
        앗, 결제 내역이 없어요!
        Plus를 구독하면 결제와 환불 내역을
        여기서 한눈에 볼 수 있어요.
        """
        $0.textColor = .gray_200
        $0.textAlignment = .center
        $0.numberOfLines = 0
    }

    private let restoreButton = UIButton(type: .system)

    /// 복원 요청이 끝나기 전에 다시 눌리는 것을 막습니다.
    private var isRestoring = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        navigationController?.navigationBar.isHidden = true

        toolBar.configure(title: "결제 내역")
        toolBar.delegate = self

        emptyLabel.setTypoStyleWithMultiLine(typoStyle: .SuitD2)
        setRestoreTitle("구매 복원")

        view.addSubview(toolBar)
        view.addSubview(emptyLabel)
        view.addSubview(restoreButton)

        toolBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.horizontalEdges.equalToSuperview()
        }
        emptyLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.horizontalEdges.equalToSuperview().inset(20)
        }
        restoreButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-20)
            make.height.equalTo(44)
        }

        restoreButton.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)
    }

    func leftNaviItemTap() {
        navigationController?.popViewController(animated: true)
    }

    /// 복원이 거절됐을 때 띄울 스낵바.
    private static func rejectionSnackBar(_ message: String?) -> SnackBarType {
        guard let message, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .verifyConflict
        }
        return .custom(message)
    }

    /// 밑줄 친 글씨. `setTitle` 로는 밑줄을 못 넣어 속성 문자열을 씁니다.
    private func setRestoreTitle(_ title: String) {
        restoreButton.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: TypoStyle.SuitD2.font as Any,
            .foregroundColor: UIColor.gray_300,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]), for: .normal)
    }

    /// 구매 복원.
    ///
    /// 결제는 애플 계정에 남아 있어서, 기기를 바꾸거나 앱을 지웠다 깔아도 다시 불러올 수
    /// 있습니다. 불러온 거래는 `/verify` 로 서버에 보내 이 위시보드 계정에 붙입니다.
    @objc private func restoreTapped() {
        guard !isRestoring else { return }
        isRestoring = true

        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.isRestoring = false }

            do {
                switch try await SubscriptionStore.shared.restore() {
                case .restored:
                    SnackBar.shared.show(type: .restoreSubscriptionSuccess)
                case .empty:
                    SnackBar.shared.show(type: .restoreSubscriptionEmpty)
                case .rejected(let message):
                    // 다른 위시보드 계정이 쓰고 있는 구독입니다. 서버가 문구를 주면 그대로,
                    // 안 주면 공통 문구를 띄웁니다. 결제 유도 화면과 같은 처리입니다.
                    SnackBar.shared.show(type: Self.rejectionSnackBar(message))
                }
            } catch {
                SnackBar.shared.show(type: .errorMessage)
            }
        }
    }
}
