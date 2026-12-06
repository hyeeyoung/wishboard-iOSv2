//
//  FolderViewModel.swift
//  WishboardV2
//
//  Created by gomin on 8/18/24.
//

import Foundation
import Foundation
import Combine
import WBNetwork
import Moya

final class FolderViewModel {
    @Published var folders: [FolderListResponse] = []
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
    
    // 순서
    private let orderKey = "folderlist_order"
    
    // MARK: - Init
    init() { }
    
    /// 폴더 가져오기
    func fetchFolders(reset: Bool = false) {
        guard !isLoading, hasMore || reset else { return }
        isLoading = true
        isInitialLoading = reset && !isRefreshing && !hasLoadedOnce

        if reset {
            page = 0
            hasMore = true
        }

        let requestPage = page

        _Concurrency.Task {
            do {
                let usecase = GetFoldersUseCase()
                let response = try await usecase.execute(page: requestPage, size: pageSize)
                let received = response.data?.content ?? []
                let isLast = response.data?.last ?? true

                // 컬렉션뷰가 메인에서 읽는 배열이라, 변경도 메인에서만 합니다.
                // 백그라운드에서 비우거나 채우면 셀을 그리는 도중 개수가 어긋나 크래시가 납니다.
                await MainActor.run {
                    if reset { self.folders.removeAll() }
                    self.folders.append(contentsOf: received)

                    // 다음 페이지 여부 및 page 증가
                    self.hasMore = !isLast
                    if self.hasMore {
                        self.page += 1
                    }

                    self.finishLoading()
                }
            } catch {
                await MainActor.run {
                    if reset { self.folders = [] }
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
        guard currentIndex >= folders.count - prefetchDistance else { return }
        fetchFolders()
    }
    
    // 폴더 이름 변경
    func renameFolder(id: Int, newName: String) async throws {
        do {
            let usecase = ModifyFolderNameUseCase()
            let _ = try await usecase.execute(folderId: String(id), folderName: newName)
            
            DispatchQueue.main.async {
                if let index = self.folders.firstIndex(where: { $0.id == id }) {
                    self.folders[index].folderName = newName
                    SnackBar.shared.show(type: .modifyFolder)
                }
            }
        } catch {
            if let moyaError = error as? MoyaError, let response = moyaError.response {
                self.folderActionFail?(response.statusCode)
            }
            throw error
        }
    }
    
    // 폴더 추가
    func addFolder(name: String) async throws {
        do {
            let usecase = AddFolderNameUseCase()
            let _ = try await usecase.execute(folderName: name)
            
            DispatchQueue.main.async {
                self.fetchFolders(reset: true)
                SnackBar.shared.show(type: .addFolder)
            }
        } catch {
            if let moyaError = error as? MoyaError, let response = moyaError.response {
                self.folderActionFail?(response.statusCode)
            }
            throw error
        }
    }
    
    // 폴더 삭제
    func deleteFolder(id: Int) {
        _Concurrency.Task {
            do {
                let usecase = DeleteFolderUseCase()
                let _ = try await usecase.execute(folderId: String(id))
                
                DispatchQueue.main.async {
                    self.folders.removeAll { $0.id == id }
                    SnackBar.shared.show(type: .deleteFolder)
                }
            } catch {
                throw error
            }
        }
    }
}
