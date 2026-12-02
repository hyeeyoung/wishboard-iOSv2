//
//  VersionResponse.swift
//  WBNetwork
//
//  Created by gomin on 9/8/24.
//

import Foundation

public struct VersionResponse: Decodable {
    public let platform: String?
    public let minVersion: String?
    public let recommendedVersion: String?
    /// 서비스 점검 안내. 점검이 없으면 nil 입니다.
    public let maintenance: MaintenanceResponse?
}

/// 서비스 점검 안내.
///
/// 점검 중에도 버전 조회 API 는 열려 있어, 앱은 이 값으로 점검 화면을 띄울지 정합니다.
/// 점검이 진행 중이면 다른 앱 API 는 503 을 돌려줍니다.
public struct MaintenanceResponse: Decodable {
    /// `ACTIVE`(진행 중, 다른 앱 API 가 503) 또는 `SCHEDULED`(예약, 아직 시작 전).
    ///
    /// 앱은 둘을 가리지 않고 안내가 내려오면 진입을 막으므로, 지금은 참고용입니다.
    public let status: String?
    /// 어드민이 쓴 안내 문구
    public let message: String?
    /// 시작 시각. `Asia/Seoul` 기준 `yyyy-MM-dd HH:mm:ss` 문자열입니다.
    public let startAt: String?
    /// 예상 종료 시각. 이 시각이 지나도 어드민이 끝내기 전까지 점검은 이어집니다.
    public let endAt: String?

    /// `endAt` 을 날짜로 읽습니다. 형식이 다르면 nil 입니다.
    public var endAtDate: Date? {
        guard let endAt = endAt else { return nil }
        return MaintenanceResponse.serverFormatter.date(from: endAt)
    }

    /// 서버가 `Asia/Seoul` 기준 문자열을 주므로 그 기준으로 해석합니다.
    private static let serverFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}
