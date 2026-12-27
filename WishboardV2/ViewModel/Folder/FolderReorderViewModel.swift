//
//  FolderReorderViewModel.swift
//  WishboardV2
//
//  Created by gomin on 3/14/26.
//

import Foundation
import Combine
import WBNetwork

final class FolderReorderViewModel {

    /// 최상위에 있는 폴더와 컬렉션. 둘은 섞어서 정렬할 수 있습니다. (#225)
    @Published var entries: [FolderOrCollectionInfo] = []
    @Published var isSaveEnabled: Bool = false
    @Published var showRestoreButton: Bool = true
    /// 폴더 리스트 조회 중인지 여부
    @Published var isLoading: Bool = false

    private var originalOrder: [String] = []

    /// 순서를 비교할 때 쓰는 열쇠.
    ///
    /// **폴더와 컬렉션은 번호가 따로 매겨집니다.** 폴더 3번과 컬렉션 3번은 서로 다른 것이라
    /// 번호만으로 비교하면 바뀐 순서를 못 알아보거나 엉뚱한 줄을 되돌립니다.
    /// 그래서 종류를 앞에 붙여 씁니다.
    private static func key(_ entry: FolderOrCollectionInfo) -> String? {
        guard let type = entry.type, let id = entry.id else { return nil }
        return "\(type.rawValue)-\(id)"
    }

    /// 폴더·컬렉션 가져오기 (초기 데이터)
    ///
    /// 정렬 화면에서는 **`hidden` 을 거르지 않습니다.** 구독이 끝나도 순서는 바꿀 수 있어서,
    /// 지금 담을 수 없는 컬렉션도 그대로 보여 줘야 합니다.
    func fetchFolders() {
        Task {
            isLoading = true
            defer { isLoading = false }

            do {
                let usecase = GetFolderListV3UseCase()
                let response = try await usecase.execute()

                self.entries = response
                self.originalOrder = entries.compactMap { Self.key($0) }
                evaluateState()
            } catch {
                entries = []
                throw error
            }
        }
    }

    // drag reorder
    func moveItem(from: Int, to: Int) {
        let item = entries.remove(at: from)
        entries.insert(item, at: to)

        evaluateState()
    }

    /// 폴더·컬렉션 재정렬.
    ///
    /// 최상위에 있는 것을 **전부** 원하는 순서대로 보냅니다.
    func updateFolderOrders() async throws {
        let items = entries.compactMap { entry -> FolderOrderItem? in
            guard let type = entry.type, let id = entry.id else { return nil }
            return FolderOrderItem(type: type, id: id)
        }

        _ = try await ReorderFoldersV3UseCase().execute(items: items)

        self.saveCompleted()
    }

    private func evaluateState() {
        let current = entries.compactMap { Self.key($0) }

        // 저장 버튼
        isSaveEnabled = current != originalOrder

        // 되돌리기 버튼
        showRestoreButton = current != originalOrder
    }

    func restoreOriginalOrder() {
        guard !originalOrder.isEmpty else { return }

        let byKey: [String: FolderOrCollectionInfo] = Dictionary(
            uniqueKeysWithValues: entries.compactMap {
                guard let key = Self.key($0) else { return nil }
                return (key, $0)
            }
        )

        entries = originalOrder.compactMap { byKey[$0] }

        evaluateState()
    }

    private func saveCompleted() {
        originalOrder = entries.compactMap { Self.key($0) }
        evaluateState()
    }
}
