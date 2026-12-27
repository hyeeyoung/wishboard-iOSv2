//
//  AddViewModel.swift
//  WishboardV2
//
//  Created by gomin on 2/22/25.
//

import Foundation
import UIKit
import Combine
import WBNetwork
import Moya
import Core

enum UploadItemError: Error {
    case invalidVersion
    case invalidPrice
    case invalidIfImageChanged
}

final class AddViewModel {
    // 입력 데이터
    @Published var selectedImages: [UIImage] = []
    @Published var itemName: String = ""
    @Published var itemPrice: String = ""
    @Published var selectedFolderId: Int? = nil
    @Published var selectedAlarmType: String? = nil
    @Published var selectedAlarmDate: String? = nil
    @Published var selectedLink: String? = nil
    @Published var memo: String? = nil
    @Published var version: Int? = nil
    @Published var imageChanged: Bool? = false
    
    @Published var selectedAlarm: String? = nil
    /// 폴더 섹션에 깔 목록. 컬렉션과 그 안의 폴더가 함께 내려옵니다.
    @Published var folders: [FolderOrCollectionInfo] = []
    
    // 저장 버튼 활성화 여부
    /// 필수값은 상품명과 가격입니다. 이미지는 없어도 저장할 수 있습니다.
    var isSaveEnabled: AnyPublisher<Bool, Never> {
        return Publishers.CombineLatest(itemNamePublisher, itemPricePublisher)
            .map { !$0.isEmpty && !$1.isEmpty }
            .eraseToAnyPublisher()
    }
    
    // 입력값 검증
    private var itemNamePublisher: AnyPublisher<String, Never> {
        $itemName.eraseToAnyPublisher()
    }
    
    private var itemPricePublisher: AnyPublisher<String, Never> {
        $itemPrice.eraseToAnyPublisher()
    }
    
    // 가격 포맷 (콤마 추가)
    func formatPrice(_ text: String) -> String {
        let filtered = text.filter { "0123456789".contains($0) }
        guard let number = Int(filtered) else { return "" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: number)) ?? ""
    }
    
    /// 쇼핑몰 링크로 아이템 정보 파싱
    ///
    /// 서버가 상품 정보를 못 가져오면(204) 가벼운 것부터 차례로 보완합니다.
    /// 1. 애플 LinkPresentation — 가장 가볍지만 봇 차단에 막히는 곳이 있고 가격은 못 가져옵니다.
    /// 2. HTML 의 head 만 읽기 — og 태그는 문서 맨 앞에 있어 페이지를 그릴 필요가 없습니다.
    /// 3. 숨긴 웹뷰 — 가장 무겁습니다. 봇 차단으로 HTML 자체를 못 받는 곳에만 씁니다.
    /// - Parameter hostView: 숨긴 웹뷰를 끼워 넣을 뷰
    /// - Returns: 보완까지 했는데도 못 가져온 경우 `isEmpty` 가 true 인 값
    func parseItem(link: String, hostView: UIView?) async throws -> ParsedItemInfo {
        let usecase = ParseItemUrlV3UseCase()
        let response = try await usecase.execute(link: link)

        var parsed = ParsedItemInfo(name: response?.itemName,
                                    price: response?.itemPrice,
                                    imageUrl: response?.itemImageUrl)
        // 제목·이미지·가격이 **다 찰 때까지** 다음 수단을 이어 씁니다.
        // 하나라도 비어 있으면 더 시도합니다. 하나만 건지고 멈추면 나머지는 시도조차 못 해 보고 실패로 남습니다.
        guard parsed.hasMissingField else { return parsed }

        parsed.fill(with: await LinkMetadataLoader.load(from: link))
        guard parsed.hasMissingField else {
            print("✅ LinkPresentation 으로 다 채웠습니다.")
            return parsed
        }

        print("⚠️ 아직 빈 항목이 있어 페이지 head 를 직접 읽어 봅니다.")
        parsed.merge(await HTMLMetadataLoader.load(from: link))
        guard parsed.hasMissingField else {
            print("✅ HTML 에서 다 채웠습니다.")
            return parsed
        }

        print("⚠️ 아직 빈 항목이 있어 숨긴 웹뷰로 다시 시도합니다.")
        parsed.merge(await WebViewMetadataLoader.load(from: link, in: hostView))
        return parsed
    }

    // API 호출
    /// 아이템을 등록하고, 등록된 아이템을 돌려줍니다. (등록 직후 상세 화면으로 이동하는 데 씁니다)
    @discardableResult
    func addItem() async throws -> WishListResponse {
        do {
            let itemName = self.itemName
            let originPrice = FormatManager.shared.priceToStr(price: self.itemPrice)
            // v3 는 가격이 Decimal 입니다. 입력란은 숫자만 남기므로 소수점은 들어오지 않습니다.
            guard let itemPrice = Decimal(string: originPrice) else {
                throw UploadItemError.invalidPrice
            }
            let selectedFolderId = self.selectedFolderId
            let itemImages: [Data]? = self.selectedImages.map { $0.resizeImageIfNeeded().jpegData(compressionQuality: 1.0) ?? Data() }
            let itemURL = self.selectedLink
            // 공백만 남은 메모는 내용이 없는 것으로 보고 빈 문자열로 보내 서버의 메모를 지웁니다.
            let itemMemo = self.memo?.trimmingCharacters(in: .whitespacesAndNewlines)
            let notiType = self.convertNotiTypeToEnum(input: self.selectedAlarmType)
            let notiDate = self.convertKoreanShortDateTimeToFullFormat(self.selectedAlarmDate ?? "")
              
            // 통화를 고르는 UI 가 아직 없어 itemCurrency 는 보내지 않습니다. (서버가 KRW 로 저장)
            let item = RequestItemV3DTO(folderId: selectedFolderId,
                                        photos: itemImages,
                                        itemName: itemName,
                                        itemPrice: itemPrice,
                                        itemURL: itemURL,
                                        itemMemo: itemMemo,
                                        itemNotificationType: notiType,
                                        itemNotificationDate: notiDate)
            
            let usecase = AddItemV3UseCase()
            let response = try await usecase.execute(type: .manual, item: item)
            return WishListResponse(response)
        } catch {
            throw error
        }
    }
    
    func modifyItem(idx: Int) async throws {
        do {
            let itemName = self.itemName
            let originPrice = FormatManager.shared.priceToStr(price: self.itemPrice)
            // v3 는 가격이 Decimal 입니다. 입력란은 숫자만 남기므로 소수점은 들어오지 않습니다.
            guard let itemPrice = Decimal(string: originPrice) else {
                throw UploadItemError.invalidPrice
            }
            let selectedFolderId = self.selectedFolderId
            let itemImages: [Data]? = self.selectedImages.map { $0.resizeImageIfNeeded().jpegData(compressionQuality: 1.0) ?? Data() }
            let itemURL = self.selectedLink
            // 공백만 남은 메모는 내용이 없는 것으로 보고 빈 문자열로 보내 서버의 메모를 지웁니다.
            let itemMemo = self.memo?.trimmingCharacters(in: .whitespacesAndNewlines)
            let notiType = self.convertNotiTypeToEnum(input: self.selectedAlarmType)
            let notiDate = self.convertKoreanShortDateTimeToFullFormat(self.selectedAlarmDate ?? "")
            let version = self.version ?? 0     // version이 없다면 0으로 보내기
            guard let imageChanged = self.imageChanged else {
                throw UploadItemError.invalidIfImageChanged
            }
            
            // 통화를 고르는 UI 가 아직 없어 itemCurrency 는 보내지 않습니다. (서버가 KRW 로 저장)
            let item = RequestItemV3DTO(folderId: selectedFolderId,
                                        photos: itemImages,
                                        itemName: itemName,
                                        itemPrice: itemPrice,
                                        itemURL: itemURL,
                                        itemMemo: itemMemo,
                                        itemNotificationType: notiType,
                                        itemNotificationDate: notiDate,
                                        version: version,
                                        imageChanged: imageChanged)
            
            let usecase = ModifyItemV3UseCase()
            _ = try await usecase.execute(id: idx, item: item)
        } catch {
            throw error
        }
    }
    
    // 폴더 데이터 가져오기
    /// 폴더 가져오기
    ///
    /// 페이징이 없고 컬렉션과 그 안의 폴더가 함께 내려옵니다.
    /// 구독이 끝나면 컬렉션과 그 안의 폴더에 `hidden` 이 붙어 **내려오기는 합니다.**
    /// 아이템을 담는 화면이라 숨기는 일은 폴더 섹션에서 합니다.
    func fetchFolders() async throws {
        do {
            let usecase = GetFolderListV3UseCase()
            let response = try await usecase.execute(order: nil)
            folders = response
        } catch {
            folders = []
            throw error
        }
    }
    
    // 새 폴더 추가
    /// 폴더를 만듭니다.
    /// - Parameter collectionId: 하위 폴더 선택 모드에서 만들면 그 컬렉션의 id. 최상위면 nil 입니다.
    func addFolder(name: String, in collectionId: Int? = nil) async throws {
        do {
            let usecase = AddFolderV3UseCase()
            let request: CreateFolderV3Request
            if let collectionId {
                request = .folder(name: name, in: collectionId)
            } else {
                request = .folder(name: name)
            }
            let newFolder = try await usecase.execute(request: request)
            
            try await self.fetchFolders()
            
            // 요구사항: 새 폴더 추가 후 해당 폴더를 선택시킨다.
            if let newFolderId = newFolder.id {
                self.selectedFolderId = newFolderId
            }
            
            DispatchQueue.main.async {
                SnackBar.shared.show(type: .addFolder)
            }
        } catch {
            throw error
        }
    }
    
    /// 컬렉션을 만듭니다. 구독이 없으면 서버가 403 으로 막습니다.
    ///
    /// 컬렉션에는 아이템을 바로 담을 수 없어, 만든 뒤에 골라 두지 않습니다.
    func addCollection(name: String) async throws {
        do {
            let usecase = AddFolderV3UseCase()
            let _ = try await usecase.execute(request: .collection(name: name))
            
            try await self.fetchFolders()
            
            DispatchQueue.main.async {
                SnackBar.shared.show(type: .addCollection)
            }
        } catch {
            throw error
        }
    }
    
    /// 선택된 알림 종류를 Enum으로 변환
    private func convertNotiTypeToEnum(input: String?) -> String? {
        if let input = input, let apiValue = Alarm.apiString(from: input) {
            return apiValue
        } else {
            return nil
        }
    }
    
    /// 선택된 알림 날짜 스트링을 포맷팅
    func convertKoreanShortDateTimeToFullFormat(_ input: String) -> String? {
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
    
    func formatToShortDate(_ input: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        
        guard let date = formatter.date(from: input) else {
            return input
        }
        
        let outputFormatter = DateFormatter()
        outputFormatter.locale = Locale(identifier: "ko_KR")
        outputFormatter.dateFormat = "yy.M.d"  // ✨ 앞자리 0 생략
        
        return outputFormatter.string(from: date)
    }
}
