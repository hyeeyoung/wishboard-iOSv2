//
//  FolderV3Response.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 폴더 목록에 섞여 내려오는 항목의 종류.
///
/// **폴더 ID 와 컬렉션 ID 는 서로 겹칠 수 있습니다.** 두 목록이 한 배열에 섞여 오므로
/// 항상 `type` 과 `id` 를 함께 키로 써야 합니다.
public enum FolderEntryType: String, Decodable {
    case folder = "FOLDER"
    case collection = "COLLECTION"
}

// MARK: - 폴더 탭 목록 (GET /v3/folder)

/// 폴더 탭 목록의 폴더 한 칸.
public struct FolderEntry: Decodable {
    public let id: Int?
    public let name: String?
    public let itemCount: Int?
    /// **항상 한 칸**입니다. 사진이 없으면 그 칸이 nil 입니다.
    public let thumbnails: [String?]?

    public init(id: Int? = nil, name: String? = nil, itemCount: Int? = nil, thumbnails: [String?]? = nil) {
        self.id = id
        self.name = name
        self.itemCount = itemCount
        self.thumbnails = thumbnails
    }
}

/// 폴더 탭 목록의 컬렉션 한 칸.
public struct CollectionEntry: Decodable {
    public let id: Int?
    public let name: String?
    public let folderCount: Int?
    /// **최대 네 칸**입니다. 안의 폴더를 만든 날 내림차순으로 채우고,
    /// 네 개가 안 되면 있는 만큼만, 빈 컬렉션이면 빈 배열입니다.
    public let thumbnails: [String?]?

    public init(id: Int? = nil, name: String? = nil, folderCount: Int? = nil, thumbnails: [String?]? = nil) {
        self.id = id
        self.name = name
        self.folderCount = folderCount
        self.thumbnails = thumbnails
    }
}

/// 폴더 탭 목록의 한 칸. 폴더와 컬렉션이 한 배열에 섞여 옵니다.
///
/// 모르는 `type` 이 와도 목록 전체가 깨지지 않도록 `unknown` 으로 받습니다.
/// 화면에서는 `unknown` 을 걸러 내고 그리면 됩니다.
public enum FolderOrCollection: Decodable {
    case folder(FolderEntry)
    case collection(CollectionEntry)
    case unknown

    private enum TypeKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: TypeKey.self)
        let rawType = try container.decodeIfPresent(String.self, forKey: .type)
        if rawType == FolderEntryType.folder.rawValue {
            self = .folder(try FolderEntry(from: decoder))
        } else if rawType == FolderEntryType.collection.rawValue {
            self = .collection(try CollectionEntry(from: decoder))
        } else {
            self = .unknown
        }
    }

    public var type: FolderEntryType? {
        switch self {
        case .folder: return .folder
        case .collection: return .collection
        case .unknown: return nil
        }
    }

    public var id: Int? {
        switch self {
        case .folder(let entry): return entry.id
        case .collection(let entry): return entry.id
        case .unknown: return nil
        }
    }

    public var name: String? {
        switch self {
        case .folder(let entry): return entry.name
        case .collection(let entry): return entry.name
        case .unknown: return nil
        }
    }

    /// 폴더는 한 칸, 컬렉션은 최대 네 칸입니다.
    public var thumbnails: [String?] {
        switch self {
        case .folder(let entry): return entry.thumbnails ?? []
        case .collection(let entry): return entry.thumbnails ?? []
        case .unknown: return []
        }
    }
}

// MARK: - 페이징 없는 목록 (GET /v3/folder/list)

/// 아이템 담기·폴더 순서 정렬 화면의 폴더.
public struct FolderInfo: Decodable {
    public let id: Int?
    public let name: String?
    /// 구독이 없거나 만료되어 **아이템을 담을 수 없는** 폴더면 true 입니다.
    ///
    /// 최상위 폴더는 항상 false 이고, 컬렉션과 그 안의 폴더만 true 가 될 수 있습니다.
    /// 아이템 담기 화면에서는 숨기고, 폴더 순서 정렬 화면에서는 그대로 보여 줍니다.
    public let hidden: Bool?
    public let thumbnail: String?

    public init(id: Int? = nil, name: String? = nil, hidden: Bool? = nil, thumbnail: String? = nil) {
        self.id = id
        self.name = name
        self.hidden = hidden
        self.thumbnail = thumbnail
    }
}

/// 아이템 담기·폴더 순서 정렬 화면의 컬렉션.
public struct CollectionInfo: Decodable {
    public let id: Int?
    public let name: String?
    public let hidden: Bool?
    /// 이 목록에서는 컬렉션도 **대표 사진 한 장**만 내려옵니다.
    /// 폴더 탭(`GET /v3/folder`)의 컬렉션은 최대 네 칸(`thumbnails`)이라 형태가 다릅니다.
    public let thumbnail: String?
    /// 안의 폴더. 만든 날 내림차순이고, 비어 있으면 빈 배열입니다.
    public let folders: [FolderInfo]?

    public init(id: Int? = nil, name: String? = nil, hidden: Bool? = nil, thumbnail: String? = nil, folders: [FolderInfo]? = nil) {
        self.id = id
        self.name = name
        self.hidden = hidden
        self.thumbnail = thumbnail
        self.folders = folders
    }
}

/// 페이징 없는 폴더 목록의 한 칸.
public enum FolderOrCollectionInfo: Decodable {
    case folder(FolderInfo)
    case collection(CollectionInfo)
    case unknown

    private enum TypeKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: TypeKey.self)
        let rawType = try container.decodeIfPresent(String.self, forKey: .type)
        if rawType == FolderEntryType.folder.rawValue {
            self = .folder(try FolderInfo(from: decoder))
        } else if rawType == FolderEntryType.collection.rawValue {
            self = .collection(try CollectionInfo(from: decoder))
        } else {
            self = .unknown
        }
    }

    public var type: FolderEntryType? {
        switch self {
        case .folder: return .folder
        case .collection: return .collection
        case .unknown: return nil
        }
    }

    public var id: Int? {
        switch self {
        case .folder(let info): return info.id
        case .collection(let info): return info.id
        case .unknown: return nil
        }
    }

    public var name: String? {
        switch self {
        case .folder(let info): return info.name
        case .collection(let info): return info.name
        case .unknown: return nil
        }
    }

    public var hidden: Bool {
        switch self {
        case .folder(let info): return info.hidden ?? false
        case .collection(let info): return info.hidden ?? false
        case .unknown: return false
        }
    }
}

// MARK: - 만들기 / 이름 수정 결과

/// 폴더·컬렉션을 만들거나 이름을 바꾼 뒤의 상태.
public struct FolderV3Response: Decodable {
    public let type: FolderEntryType?
    public let id: Int?
    public let name: String?
    /// 컬렉션 안의 폴더일 때만 값이 있습니다. 최상위 폴더와 컬렉션은 nil 입니다.
    public let collectionId: Int?

    public init(type: FolderEntryType? = nil, id: Int? = nil, name: String? = nil, collectionId: Int? = nil) {
        self.type = type
        self.id = id
        self.name = name
        self.collectionId = collectionId
    }
}

// MARK: - 컬렉션 안 폴더 목록

/// 컬렉션 하나와 그 안의 폴더 목록.
///
/// 구독이 끝난 사람도 조회할 수 있습니다.
public struct CollectionFoldersResponse: Decodable {
    public let collectionId: Int?
    public let collectionName: String?
    /// 정렬은 최근 만든 순으로 고정입니다.
    public let folders: PaginationResponse<[FolderListResponse]>?

    public init(collectionId: Int? = nil, collectionName: String? = nil, folders: PaginationResponse<[FolderListResponse]>? = nil) {
        self.collectionId = collectionId
        self.collectionName = collectionName
        self.folders = folders
    }
}

// MARK: - 폴더 총 가격

/// 폴더에 담긴 아이템의 통화별 합계 한 줄.
public struct FolderTotalPrice: Decodable {
    /// ISO 4217 통화 코드.
    public let currency: String?
    /// **문자열**입니다. 원화는 `"783000"`, 달러는 `"12.50"` 처럼 옵니다.
    /// 숫자로 바꿔 쓸 때 소수점이 있을 수 있다는 점에 주의하세요.
    public let amount: String?

    public init(currency: String? = nil, amount: String? = nil) {
        self.currency = currency
        self.amount = amount
    }
}
