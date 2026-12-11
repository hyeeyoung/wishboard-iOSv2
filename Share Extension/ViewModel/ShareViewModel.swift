//
//  ShareViewModel.swift
//  Share Extension
//
//  Created by gomin on 8/25/24.
//

import Foundation
import Foundation
import Combine
import Core
import WBNetwork
import UIKit
import MobileCoreServices

final class ShareViewModel {
    @Published var isLogined: Bool = true
    @Published var item: ParsedItemInfo?
    @Published var folders: [FolderListResponse] = []

    /// 방금 추가한 폴더의 id.
    ///
    /// 목록을 다시 받은 **뒤에** 채웁니다. 뷰는 이 값으로 해당 폴더를 골라 보여 줍니다.
    @Published var addedFolderId: Int?

    @Published var selectedAlarmType: String? = nil
    @Published var selectedAlarmDate: String? = nil
    @Published var selectedAlarm: String? = nil
    private var cancellables = Set<AnyCancellable>()
    
    /// 웹url로 아이템 파싱하기
    ///
    /// 서버가 상품 정보를 못 가져오면(204) 가벼운 것부터 차례로 보완합니다.
    /// 1. 애플 LinkPresentation — 가장 가볍지만 봇 차단에 막히는 곳이 있고 가격은 못 가져옵니다.
    /// 2. HTML 의 head 만 읽기 — og 태그는 문서 맨 앞에 있어 페이지를 그릴 필요가 없습니다.
    /// 3. 숨긴 웹뷰 — 가장 무겁습니다. 익스텐션은 메모리 한도가 낮아 더 짧게 기다립니다.
    /// - Parameter hostView: 숨긴 웹뷰를 끼워 넣을 뷰
    /// - Returns: 보완까지 했는데도 못 가져온 경우 `isEmpty` 가 true 인 값
    @discardableResult
    func fetchItem(link: String, hostView: UIView?) async throws -> ParsedItemInfo {
        do {
            let usecase = ParseItemUrlUseCase()
            let data = try await usecase.execute(link: link)

            var parsed = ParsedItemInfo(name: data?.itemName,
                                        price: data?.itemPrice,
                                        imageUrl: data?.itemImageUrl)
            // 제목·이미지·가격이 **다 찰 때까지** 다음 수단을 이어 씁니다.
            // 하나라도 비어 있으면 더 시도합니다. 하나만 건지고 멈추면 나머지는 시도조차 못 해 보고 실패로 남습니다.
            if parsed.hasMissingField {
                parsed.fill(with: await LinkMetadataLoader.load(from: link))
            }
            if parsed.hasMissingField {
                print("⚠️ 아직 빈 항목이 있어 페이지 head 를 직접 읽어 봅니다.")
                parsed.merge(await HTMLMetadataLoader.load(from: link))
            }
            if parsed.hasMissingField {
                print("⚠️ 아직 빈 항목이 있어 숨긴 웹뷰로 다시 시도합니다.")
                parsed.merge(await WebViewMetadataLoader.load(
                    from: link,
                    in: hostView,
                    timeout: WebViewMetadataLoader.shareExtensionTimeout
                ))
            }

            let result = parsed
            DispatchQueue.main.async {
                self.item = result
            }
            return result
        } catch {
            self.item = nil
            throw error
        }
    }
    
    /// 폴더 가져오기
    /// 링크 공유 진입 시 아이템 파싱 조회와 함께 로딩뷰를 내릴 시점을 잡아야 해서, 완료를 기다릴 수 있게 합니다.
    func fetchFolders() async throws {
        do {
            let usecase = GetFolderListUseCase()
            let response = try await usecase.execute(order: .recent_item)

            // 컬렉션뷰가 메인에서 읽는 배열이라 변경도 메인에서만 합니다.
            await MainActor.run { self.folders = response }
        } catch {
            throw error
        }
    }
    
    /// 폴더 추가
    func addFolder(name: String) {
        Task {
            do {
                let usecase = AddFolderNameUseCase()
                // 추가 응답이 생성된 폴더를 돌려줍니다. 목록에서 몇 번째인지 추측할 필요가 없습니다.
                let created = try await usecase.execute(folderName: name)

                try await self.fetchFolders()

                // 목록이 먼저 반영돼야 뷰가 그 폴더를 찾을 수 있어, 순서를 지킵니다.
                await MainActor.run { self.addedFolderId = created.id }
            } catch {
                print("❌ 폴더 추가 실패: \(error.localizedDescription)")
            }
        }
    }
    
    /// 아이템 추가
    func addItem(item: RequestItemDTO) async throws {
        do {
            let usecase = AddItemUseCase()
            _ = try await usecase.execute(type: .parsing, item: item)
        } catch {
            throw error
        }
    }
    
    /// 공유된 URL 가져오기
    func getSharedUrl(
        _ context: UIViewController,
        completion: @escaping (String) -> Void
    ) {
        guard let item = context.extensionContext?.inputItems.first as? NSExtensionItem else {
            print("❌ No NSExtensionItem found.")
            completion("")
            return
        }

        guard let attachments = item.attachments, !attachments.isEmpty else {
            print("❌ No attachments found.")
            completion("")
            return
        }

        // MARK: - 1. 모든 attachment에서 실제 URL 타입을 먼저 탐색
        for attachment in attachments {
            print("📦 Attachment types: \(attachment.registeredTypeIdentifiers)")

            if attachment.hasItemConformingToTypeIdentifier(kUTTypeURL as String) {
                attachment.loadItem(
                    forTypeIdentifier: kUTTypeURL as String,
                    options: nil
                ) { urlItem, error in
                    DispatchQueue.main.async {
                        guard error == nil else {
                            print("❌ Failed to load URL item: \(error!)")
                            completion("")
                            return
                        }

                        // MARK: - 2. URL 타입도 실제 HTTP/HTTPS URL인지 검증
                        // 호스트가 도메인 형식인지까지 확인합니다. (앱 내 링크 검증과 같은 기준)
                        guard let url = urlItem as? URL,
                              let scheme = url.scheme?.lowercased(),
                              (scheme == "http" || scheme == "https"),
                              let host = url.host,
                              host.isDomainFormattedHost()
                        else {
                            print("❌ Invalid URL item: \(urlItem as Any)")
                            completion("")
                            return
                        }

                        print("✅ Shared URL (as URL): \(url.absoluteString)")
                        completion(url.absoluteString)
                    }
                }

                return
            }
        }

        // MARK: - 3. public.url이 없다면 plain-text에서 URL 탐색
        for attachment in attachments {
            if attachment.hasItemConformingToTypeIdentifier("public.plain-text") {
                attachment.loadItem(
                    forTypeIdentifier: "public.plain-text",
                    options: nil
                ) { textItem, error in
                    DispatchQueue.main.async {
                        guard error == nil else {
                            print("❌ Failed to load plain text: \(error!)")
                            completion("")
                            return
                        }

                        guard let text = textItem as? String else {
                            print("❌ Failed to cast plain text as String: \(type(of: textItem))")
                            completion("")
                            return
                        }

                        // Percent encoding은 한 번만 decode
                        let decoded = text.removingPercentEncoding ?? text
                        let trimmed = decoded.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )

                        // plain-text에서 링크를 찾아 검증합니다.
                        // 안내 문구가 함께 공유되는 경우가 많아 본문에서 링크만 뽑아냅니다.
                        // 앱 내 쇼핑몰 링크 검증과 같은 기준을 씁니다.
                        guard let link = trimmed.firstShoppingLink(),
                              let url = URL(string: link)
                        else {
                            print("❌ Plain text is not a valid URL.")
                            print("   Raw: \(text)")
                            print("   Decoded: \(trimmed)")
                            completion("")
                            return
                        }

                        print("🌀 Shared URL (as plain text): \(url.absoluteString)")
                        completion(url.absoluteString)
                    }
                }

                return
            }
        }

        print("❌ No valid shared URL found.")
        completion("")
    }
    
    /// 선택된 알림 종류를 Enum으로 변환
    func convertNotiTypeToEnum() -> String? {
        let input = self.selectedAlarmType
        if let input = input, let apiValue = Alarm.apiString(from: input) {
            return apiValue
        } else {
            return nil
        }
    }
    
    /// 선택된 알림 날짜 스트링을 포맷팅
    func convertKoreanShortDateTimeToFullFormat() -> String? {
        let input = self.selectedAlarmDate ?? ""
        // 예: "26.7.14 오후 3시 30분"
        let pattern = #"(\d{2})\.(\d{1,2})\.(\d{1,2})\s+(오전|오후)\s+(\d{1,2})시(?:\s+(\d{1,2})분)?"#
        let regex = try! NSRegularExpression(pattern: pattern)

        guard let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)) else {
            return nil
        }

        func group(_ i: Int) -> String? {
            guard let range = Range(match.range(at: i), in: input) else { return nil }
            return String(input[range])
        }

        guard let yearStr = group(1),
              let monthStr = group(2),
              let dayStr = group(3),
              let ampm = group(4),
              let hourStr = group(5) else {
            return nil
        }

        let minuteStr = group(6) ?? "0"

        guard let year = Int(yearStr),
              let month = Int(monthStr),
              let day = Int(dayStr),
              var hour = Int(hourStr),
              let minute = Int(minuteStr) else {
            return nil
        }

        // 오후면 12 더해줌 (단, 12시는 그대로)
        if ampm == "오후", hour < 12 {
            hour += 12
        } else if ampm == "오전", hour == 12 {
            hour = 0
        }

        var components = DateComponents()
        components.year = 2000 + year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = 0

        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: components) else {
            return nil
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "ko_KR")
        return formatter.string(from: date)
    }
}
