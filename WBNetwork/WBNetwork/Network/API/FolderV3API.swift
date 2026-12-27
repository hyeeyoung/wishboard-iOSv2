//
//  FolderV3API.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation
import Moya
import Core

/// 폴더·컬렉션 만들기 요청.
///
/// `type` 과 `collectionId` 의 조합이 정해져 있어(허용되지 않는 조합은 400),
/// 반드시 아래 세 생성 메서드로 만듭니다.
///
/// | 만드는 것 | Plus 구독 |
/// |---|---|
/// | 최상위 폴더 | 필요 없음 |
/// | 컬렉션 안 폴더 | **필요** |
/// | 컬렉션 | **필요** |
public struct CreateFolderV3Request {
    /// 이름 최대 길이. 서버도 같은 값으로 막습니다.
    public static let maxNameLength = 20

    public let type: FolderEntryType
    public let name: String
    public let collectionId: Int?

    private init(type: FolderEntryType, name: String, collectionId: Int?) {
        self.type = type
        self.name = name
        self.collectionId = collectionId
    }

    /// 최상위 폴더를 만듭니다. 구독이 없어도 됩니다.
    public static func folder(name: String) -> CreateFolderV3Request {
        CreateFolderV3Request(type: .folder, name: name, collectionId: nil)
    }

    /// 컬렉션 안에 폴더를 만듭니다. 구독이 없으면 403 입니다.
    public static func folder(name: String, in collectionId: Int) -> CreateFolderV3Request {
        CreateFolderV3Request(type: .folder, name: name, collectionId: collectionId)
    }

    /// 컬렉션을 만듭니다. 구독이 없으면 403 입니다.
    public static func collection(name: String) -> CreateFolderV3Request {
        CreateFolderV3Request(type: .collection, name: name, collectionId: nil)
    }
}

/// 폴더·컬렉션 이름 수정 요청.
///
/// 이름만 바꾸더라도 **`type` 을 함께 보내야 합니다.** 폴더 ID 와 컬렉션 ID 가
/// 겹칠 수 있어서 경로의 id 만으로는 무엇을 고치는지 정해지지 않습니다.
public struct UpdateFolderV3Request {
    public let type: FolderEntryType
    public let name: String

    public init(type: FolderEntryType, name: String) {
        self.type = type
        self.name = name
    }
}

/// 폴더 순서 정렬에서 보내는 한 칸.
public struct FolderOrderItem {
    public let type: FolderEntryType
    public let id: Int

    public init(type: FolderEntryType, id: Int) {
        self.type = type
        self.id = id
    }
}

public enum FolderV3API {
    /// 폴더·컬렉션 목록 조회 (사용화면: 폴더 탭)
    ///
    /// 폴더와 컬렉션이 한 배열에 섞여 내려옵니다.
    case getFolders(order: FolderOrder?, page: Int, size: Int)
    /// 컬렉션 안의 폴더 목록 조회
    ///
    /// 구독이 끝난 사람도 조회할 수 있습니다.
    case getCollectionFolders(collectionId: Int, page: Int, size: Int)
    /// 폴더·컬렉션 목록 조회 - 페이징X
    /// (사용화면: 아이템 담기, 폴더 순서 정렬)
    case getFolderList(order: FolderOrder?)
    /// 폴더·컬렉션 만들기
    case addFolder(request: CreateFolderV3Request)
    /// 폴더·컬렉션 이름 수정
    case modifyFolder(id: Int, request: UpdateFolderV3Request)
    /// 폴더·컬렉션 순서 정렬
    ///
    /// 최상위에 있는 것 **전부**를 원하는 순서대로 보냅니다. 일부만 보낼 수 없고,
    /// 컬렉션 안의 폴더는 보내지 않습니다. 구독이 끝나도 바꿀 수 있습니다.
    case reorderFolders(items: [FolderOrderItem])
    /// 폴더·컬렉션 삭제
    ///
    /// 폴더를 지우면 담겨 있던 아이템은 폴더 미지정으로 남습니다.
    /// 컬렉션을 지우면 **안의 폴더도 모두** 지워지고, 그 아이템들도 폴더 미지정이 됩니다.
    /// 구독이 끝나도 지울 수 있습니다.
    case deleteFolder(id: Int, type: FolderEntryType)
    /// 폴더 내 아이템 목록 조회 (+ 통화별 총 가격)
    case getFolderItemList(folderId: Int, page: Int, size: Int, itemStatus: ItemStatusType?)
    /// 폴더 대표 사진 후보 이미지 조회
    case getFolderThumbnailImages(folderId: Int, page: Int, size: Int)
    /// 폴더 대표 사진 지정 (컬렉션 안 폴더는 구독이 없으면 403)
    case setFolderThumbnail(folderId: Int, itemImageId: Int)
    /// 폴더 대표 사진 해제 (컬렉션 안 폴더는 구독이 없으면 403)
    case deleteFolderThumbnail(folderId: Int)
}

extension FolderV3API: TargetType, AccessTokenAuthorizable {
    public var baseURL: URL {
        return URL(string: "\(NetworkMacro.BaseURLV3)/folder")!
    }

    public var path: String {
        switch self {
        case .getFolders:
            return ""
        case .getCollectionFolders(let collectionId, _, _):
            return "/collection/\(collectionId)"
        case .getFolderList:
            return "/list"
        case .addFolder:
            return ""
        case .modifyFolder(let id, _):
            return "/\(id)"
        case .reorderFolders:
            return "/order"
        case .deleteFolder(let id, _):
            return "/\(id)"
        case .getFolderItemList(let folderId, _, _, _):
            return "/\(folderId)/item"
        case .getFolderThumbnailImages(let folderId, _, _):
            return "/\(folderId)/thumbnail/images"
        case .setFolderThumbnail(let folderId, _):
            return "/\(folderId)/thumbnail"
        case .deleteFolderThumbnail(let folderId):
            return "/\(folderId)/thumbnail"
        }
    }

    public var method: Moya.Method {
        switch self {
        case .getFolders, .getCollectionFolders, .getFolderList,
             .getFolderItemList, .getFolderThumbnailImages:
            return .get
        case .addFolder:
            return .post
        case .modifyFolder, .reorderFolders, .setFolderThumbnail:
            return .put
        case .deleteFolder, .deleteFolderThumbnail:
            return .delete
        }
    }

    public var task: Moya.Task {
        var parameters: [String: Any] = [:]

        switch self {
        case .getFolders(let order, let page, let size):
            // v2 와 같게, 따로 지정하지 않으면 사용자가 정한 순서로 봅니다.
            parameters = ["page": page, "size": size, "order": (order ?? .custom).rawValue]
        case .getCollectionFolders(_, let page, let size):
            // 정렬은 최근 만든 순으로 고정입니다.
            parameters = ["page": page, "size": size]
        case .getFolderList(let order):
            parameters = ["order": (order ?? .custom).rawValue]
        case .addFolder(let request):
            parameters = ["type": request.type.rawValue, "name": request.name]
            if let collectionId = request.collectionId {
                parameters["collectionId"] = collectionId
            }
        case .modifyFolder(_, let request):
            parameters = ["type": request.type.rawValue, "name": request.name]
        case .reorderFolders(let items):
            // 중첩 리터럴은 바깥 타입이 Any 라 추론이 되지 않아 타입을 적어 둡니다.
            let orderItems: [[String: Any]] = items.map { ["type": $0.type.rawValue, "id": $0.id] }
            parameters = ["items": orderItems]
        case .deleteFolder(_, let type):
            // 폴더 ID 와 컬렉션 ID 가 겹칠 수 있어 무엇을 지우는지 함께 보냅니다.
            parameters = ["type": type.rawValue]
        case .getFolderItemList(_, let page, let size, let itemStatus):
            parameters = ["page": page, "size": size]
            if let itemStatus = itemStatus {
                parameters["itemStatus"] = itemStatus.rawValue
            }
        case .getFolderThumbnailImages(_, let page, let size):
            parameters = ["page": page, "size": size]
        case .setFolderThumbnail(_, let itemImageId):
            parameters = ["itemImageId": itemImageId]
        case .deleteFolderThumbnail:
            parameters = [:]
        }

        let encoding: ParameterEncoding = self.method == .post || self.method == .put ? JSONEncoding.default : URLEncoding.default
        return .requestParameters(parameters: parameters, encoding: encoding)
    }

    public var headers: [String : String]? {
        return NetworkMacro.DeviceInfoHeader
    }

    public var authorizationType: Moya.AuthorizationType? {
        return .bearer
    }

    public var validationType: ValidationType {
        return .successCodes
    }
}
