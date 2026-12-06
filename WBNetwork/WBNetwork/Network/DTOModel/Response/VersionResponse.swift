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
    /// `ACTIVE`(진행 중) 또는 `SCHEDULED`(예약).
    public let status: String?
    /// `REGULAR`(정기) / `EMERGENCY`(긴급) / `UPDATE`(업데이트). 안내 문구는 앱에 고정이라 지금은 쓰지 않습니다.
    public let code: String?
    /// 시작 시각. `Asia/Seoul` 기준 `yyyy-MM-dd HH:mm:ss` 문자열입니다.
    public let startAt: String?
    /// 예상 종료 시각. 이 시각이 지나도 어드민이 끝내기 전까지 점검은 이어집니다.
    public let endAt: String?

    /// 지금 점검이 진행 중인지.
    ///
    /// 예약(`SCHEDULED`)은 아직 시작 전이라 앱을 막지 않습니다. 시작 시각이 되면 서버가 `ACTIVE` 로 바꿔 줍니다.
    /// 모르는 값은 진행 중으로 보지 않습니다.
    public var isActive: Bool {
        status?.uppercased() == MaintenanceStatus.active.rawValue
    }

    /// `endAt` 을 날짜로 읽습니다. 형식이 다르면 nil 입니다.
    public var endAtDate: Date? {
        guard let endAt = endAt else { return nil }
        return MaintenanceResponse.serverFormatter.date(from: endAt)
    }

    /// 점검 알럿에 넘길 값
    public var notice: MaintenanceNotice {
        MaintenanceNotice(
            startAt: startAt.flatMap { MaintenanceResponse.serverFormatter.date(from: $0) },
            endAt: endAtDate
        )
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

/// 점검 상태
public enum MaintenanceStatus: String {
    /// 진행 중. 다른 앱 API 는 503 입니다.
    case active = "ACTIVE"
    /// 예약. 아직 시작 전이라 앱은 정상 동작합니다.
    case scheduled = "SCHEDULED"
}

/// 점검 알럿·토스트에 필요한 값.
///
/// 앱 진입 시에는 버전 조회 응답의 `maintenance` 로, 사용 중에는 503 응답 헤더로 만듭니다.
public struct MaintenanceNotice {
    public let startAt: Date?
    /// 예상 종료 시각. 없으면 알럿에서 종료 시각 줄을 뺍니다.
    public let endAt: Date?

    public init(startAt: Date?, endAt: Date?) {
        self.startAt = startAt
        self.endAt = endAt
    }

    /// 503 응답 헤더로 점검을 읽습니다.
    ///
    /// `503` 이면서 `X-Maintenance-Mode: true` 일 때만 점검으로 봅니다.
    /// 503 인데 헤더가 없으면 점검이 아니라 일반 통신 오류입니다.
    /// 헤더 이름은 대소문자를 가리지 않고 읽습니다.
    public init?(response: HTTPURLResponse) {
        guard response.statusCode == 503,
              response.value(forHTTPHeaderField: Header.mode)?
                .trimmingCharacters(in: .whitespaces)
                .lowercased() == "true" else {
            return nil
        }
        self.startAt = response.value(forHTTPHeaderField: Header.startAt).flatMap(MaintenanceNotice.parseHeaderDate)
        self.endAt = response.value(forHTTPHeaderField: Header.endAt).flatMap(MaintenanceNotice.parseHeaderDate)
    }

    private enum Header {
        static let mode = "X-Maintenance-Mode"
        static let startAt = "X-Maintenance-Start-At"
        static let endAt = "X-Maintenance-End-At"
    }

    /// 헤더 시각은 ISO-8601(`2026-12-07T06:00:00+09:00`) 입니다.
    private static func parseHeaderDate(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if let date = isoFormatter.date(from: trimmed) { return date }
        return isoFractionalFormatter.date(from: trimmed)
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

/// 지금 점검 중인지 앱 전체가 함께 보는 값.
///
/// 503 점검 응답을 받으면 켜집니다. 점검 중에는 화면마다 띄우는 오류 스낵바를 막는 데 씁니다.
/// 네트워크 콜백 스레드에서도 읽고 쓰므로 잠금을 겁니다.
public enum MaintenanceState {
    private static let lock = NSLock()
    private static var _isActive = false

    public static var isActive: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _isActive }
        set { lock.lock(); _isActive = newValue; lock.unlock() }
    }
}
