import Foundation

func storageGuardTest() {
    // KAN-26: a fake capacity provider decides whether a warning shows.
    let plenty: Int64 = 5_000_000_000, low: Int64 = 120_000_000
    precondition(StorageGuard.warning(available: nil, for: .save) == nil)
    precondition(StorageGuard.warning(available: plenty, for: .save) == nil)
    precondition(StorageGuard.warning(available: low, for: .save)?.contains("120 MB free") == true)
    // A 400 MB import needs room for the file and the book it becomes.
    precondition(StorageGuard.warning(available: 900_000_000, for: .importing(bytes: 400_000_000))?.contains("800 MB") == true)
    precondition(StorageGuard.warning(available: plenty, for: .importing(bytes: 400_000_000)) == nil)
    precondition(StorageGuard.warning(available: low, for: .backup(bytes: 50_000_000)) != nil)
    precondition(StorageGuard.blocks(available: 100, for: .backup(bytes: 1000)))
    precondition(!StorageGuard.blocks(available: 100, for: .save))
    precondition(StorageGuard.size(2_345_000_000) == "2.3 GB")

    // A full disk is named as the cause, directly or wrapped.
    let full = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)
    let wrapped = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                          userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))])
    precondition(StorageGuard.isOutOfSpace(full) && StorageGuard.isOutOfSpace(wrapped))
    precondition(!StorageGuard.isOutOfSpace(NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError)))
    precondition(StorageGuard.saveFailed(wrapped).contains("out of space") && StorageGuard.saveFailed(wrapped).contains("last saved version is safe"))
    precondition(StorageGuard.failed("Backup", full).hasPrefix("Backup stopped"))

    // A write that fails keeps the last committed revision.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("storage-guard-\(UUID().uuidString).grimoire")
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    doc.title = "Saved"
    try! package.save(doc)
    doc.title = "Never written"
    doc.revision += 1
    // Block the next revision's file, as a full disk would.
    let blocked = root.appendingPathComponent("revisions/\(doc.revision).json/x")
    try! FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)
    var threw = false
    do { try package.save(doc) } catch { threw = true }
    precondition(threw)
    let kept = try! package.load()
    precondition(kept.title == "Saved" && kept.revision == doc.revision - 1)
    print("PASS: storage: low-space warnings for save, import and backup; full-disk errors named; failed writes keep the last revision")
}
