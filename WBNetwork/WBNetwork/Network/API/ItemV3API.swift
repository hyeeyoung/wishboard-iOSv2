//
//  ItemV3API.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation
import Moya
import Core

/// v3 아이템 등록·수정 요청.
///
/// v2(`RequestItemDTO`) 와 두 가지가 다릅니다.
/// - `itemPrice` 가 **소수를 담을 수 있는 `Decimal`** 입니다. (v2 는 `Int`)
/// - `itemCurrency` 가 생겼습니다. **보내지 않으면 서버가 KRW 로 저장**하므로,
///   통화 UI 가 없는 동안에는 nil 로 두면 v2 와 똑같이 동작합니다.
public struct RequestItemV3DTO {
    public let folderId: Int?
    public let photos: [Data]?
    public let itemName: String
    public let itemPrice: Decimal
    /// ISO 4217 세 글자 코드. nil 이면 서버가 KRW 로 저장합니다.
    public let itemCurrency: String?
    /// 등록은 2048자, **수정은 1024자**까지입니다.
    public let itemURL: String?
    public let itemMemo: String?
    public let itemNotificationType: String?
    public var itemNotificationDate: String?
    /// 수정할 때 **반드시** 보냅니다. 서버가 가진 값과 다르면 409 입니다.
    public var version: Int?
    /// 수정할 때 **반드시** 보냅니다. 사진을 그대로 두면 false 입니다.
    public var imageChanged: Bool?

    public init(folderId: Int?,
                photos: [Data]?,
                itemName: String,
                itemPrice: Decimal,
                itemCurrency: String? = nil,
                itemURL: String?,
                itemMemo: String?,
                itemNotificationType: String?,
                itemNotificationDate: String?,
                version: Int? = nil,
                imageChanged: Bool? = nil) {
        self.folderId = folderId
        self.photos = photos
        self.itemName = itemName
        self.itemPrice = itemPrice
        self.itemCurrency = itemCurrency
        self.itemURL = itemURL
        self.itemMemo = itemMemo
        self.itemNotificationType = itemNotificationType
        self.itemNotificationDate = itemNotificationDate
        self.version = version
        self.imageChanged = imageChanged
    }
}

public enum ItemV3API {
    /// 아이템 상세 조회
    case getItemDetail(id: Int)
    /// 아이템 등록 (컬렉션 안 폴더에 담으면 구독이 없을 때 403)
    case addItem(type: AddItemType, item: RequestItemV3DTO)
    /// 아이템 수정 (컬렉션 안 폴더로 옮기면 구독이 없을 때 403)
    case modifyItem(id: Int, item: RequestItemV3DTO)
    /// 아이템의 폴더 지정
    ///
    /// 구독이 없는데 컬렉션 안 폴더로 지정하면 403 입니다.
    /// 같은 컬렉션의 다른 폴더로 옮기는 것도 포함이고, 이미 담긴 폴더 그대로면 허용됩니다.
    case modifyItemFolder(itemId: Int, folderId: Int)
    /// 아이템의 폴더 지정 해제
    ///
    /// 폴더에서 빼는 것은 **구독이 없어도 됩니다.** (403 이 없습니다)
    case removeItemFolder(itemId: Int, folderId: Int)
    /// 아이템 파싱
    case parseItemUrl(link: String)
    /// 폴더에서 아이템 일괄 제거
    case removeItemsFromFolderBulk(request: BulkRemoveItemsFromFolderRequest)
}

extension ItemV3API: TargetType, AccessTokenAuthorizable {

    public var baseURL: URL {
        return URL(string: "\(NetworkMacro.BaseURLV3)/item")!
    }

    public var path: String {
        switch self {
        case .getItemDetail(let id):
            return "/\(id)"
        case .addItem:
            return ""
        case .modifyItem(let id, _):
            return "/\(id)"
        case .modifyItemFolder(let itemId, let folderId),
             .removeItemFolder(let itemId, let folderId):
            return "/\(itemId)/folder/\(folderId)"
        case .parseItemUrl:
            return "/parse"
        case .removeItemsFromFolderBulk(let request):
            return "/bulk/folder/\(request.folderId)"
        }
    }

    public var method: Moya.Method {
        switch self {
        case .getItemDetail, .parseItemUrl:
            return .get
        case .addItem:
            return .post
        case .modifyItem, .modifyItemFolder:
            return .put
        case .removeItemFolder, .removeItemsFromFolderBulk:
            return .delete
        }
    }

    public var task: Moya.Task {
        var parameters: [String: Any] = [:]

        switch self {
        case .parseItemUrl(let link):
            parameters = ["site": link]
        case .addItem(let type, let item):
            let data = makeMultipartFormData(param: item)
            return .uploadCompositeMultipart(data, urlParameters: ["type": type.rawValue])
        case .modifyItem(_, let item):
            let data = makeMultipartFormData(param: item)
            return .uploadMultipart(data)
        case .removeItemsFromFolderBulk(let request):
            // 폴더 ID는 경로에 들어가므로, 쿼리에는 범위와 상태 필터만 담습니다.
            var urlParameters: [String: Any] = ["scope": request.scope.rawValue]
            if let itemStatus = request.itemStatus {
                urlParameters["itemStatus"] = itemStatus.rawValue
            }

            var bodyParameters: [String: Any] = [:]
            if let itemIds = request.itemIds {
                bodyParameters["itemIds"] = itemIds
            }
            if let excludeItemIds = request.excludeItemIds {
                bodyParameters["excludeItemIds"] = excludeItemIds
            }

            return .requestCompositeParameters(bodyParameters: bodyParameters,
                                               bodyEncoding: JSONEncoding.default,
                                               urlParameters: urlParameters)
        case .getItemDetail, .modifyItemFolder, .removeItemFolder:
            parameters = [:]
        }

        let encoding: ParameterEncoding = self.method == .post ? JSONEncoding.default : URLEncoding.default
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

    func makeMultipartFormData(param: RequestItemV3DTO) -> [Moya.MultipartFormData] {
        var formData: [Moya.MultipartFormData] = []

        // Required Datas - itemName, itemPrice
        // Decimal 은 JSONSerialization 이 그대로 받지 못해 NSDecimalNumber 로 넘깁니다.
        // Double 로 바꾸면 소수 자리에서 값이 틀어질 수 있습니다.
        var requestBody: [String: Any] = [
            "itemName": param.itemName,
            "itemPrice": NSDecimalNumber(decimal: param.itemPrice)
        ]

        if let folderId = param.folderId {
            requestBody["folderId"] = folderId
        }
        // 보내지 않으면 서버가 KRW 로 저장합니다.
        if let itemCurrency = param.itemCurrency, !itemCurrency.isEmpty {
            requestBody["itemCurrency"] = itemCurrency
        }
        if let itemURL = param.itemURL, !itemURL.isEmpty {
            requestBody["itemUrl"] = itemURL
        }
        // 빈 문자열도 그대로 보내야 기존 메모를 지울 수 있습니다.
        if let itemMemo = param.itemMemo {
            requestBody["itemMemo"] = itemMemo
        }
        if let notificationType = param.itemNotificationType, !notificationType.isEmpty {
            requestBody["itemNotificationType"] = notificationType
        }
        if let notificationDate = param.itemNotificationDate, !notificationDate.isEmpty {
            requestBody["itemNotificationDate"] = notificationDate
        }
        if let version = param.version {
            requestBody["version"] = version
        }
        if let imageChanged = param.imageChanged {
            requestBody["imageChanged"] = imageChanged
        }

        // JSON 직렬화 → MultipartFormData
        if let jsonData = try? JSONSerialization.data(withJSONObject: requestBody, options: []) {
            let requestPart = MultipartFormData(provider: .data(jsonData), name: "request", mimeType: "application/json")
            formData.append(requestPart)
        }

        // MANUAL - itemImages required
        // PARSING - itemImages optional
        if let photos = param.photos {
            for photo in photos {
                let imageData = MultipartFormData(
                    provider: .data(photo),
                    name: "itemImages",
                    fileName: "item_\(UUID()).jpeg",
                    mimeType: "image/jpeg"
                )
                formData.append(imageData)
            }
        }

        return formData
    }
}
