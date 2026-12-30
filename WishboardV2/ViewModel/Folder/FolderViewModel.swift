//
//  FolderViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import Combine
import WBNetwork
import Moya
import Core

final class FolderViewModel {
    /// 폴더 탭에 보이는 한 줄들. **폴더와 컬렉션이 섞여** 있습니다. (#222)
    ///
    /// 폴더 번호와 컬렉션 번호는 따로 매겨져 서로 겹칠 수 있습니다.
    /// 무엇을 고치고 지울지 찾을 때는 늘 `type` 과 `id` 를 함께 봐야 합니다.
    @Published var entries: [FolderOrCollection] = []
    private var cancellables = Set<AnyCancellable>()
    public var folderActionFail: ((Int) -> Void)?
    
    // Paging
    @Published var isLoading: Bool = false
    @Published var isRefreshing: Bool = false
    /// 로딩뷰를 띄울 조회인지 여부.
    /// 폴더 탭은 탭을 오갈 때마다 재조회하므로, 앱 실행 후 최초 1회에만 띄웁니다.
    /// (페이지 추가 로드, 당겨서 새로고침도 제외)
    @Published var isInitialLoading: Bool = false
    /// 최초 조회를 이미 마쳤는지 여부
    private var hasLoadedOnce: Bool = false
    @Published var hasMore: Bool = true
    private var page: Int = 0          // 서버의 data.number (0-based)
    private let pageSize: Int = 10     // 서버의 data.size와 일치
    /// 지금까지 실제로 불러온 페이지 수. 목록을 갱신할 때 길이를 유지하는 데 씁니다.
    private var loadedPageCount: Int = 0
    
    // 순서
    private let orderKey = "folderlist_order"
    
    // MARK: - Init
    init() { }
    
    /// 폴더·컬렉션 가져오기
    func fetchFolders(reset: Bool = false) {
        guard !isLoading, hasMore || reset else { return }
        isLoading = true
        isInitialLoading = reset && !isRefreshing && !hasLoadedOnce

        if reset {
            page = 0
            hasMore = true
            loadedPageCount = 0
        }

        let requestPage = page

        _Concurrency.Task {
            do {
                let usecase = GetFolderCollectionListUseCase()
                let response = try await usecase.execute(page: requestPage, size: pageSize)
                let received = response.data?.content ?? []
                let isLast = response.data?.last ?? true

                // 컬렉션뷰가 메인에서 읽는 배열이라, 변경도 메인에서만 합니다.
                // 백그라운드에서 비우거나 채우면 셀을 그리는 도중 개수가 어긋나 크래시가 납니다.
                await MainActor.run {
                    if reset { self.entries.removeAll() }
                    self.entries.append(contentsOf: received)
                    self.loadedPageCount += 1

                    // 다음 페이지 여부 및 page 증가
                    self.hasMore = !isLast
                    if self.hasMore {
                        self.page += 1
                    }

                    self.finishLoading()
                }
            } catch {
                await MainActor.run {
                    if reset { self.entries = [] }
                    self.finishLoading()
                    // 필요하면 에러 상태 @Published 추가해서 바인딩
                }
            }
        }
    }

    /// 조회가 끝난 뒤의 공통 상태 정리. 메인에서만 부릅니다.
    private func finishLoading() {
        isLoading = false
        isRefreshing = false
        isInitialLoading = false
        hasLoadedOnce = true
    }

    /// 폴더를 열어 보고 돌아온 뒤 목록을 갱신합니다.
    ///
    /// 1페이지만 다시 불러오면 목록이 10개로 짧아져 **스크롤이 맨 위로 튑니다.**
    /// 아래쪽 폴더를 눌렀다 뒤로 오면 첫 페이지로 돌아가 있던 게 이 때문입니다.
    /// 지금까지 불러온 페이지 수만큼 다시 불러와 길이를 유지합니다.
    ///
    /// 폴더 상세의 `reloadLoadedPages()` 와 같은 방식입니다.
    func reloadLoadedPages() {
        guard !isLoading else { return }
        guard loadedPageCount > 0 else {
            fetchFolders(reset: true)
            return
        }

        isLoading = true
        // 이미 목록이 그려져 있으므로 로딩뷰는 띄우지 않습니다.
        isInitialLoading = false

        let pageCount = loadedPageCount

        _Concurrency.Task {
            do {
                let usecase = GetFolderCollectionListUseCase()
                var reloaded: [FolderOrCollection] = []
                var fetchedPages = 0
                var isLast = true

                for pageIndex in 0..<pageCount {
                    let response = try await usecase.execute(page: pageIndex, size: pageSize)
                    reloaded.append(contentsOf: response.data?.content ?? [])
                    fetchedPages += 1
                    isLast = response.data?.last ?? true
                    if isLast { break }
                }

                let result = reloaded
                let finalPages = fetchedPages
                let finalIsLast = isLast

                await MainActor.run {
                    // **한 번에** 바꿔 넣습니다. `removeAll()` 로 비웠다 채우면 그 사이에
                    // 빈 배열이 발행돼 컬렉션뷰 높이가 0 이 되고, 스크롤이 맨 위로 튑니다.
                    self.entries = result
                    self.loadedPageCount = finalPages
                    self.hasMore = !finalIsLast
                    self.page = finalIsLast ? max(finalPages - 1, 0) : finalPages
                    self.finishLoading()
                }
            } catch {
                // 갱신에 실패하면 보고 있던 목록을 그대로 둡니다.
                await MainActor.run { self.finishLoading() }
            }
        }
    }

    /// 풀-투-리프레시에서 호출
    func refresh() {
        // 이미 조회 중이라면 새로고침 상태만 남아 이후 조회에서 로딩뷰가 빠질 수 있어, 그대로 흘려보냅니다.
        guard !isLoading else { return }
        isRefreshing = true
        fetchFolders(reset: true)
    }

    /// 다음 페이지를 미리 불러올 거리. 끝에서 이만큼 남으면 요청합니다.
    ///
    /// 한 페이지 분량을 미리 받아 두면, 사용자가 바닥에 닿기 전에 다음 페이지가 도착해
    /// 기다리는 구간이 생기지 않습니다. 안드로이드 Paging 의 기본값과 같은 기준입니다.
    private var prefetchDistance: Int { pageSize }

    /// UICollectionView 스크롤 하단 근처에서 호출해 다음 페이지 로드
    func loadNextIfNeeded(currentIndex: Int) {
        guard currentIndex >= entries.count - prefetchDistance else { return }
        fetchFolders()
    }
    
    /// 폴더·컬렉션 이름 변경
    ///
    /// 이름만 바꾸더라도 `type` 을 함께 보내야 합니다. 경로의 id 만으로는 폴더인지
    /// 컬렉션인지 정해지지 않습니다.
    func rename(id: Int, type: FolderEntryType, newName: String) async throws {
        do {
            let usecase = ModifyFolderV3UseCase()
            let _ = try await usecase.execute(id: id, request: UpdateFolderV3Request(type: type, name: newName))
            
            await MainActor.run {
                self.replaceName(id: id, type: type, newName: newName)
                SnackBar.shared.show(type: type == .collection ? .modifyCollection : .modifyFolder)
            }
        } catch {
            if let moyaError = error as? MoyaError, let response = moyaError.response {
                self.folderActionFail?(response.statusCode)
            }
            throw error
        }
    }

    /// 목록 전체를 다시 받지 않고 이름만 갈아 끼웁니다.
    ///
    /// 이름을 고치려고 목록 한참 아래까지 내려온 경우가 많아, 재조회로 맨 위로
    /// 돌려보내지 않으려고 보고 있는 값만 바꿔 줍니다.
    private func replaceName(id: Int, type: FolderEntryType, newName: String) {
        guard let index = entries.firstIndex(where: { $0.id == id && $0.type == type }) else { return }

        switch entries[index] {
        case .folder(let entry):
            entries[index] = .folder(FolderEntry(id: entry.id,
                                                 name: newName,
                                                 itemCount: entry.itemCount,
                                                 thumbnails: entry.thumbnails))
        case .collection(let entry):
            entries[index] = .collection(CollectionEntry(id: entry.id,
                                                         name: newName,
                                                         folderCount: entry.folderCount,
                                                         thumbnails: entry.thumbnails))
        case .unknown:
            break
        }
    }
    
    /// 최상위 폴더 추가. 구독이 없어도 됩니다.
    func addFolder(name: String) async throws {
        try await add(request: .folder(name: name), snackBar: .addFolder)
    }

    /// 컬렉션 추가. 구독이 없으면 서버가 403 으로 막습니다.
    func addCollection(name: String) async throws {
        try await add(request: .collection(name: name), snackBar: .addCollection)
    }

    private func add(request: CreateFolderV3Request, snackBar: SnackBarType) async throws {
        do {
            let usecase = AddFolderV3UseCase()
            let _ = try await usecase.execute(request: request)
            
            await MainActor.run {
                self.fetchFolders(reset: true)
                SnackBar.shared.show(type: snackBar)
            }
        } catch {
            if let moyaError = error as? MoyaError, let response = moyaError.response {
                self.folderActionFail?(response.statusCode)
            }
            throw error
        }
    }
    
    /// 폴더·컬렉션 삭제
    ///
    /// 컬렉션을 지우면 안의 폴더도 함께 지워집니다. 아이템은 폴더 미지정으로 남습니다.
    func delete(id: Int, type: FolderEntryType) {
        _Concurrency.Task {
            do {
                let usecase = DeleteFolderV3UseCase()
                let _ = try await usecase.execute(id: id, type: type)
                
                await MainActor.run {
                    self.entries.removeAll { $0.id == id && $0.type == type }
                    SnackBar.shared.show(type: type == .collection ? .deleteCollection : .deleteFolder)
                }
            } catch {
                // 실패 토스트는 ErrorPlugin 에서 공통 처리합니다.
            }
        }
    }
}
