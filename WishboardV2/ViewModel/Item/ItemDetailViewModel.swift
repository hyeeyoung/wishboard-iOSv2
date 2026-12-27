//
//  ItemDetailViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import Combine
import Core
@preconcurrency import WBNetwork

final class ItemDetailViewModel {
    var itemId: Int?
    // Published properties to bind with the view
    @Published var item: WishListResponse?
    /// 아이템이 담긴 폴더가 속한 컬렉션 이름. 최상위 폴더면 nil 입니다.
    ///
    /// 화면 모델인 `WishListResponse` 는 v2 모델이라 컬렉션 정보를 들고 있지 않습니다.
    /// 상세 화면에서만 필요한 값이라 여기에 따로 담아 둡니다.
    @Published var collectionName: String?
    /// 폴더 선택 시트에 그릴 목록. 폴더와 컬렉션이 섞여 있습니다.
    @Published var folders: [FolderOrCollectionInfo] = []

    init() {
        
    }
    
    // 아이템 상세 데이터 가져오기
    func fetchItemDetail() async throws {
        do {
            guard let itemId = self.itemId else { return }
            let usecase = GetItemDetailV3UseCase()
            let data = try await usecase.execute(id: itemId)
            
            DispatchQueue.main.async {
                // 컬렉션 이름은 v2 모델로 옮기면서 사라지므로 먼저 챙겨 둡니다.
                // (`$item` 을 구독해 화면을 그리므로 item 보다 먼저 넣어야 합니다)
                self.collectionName = data.collectionName
                // 목록 화면과 모델을 맞추려고 v2 모델로 옮겨 담습니다.
                self.item = WishListResponse(data)
            }
        } catch {
            throw error
        }
    }
    
    // 폴더 데이터 가져오기
    /// 폴더 선택 시트용 목록입니다. 페이징이 없고 컬렉션과 그 안의 폴더가 함께 내려옵니다.
    func fetchFolders() {
        Task {
            do {
                let usecase = GetFolderListV3UseCase()
                let data = try await usecase.execute(order: nil)
                
                DispatchQueue.main.async {
                    self.folders = data
                }
            } catch {
                throw error
            }
        }
    }
    
    /// 상세 화면에서 바로 폴더를 만듭니다. (폴더 미지정 상태에서 띄우는 '새 폴더/컬렉션 추가' 시트)
    /// 만들어진 폴더의 id 를 돌려줍니다. 화면이 이어서 이 아이템에 그 폴더를 지정하기 때문입니다.
    @discardableResult
    func addFolder(name: String) async throws -> Int? {
        let usecase = AddFolderV3UseCase()
        let response = try await usecase.execute(request: .folder(name: name))
        self.fetchFolders()
        return response.id
    }
    
    /// 상세 화면에서 바로 컬렉션을 만듭니다. 구독이 없으면 403 입니다.
    func addCollection(name: String) async throws {
        let usecase = AddFolderV3UseCase()
        let _ = try await usecase.execute(request: .collection(name: name))
        self.fetchFolders()
    }
    
    // 아이템의 폴더 지정하기
    /// 아이템에 연결된 폴더를 해제합니다.
    func removeItemFolder(folderId: Int) async throws {
        do {
            guard let itemId = self.itemId else { return }
            let usecase = RemoveItemFolderV3UseCase()
            let _ = try await usecase.execute(itemId: itemId, folderId: folderId)

            try await self.fetchItemDetail()
            self.fetchFolders()
        } catch {
            throw error
        }
    }
    
    func modifyItemFolder(folderId: Int) async throws {
        do {
            guard let itemId = self.itemId else { return }
            let usecase = ModifyItemFolderV3UseCase()
            let _ = try await usecase.execute(itemId: itemId, folderId: folderId)
            
            try await self.fetchItemDetail()
            self.fetchFolders()
        } catch {
            throw error
        }
    }
    
    /// 메모만 수정
    /// 아이템 수정 API는 전체 필드를 받으므로, 메모를 뺀 나머지는 현재 값을 그대로 다시 보냅니다.
    func updateMemo(_ memo: String) async throws {
        guard let itemId = self.itemId, let item = self.item else {
            print("❌ 메모 저장 불가 - itemId: \(String(describing: self.itemId)), item 로드 여부: \(self.item != nil)")
            return
        }

        let originPrice = FormatManager.shared.priceToStr(price: item.itemPrice ?? "0")

        // 통화를 고르는 UI 가 아직 없어 itemCurrency 는 보내지 않습니다. (서버가 KRW 로 저장)
        let request = RequestItemV3DTO(
            folderId: item.folderId,
            photos: nil,
            itemName: item.itemName ?? "",
            // v3 는 가격이 Decimal 입니다. 숫자만 남긴 문자열이라 소수점은 들어오지 않습니다.
            itemPrice: Decimal(string: originPrice) ?? 0,
            itemURL: item.itemUrl,
            itemMemo: memo,
            itemNotificationType: item.itemNotificationType,
            itemNotificationDate: item.itemNotificationDate?.replacingOccurrences(of: "T", with: " "),
            version: item.version,
            // 이미지는 건드리지 않습니다.
            imageChanged: false
        )

        let usecase = ModifyItemV3UseCase()
        _ = try await usecase.execute(id: itemId, item: request)
    }

    // 아이템 삭제
    func deleteItem() async throws {
        do {
            guard let id = self.itemId else { return }
            let usecase = DeleteItemUseCase()
            let _ = try await usecase.execute(id: id)
            
            DispatchQueue.main.async {
                SnackBar.shared.show(type: .deleteItem)
            }
        } catch {
            throw error
        }
    }
    
    // 아이템 상태 변경
    func updateItemStatus(status: ItemStatusType) async throws {
        do {
            guard let itemId = self.itemId else { return }
            
            let usecase = UpdateItemStatusUseCase()
            let _ = try await usecase.execute(idx: itemId, status: status)
            
        } catch {
            throw error
        }
    }
}
