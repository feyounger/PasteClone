import Foundation
import Combine

/// An in-memory, ordered queue of history items for sequential pasting.
final class PasteStackManager: ObservableObject {
    static let shared = PasteStackManager()

    @Published private(set) var itemIDs: [String] = []
    @Published private(set) var nextIndex: Int = 0

    private init() {}

    var totalCount: Int { itemIDs.count }
    var completedCount: Int { min(nextIndex, itemIDs.count) }
    var pendingIDs: [String] { Array(itemIDs[min(nextIndex, itemIDs.count)...]) }
    var hasNext: Bool { nextIndex < itemIDs.count }

    var progressText: String {
        guard totalCount > 0 else { return "粘贴栈为空" }
        return "已完成 \(completedCount) / \(totalCount)"
    }

    /// Adds items in order, ignoring IDs already in the stack.
    func add(ids: [String]) {
        let existing = Set(itemIDs)
        let newIDs = ids.filter { !existing.contains($0) }
        guard !newIDs.isEmpty else { return }
        itemIDs.append(contentsOf: newIDs)
        notifyChange()
    }

    func nextItem() -> ClipboardItem? {
        while nextIndex < itemIDs.count {
            let id = itemIDs[nextIndex]
            if let item = Database.shared.item(id: id) {
                return item
            }
            nextIndex += 1
        }
        return nil
    }

    func advance() {
        if nextIndex < itemIDs.count {
            nextIndex += 1
        }
        notifyChange()
    }

    func remainingItems() -> [ClipboardItem] {
        pendingIDs.compactMap { Database.shared.item(id: $0) }
    }

    @discardableResult
    func movePending(id: String, up: Bool) -> Bool {
        let start = min(nextIndex, itemIDs.count)
        guard let index = itemIDs[start...].firstIndex(of: id) else { return false }
        let target = index + (up ? -1 : 1)
        guard target >= start, target < itemIDs.count else { return false }
        itemIDs.swapAt(index, target)
        notifyChange()
        return true
    }

    func removePending(id: String) {
        let start = min(nextIndex, itemIDs.count)
        guard let index = itemIDs[start...].firstIndex(of: id) else { return }
        itemIDs.remove(at: index)
        notifyChange()
    }

    func reversePending() {
        let start = min(nextIndex, itemIDs.count)
        guard start < itemIDs.count else { return }
        itemIDs = Array(itemIDs[..<start]) + itemIDs[start...].reversed()
        notifyChange()
    }

    func markAllDone() {
        nextIndex = itemIDs.count
        notifyChange()
    }

    func clear() {
        itemIDs = []
        nextIndex = 0
        notifyChange()
    }

    private func notifyChange() {
        objectWillChange.send()
        NotificationCenter.default.post(name: .pasteStackDidChange, object: self)
    }
}
