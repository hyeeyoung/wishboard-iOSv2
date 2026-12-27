//
//  CollectionDetailViewModel.swift
//  WishboardV2
//
//  컬렉션 상세 화면의 상태. 컬렉션 안에는 **폴더만** 들어 있습니다. (#222)
//
//  Created by gomin on 12/27/26.
//

import Foundation
import Combine
import WBNetwork
import Moya
import Core

final class CollectionDetailViewModel {

    /// 컬렉션 안의 폴더. 정렬은 최근 만든 순으로 서버가 고정합니다.
    @Published var folders: [FolderListResponse] = []
    /// 상단바에 띄우는 컬렉션 이름.
    ///
    /// 들어올 때 폴더 탭에서 받은 이름으로 시작하고, 조회가 끝나면 서버 값으로 맞춥니다.
    /// 다른 기기에서 이름을 바꿔 둔 경우가 있어서입니다.
    @Published var collectionName: String
    /// 폴더 목록 조회 중인지. 첫 조회에만 로딩뷰를 띄웁니다.
    @Published var isInitialLoading: Bool = false

    let collectionId: Int

    // Paging
    private var isLoading: Bool = false
    private var isRefreshing: Bool = false
    private var hasMore: Bool = true
    private var page: Int = 0          // 서버의 data.number (0-based)
    private let pageSize: Int = 10     // 서버의 data.size와 일치

    init(collectionId: Int, collectionName: String) {
        self.collectionId = collectionId
        self.collectionName = collectionName
    }

    // MARK: - 조회

    func fetchFolders(reset: Bool = false) {
        guard !isLoading, hasMore || reset else { return }
        isLoading = true
        isInitialLoading = reset && !isRefreshing

        if reset {
            page = 0
            hasMore = true
        }

        let requestPage = page

        _Concurrency.Task {
            do {
                let usecase = GetCollectionFoldersUseCase()
                let response = try await usecase.execute(collectionId: collectionId,
                                                         page: requestPage,
                                                         size: pageSize)
                let received = response.folders?.content ?? []
                let isLast = response.folders?.last ?? true
                let name = response.collectionName

                // 컬렉션뷰가 메인에서 읽는 배열이라, 변경도 메인에서만 합니다.
                await MainActor.run {
                    if reset { self.folders.removeAll() }
                    self.folders.append(contentsOf: received)

                    if let name = name, !name.isEmpty {
                        self.collectionName = name
                    }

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
                }
            }
        }
    }

    private func finishLoading() {
        isLoading = false
        isRefreshing = false
        isInitialLoading = false
    }

    /// 풀-투-리프레시에서 호출
    func refresh() {
        guard !isLoading else { return }
        isRefreshing = true
        fetchFolders(reset: true)
    }

    /// 다음 페이지를 미리 불러올 거리. 끝에서 이만큼 남으면 요청합니다.
    private var prefetchDistance: Int { pageSize }

    func loadNextIfNeeded(currentIndex: Int) {
        guard currentIndex >= folders.count - prefetchDistance else { return }
        fetchFolders()
    }

    // MARK: - 변경

    /// 컬렉션 안에 폴더 추가. 구독이 없으면 서버가 403 으로 막습니다.
    func addFolder(name: String) async throws {
        do {
            let usecase = AddFolderV3UseCase()
            let _ = try await usecase.execute(request: .folder(name: name, in: collectionId))

            await MainActor.run {
                self.fetchFolders(reset: true)
                SnackBar.shared.show(type: .addFolder)
            }
        } catch {
            throw error
        }
    }

    /// 컬렉션 안 폴더의 이름 수정
    func renameFolder(id: Int, newName: String) async throws {
        do {
            let usecase = ModifyFolderV3UseCase()
            let _ = try await usecase.execute(id: id,
                                              request: UpdateFolderV3Request(type: .folder, name: newName))

            await MainActor.run {
                if let index = self.folders.firstIndex(where: { $0.id == id }) {
                    self.folders[index].folderName = newName
                }
                SnackBar.shared.show(type: .modifyFolder)
            }
        } catch {
            throw error
        }
    }

    /// 컬렉션 안 폴더 삭제. 구독이 끝나도 지울 수 있습니다.
    func deleteFolder(id: Int) {
        _Concurrency.Task {
            do {
                let usecase = DeleteFolderV3UseCase()
                let _ = try await usecase.execute(id: id, type: .folder)

                await MainActor.run {
                    self.folders.removeAll { $0.id == id }
                    SnackBar.shared.show(type: .deleteFolder)
                }
            } catch {
                // 실패 토스트는 ErrorPlugin 에서 공통 처리합니다.
            }
        }
    }
}
