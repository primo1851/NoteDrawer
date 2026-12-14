import Foundation

// UI session state, separate from notebook file format and edit history.
struct NotebookTabs: Codable, Equatable {
    private(set) var ids: [UUID] = []
    static let limit = 6
    mutating func reconcile(available: Set<UUID>) {
        var seen = Set<UUID>()
        ids = Array(ids.filter { available.contains($0) && seen.insert($0).inserted }.prefix(Self.limit))
    }
    @discardableResult mutating func open(_ id: UUID) -> Bool {
        if ids.contains(id) { return true }
        guard ids.count < Self.limit else { return false }
        ids.append(id); return true
    }
    // Prefer the right neighbor, then the left. Closing the last tab is a no-op.
    @discardableResult mutating func close(_ id: UUID, active: UUID) -> UUID? {
        guard ids.count > 1, let index = ids.firstIndex(of: id) else { return nil }
        ids.remove(at: index)
        return id == active ? ids[min(index, ids.count-1)] : active
    }
}
