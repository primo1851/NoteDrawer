import Foundation

/// Warns before saving, importing or backing up when the iPad is nearly full, and explains a
/// write that failed for lack of space (KAN-26). Capacity is passed in, so tests can fake it.
enum StorageGuard {
    enum Operation: Equatable {
        case save
        case importing(bytes: Int64)
        case backup(bytes: Int64)
        case archive(bytes: Int64)
    }

    /// Below this much free space Grimoire warns before it writes.
    static let reserve: Int64 = 200 * 1_000_000

    /// Free space needed for the operation: an import stores the file and what it becomes,
    /// a backup copies the library, and an archive is gathered in a folder before it is zipped.
    static func needed(_ operation: Operation) -> Int64 {
        switch operation {
        case .save: return 0
        case .importing(let bytes): return max(0, bytes) * 2
        case .backup(let bytes): return max(0, bytes)
        case .archive(let bytes): return max(0, bytes) * 2
        }
    }

    /// A warning to show before the operation, or nil when there is room or the capacity is unknown.
    static func warning(available: Int64?, for operation: Operation) -> String? {
        guard let available else { return nil }
        let need = needed(operation)
        guard available < reserve + need else { return nil }
        let free = size(max(0, available))
        switch operation {
        case .save:
            return "This iPad is almost full (\(free) free). Saving may fail. Free up space in Settings › General › iPad Storage, or tap Clean unused page files in Grimoire's Storage settings."
        case .importing:
            return "This iPad has \(free) free, and this import needs about \(size(need)). Free up space in Settings › General › iPad Storage, then try again."
        case .backup:
            return "This iPad has \(free) free, and the backup needs about \(size(need)). Free up space in Settings › General › iPad Storage, then try again."
        case .archive:
            return "This iPad has \(free) free, and the archive needs about \(size(need)). Free up space in Settings › General › iPad Storage, then try again."
        }
    }

    /// Whether the operation should stop rather than start: there is less space than it needs.
    static func blocks(available: Int64?, for operation: Operation) -> Bool {
        guard let available, operation != .save else { return false }
        return available < needed(operation)
    }

    /// True when the error, or one it wraps, says the disk is full.
    static func isOutOfSpace(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteOutOfSpaceError { return true }
        if ns.domain == NSPOSIXErrorDomain && ns.code == Int(ENOSPC) { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isOutOfSpace(underlying) }
        return false
    }

    /// The message for a failed save: names the cause when it is space, and says what is safe.
    static func saveFailed(_ error: Error) -> String {
        if isOutOfSpace(error) {
            return "Not saved: this iPad is out of space. Your last saved version is safe. Free up space, then tap Save now."
        }
        return "Save failed: \(error.localizedDescription)"
    }

    /// The message for a failed import or backup.
    static func failed(_ what: String, _ error: Error) -> String {
        if isOutOfSpace(error) { return "\(what) stopped: this iPad is out of space. Nothing in your library changed." }
        return "\(what) failed: \(error.localizedDescription)"
    }

    static func size(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1_000_000
        if mb >= 1000 { return String(format: "%.1f GB", mb / 1000) }
        return "\(Int(mb.rounded())) MB"
    }
}
