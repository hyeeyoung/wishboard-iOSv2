//
//  FolderDetailViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/25/24.
//

import Foundation
import Combine
import WBNetwork
import Moya

// MARK: - 폴더 총 가격 표시 상태

/// 폴더 상세 헤더에 보여 줄 총 가격 상태.
///
/// 서버의 `totalPrices` 계열 값은 **nil 과 빈 배열의 뜻이 다릅니다.**
/// - nil: 구독이 없거나 만료돼 서버가 금액을 가린 상태 → `.locked`
/// - 빈 배열: 구독 중이지만 합산할 금액이 없는 상태 → `.empty`
///
/// 두 경우의 화면이 다르기 때문에 `?? []` 로 뭉개지 않고 이 타입으로 구분해 둡니다.
enum FolderTotalPriceDisplay: Equatable {
    /// 금액을 가려야 하는 상태. 기존대로 흐린 숫자와 물음표를 보여 줍니다.
    case locked
    /// 구독 중이지만 보여 줄 금액이 없는 상태. 아무것도 띄우지 않습니다.
    case empty
    /// 구독 중이고 합계가 있는 상태. 흐린 숫자 대신 이 문구를 보여 줍니다.
    case amount(String)

    init(prices: [FolderTotalPrice]?) {
        // nil 은 '구독 없음', 빈 배열은 '구독 중인데 금액 없음' 입니다. 합쳐서 다루면 안 됩니다.
        guard let prices else {
            self = .locked
            return
        }
        guard let text = Self.text(for: prices) else {
            self = .empty
            return
        }
        self = .amount(text)
    }

    /// 서버가 금액을 가린 상태인지. (`totalPrices: null`)
    ///
    /// 빈 배열(`.empty`) 과 구분해야 합니다. 빈 배열은 '구독 중인데 합산할 금액이 없음'
    /// 이라 아무것도 띄우지 않고, 이쪽은 '권한이 없어 가림' 이라 흐린 숫자를 띄웁니다.
    var isLocked: Bool { self == .locked }

    /// 보여 줄 금액 문구. 가려야 하거나 금액이 없으면 nil 입니다.
    var amountText: String? {
        guard case .amount(let text) = self else { return nil }
        return text
    }

    /// 통화별 합계를 한 줄로 잇습니다.
    ///
    /// 서버는 통화가 섞여 있어도 환산하지 않고 통화별로 나눠 주며, 원화가 있으면 맨 앞입니다.
    /// 그래서 받은 순서를 그대로 두고 `783,000원 + $12.50` 처럼 이어 붙입니다.
    /// 숫자로 읽을 수 없는 값만 있으면 nil 입니다.
    private static func text(for prices: [FolderTotalPrice]) -> String? {
        let texts = prices.compactMap { PaymentFormat.price(amountText: $0.amount, currency: $0.currency) }
        guard !texts.isEmpty else { return nil }
        return texts.joined(separator: " + ")
    }
}

final class FolderDetailViewModel {
    
    @Published var items: [WishListResponse] = []
    /// '소장템 제외' 필터가 적용된, 실제로 화면에 노출되는 아이템
    @Published var displayedItems: [WishListResponse] = []
    @Published var isExcludingOwned: Bool = false
    /// 서버가 내려주는 전체 아이템 개수 ('소장템 제외' 필터가 적용된 기준)
    @Published var totalCount: Int = 0
    /// 폴더 전체 아이템의 통화별 합계. 필터나 지금 보는 페이지와 상관없이 늘 폴더 전체 기준입니다.
    ///
    /// **nil 이면 구독이 없어 서버가 가린 것이고, 빈 배열이면 구독 중인데 합산할 금액이 없는 것입니다.**
    /// 뜻이 다르므로 `?? []` 로 뭉개지 않고 서버 값을 그대로 둡니다.
    @Published var totalPrices: [FolderTotalPrice]?
    /// 소장템을 뺀 위시템만의 합계. nil·빈 배열의 뜻은 `totalPrices` 와 같습니다.
    @Published var wishTotalPrices: [FolderTotalPrice]?
    /// 소장템만의 합계. nil·빈 배열의 뜻은 `totalPrices` 와 같습니다.
    ///
    /// 폴더 상세의 필터는 '소장템 제외' 켜고 끄기 두 가지뿐이라, 지금 화면에 쓰는 곳은 없습니다.
    @Published var ownedTotalPrices: [FolderTotalPrice]?
    /// 헤더에 보여 줄 총 가격 상태. 지금 필터에 맞는 합계를 골라 문구로 만들어 둡니다.
    @Published var totalPriceDisplay: FolderTotalPriceDisplay = .locked
    private(set) var folderId: String
    /// v3 API 는 폴더 id 를 숫자로 받습니다. 화면에서 문자열로 넘어와 한 번만 바꿔 둡니다.
    private let numericFolderId: Int?
    private var cancellables = Set<AnyCancellable>()
    
    // Paging
    @Published var isLoading: Bool = false
    @Published var isRefreshing: Bool = false
    /// 첫 조회(또는 목록 갱신) 중인지 여부.
    /// 페이지 추가 로드나 당겨서 새로고침에는 로딩뷰를 띄우지 않습니다.
    @Published var isInitialLoading: Bool = false
    @Published var hasMore: Bool = true
    private var page: Int = 0          // 서버의 data.number (0-based)
    private let pageSize: Int = 10     // 서버의 data.size와 일치
    /// 지금까지 실제로 불러온 페이지 수. 목록을 갱신할 때 길이를 유지하는 데 씁니다.
    private var loadedPageCount: Int = 0
    
    init(folderId: String) {
        self.folderId = folderId
        self.numericFolderId = Int(folderId)

        // 서버에서 필터링된 결과를 받아오지만, 클라이언트 로컬 상태 변경(소장 등록 등)도 반영
        Publishers.CombineLatest($items, $isExcludingOwned)
            .map { items, isExcluding in
                isExcluding ? items.filter { $0.itemStatus != .owned } : items
            }
            .assign(to: &$displayedItems)

        // '소장템 제외' 를 켜면 위시템만의 합계를, 끄면 폴더 전체 합계를 보여 줍니다.
        Publishers.CombineLatest3($totalPrices, $wishTotalPrices, $isExcludingOwned)
            .map { totalPrices, wishTotalPrices, isExcluding -> FolderTotalPriceDisplay in
                FolderTotalPriceDisplay(prices: isExcluding ? wishTotalPrices : totalPrices)
            }
            .assign(to: &$totalPriceDisplay)
    }

    func toggleExcludeOwned() {
        isExcludingOwned.toggle()
        fetchItems(reset: true)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// 폴더의 아이템들 가져오기
    func fetchItems(reset: Bool = false) {
        // 폴더 id 를 숫자로 읽지 못하면 조회할 수 없습니다. 상태를 건드리기 전에 빠져나갑니다.
        guard let numericFolderId else { return }
        guard !isLoading, hasMore || reset else { return }
        isLoading = true
        // 이미 보여 줄 목록이 있다면 로딩뷰를 띄우지 않습니다.
        // 화면에 목록이 그려진 상태에서 로딩뷰가 덮였다 사라지면 깜빡이기 때문입니다.
        isInitialLoading = reset && !isRefreshing && items.isEmpty

        if reset {
            page = 0
            hasMore = true
            loadedPageCount = 0
        }

        let itemStatus: ItemStatusType? = isExcludingOwned ? .wish : nil

        _Concurrency.Task {
            do {
                let usecase = GetFolderItemListV3UseCase()
                let response = try await usecase.execute(folderId: numericFolderId, page: page, size: pageSize, itemStatus: itemStatus)

                if reset { items.removeAll() }

                totalCount = response.data?.totalElements ?? 0
                updateTotalPrices(from: response.data)

                if let itemDatas = response.data?.content {
                    items.append(contentsOf: itemDatas)
                }

                loadedPageCount += 1

                // 다음 페이지 여부 및 page 증가
                hasMore = !(response.data?.last ?? true)
                if hasMore {
                    page += 1
                }

                isLoading = false
                isRefreshing = false
                isInitialLoading = false
            } catch {
                if reset {
                    items = []
                    totalCount = 0
                    updateTotalPrices(from: nil)
                }
                isLoading = false
                isRefreshing = false
                isInitialLoading = false
                
                if let moyaError = error as? MoyaError, let response = moyaError.response {
                    if response.statusCode == 404 {
                        self.items = []
                        self.totalCount = 0
                        self.updateTotalPrices(from: nil)
                    }
                }
            }
        }
    }

    /// 아이템 상세 등에 다녀온 뒤 목록을 갱신합니다.
    ///
    /// 1페이지만 다시 불러오면 목록이 짧아져 스크롤이 맨 위로 튑니다.
    /// 지금까지 불러온 페이지 수만큼 다시 불러와 길이를 유지합니다.
    func reloadLoadedPages() {
        guard let numericFolderId else { return }
        guard !isLoading else { return }
        guard loadedPageCount > 0 else {
            fetchItems(reset: true)
            return
        }

        isLoading = true
        // 이미 목록이 그려져 있으므로 로딩뷰는 띄우지 않습니다.
        isInitialLoading = false

        let pageCount = loadedPageCount
        let itemStatus: ItemStatusType? = isExcludingOwned ? .wish : nil

        _Concurrency.Task {
            do {
                let usecase = GetFolderItemListV3UseCase()
                var reloaded: [WishListResponse] = []
                var fetchedPages = 0
                var isLast = true
                var total = 0
                // 총 가격은 어느 페이지에서나 같은 값이 내려옵니다. 마지막으로 받은 응답을 씁니다.
                var lastData: PaginationResponse<[WishListResponse]>?

                for pageIndex in 0..<pageCount {
                    let response = try await usecase.execute(folderId: numericFolderId,
                                                             page: pageIndex,
                                                             size: pageSize,
                                                             itemStatus: itemStatus)
                    total = response.data?.totalElements ?? 0
                    lastData = response.data
                    reloaded.append(contentsOf: response.data?.content ?? [])
                    fetchedPages += 1
                    isLast = response.data?.last ?? true
                    if isLast { break }
                }

                // 한 번에 바꿔 넣어야 목록이 짧아졌다 늘어나며 스크롤이 튀지 않습니다.
                items = reloaded
                totalCount = total
                updateTotalPrices(from: lastData)
                loadedPageCount = fetchedPages
                hasMore = !isLast
                page = isLast ? max(fetchedPages - 1, 0) : fetchedPages

                isLoading = false
                isInitialLoading = false
            } catch {
                // 갱신에 실패하면 보고 있던 목록을 그대로 둡니다.
                isLoading = false
                isInitialLoading = false
            }
        }
    }

    /// 서버가 내려 준 폴더 총 가격을 그대로 담습니다.
    ///
    /// **nil 과 빈 배열을 구분해야 합니다.** nil 은 구독이 없거나 만료돼 서버가 금액을 가린 것이고,
    /// 빈 배열은 구독 중인데 합산할 금액이 없는 것입니다. `?? []` 로 바꾸면 두 경우가 같아져
    /// 가려야 할 화면과 아무것도 띄우지 않을 화면을 구분할 수 없습니다.
    private func updateTotalPrices(from data: PaginationResponse<[WishListResponse]>?) {
        totalPrices = data?.totalPrices
        wishTotalPrices = data?.wishTotalPrices
        ownedTotalPrices = data?.ownedTotalPrices
    }

    /// 선택한 아이템 일괄 삭제
    func deleteItems(request: BulkDeleteItemsRequest) async throws {
        let usecase = DeleteItemsBulkUseCase()
        _ = try await usecase.execute(request: request)
    }

    /// 선택한 아이템을 폴더에서 일괄 제거. 아이템 자체는 삭제되지 않습니다.
    func removeItemsFromFolder(request: BulkRemoveItemsFromFolderRequest) async throws {
        let usecase = RemoveItemsFromFolderBulkV3UseCase()
        _ = try await usecase.execute(request: request)
    }

    /// 풀-투-리프레시에서 호출
    func refresh() {
        // 이미 조회 중이라면 새로고침 상태만 남아 이후 조회에서 로딩뷰가 빠질 수 있어, 그대로 흘려보냅니다.
        guard !isLoading else { return }
        isRefreshing = true
        fetchItems(reset: true)
    }

    /// 다음 페이지를 미리 불러올 거리. 끝에서 이만큼 남으면 요청합니다.
    ///
    /// 한 페이지 분량을 미리 받아 두면, 사용자가 바닥에 닿기 전에 다음 페이지가 도착해
    /// 기다리는 구간이 생기지 않습니다. 안드로이드 Paging 의 기본값과 같은 기준입니다.
    private var prefetchDistance: Int { pageSize }

    /// UICollectionView 스크롤 하단 근처에서 호출해 다음 페이지 로드
    func loadNextIfNeeded(currentIndex: Int) {
        guard currentIndex >= items.count - prefetchDistance else { return }
        fetchItems()
    }
}
