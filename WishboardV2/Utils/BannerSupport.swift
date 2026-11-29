//
//  BannerSupport.swift
//  WishboardV2
//
//  Created by gomin on 11/24/26.
//

import UIKit

extension UIColor {

    /// 서버가 내려주는 배너 색상 문자열을 읽습니다.
    ///
    /// **알파가 앞 2자리입니다** (`#AARRGGBB`). 안드로이드 `Color.parseColor` 와 같은 순서라,
    /// iOS 에서 흔히 쓰는 `#RRGGBBAA` 와 반대입니다. 6자리로 오면 불투명으로 봅니다.
    ///
    /// - Returns: 형식이 맞지 않으면 nil. 호출하는 쪽에서 기본 색으로 넘어갑니다.
    convenience init?(argbHexString: String?) {
        guard let raw = argbHexString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }

        let hex = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        guard hex.count == 6 || hex.count == 8,
              hex.allSatisfy({ $0.isHexDigit }),
              let value = UInt64(hex, radix: 16) else { return nil }

        let alpha: CGFloat
        let rgb: UInt64

        if hex.count == 8 {
            alpha = CGFloat((value >> 24) & 0xFF) / 255
            rgb = value & 0x00FF_FFFF
        } else {
            alpha = 1
            rgb = value
        }

        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// 홈 배너의 이번 앱 세션 상태.
///
/// X 를 누르면 그 배너 하나가 아니라 **배너 영역 전체**를 숨기고, 앱을 다시 켤 때까지 유지합니다.
/// 기기에 저장하지 않으므로 앱을 새로 시작하면 다시 처음부터 보입니다.
enum BannerSessionState {

    private(set) static var isDismissed = false

    static func dismiss() {
        isDismissed = true
    }
}
