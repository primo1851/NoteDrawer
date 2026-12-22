import Foundation

func personalDeskTest() throws {
    let document = DomainDocument()
    let page = document.pages[0]
    let address = PageAddress(notebookID: document.id, pageID: page.id)
    var library = PersonalDesks()
    library.current.pin(address)
    library.current.pin(address)
    precondition(library.current.items.count == 1)
    let another = PageAddress(notebookID: UUID(), pageID: address.pageID)
    library.current.pin(another)
    precondition(library.current.items.count == 2)
    let before = library
    library.add("  Research  ", infinite: true)
    precondition(library.current.infinite && library.current.name == "Research")
    library.current.pin(address)
    library.current.move(address, by: CGSize(width: -2, height: 3))
    precondition(library.current.items[0].center.x < -1)
    library.current.offset = CGPoint(x: 1, y: -2)
    library.current.zoom = 1.4
    let bytes = try JSONEncoder().encode(library)
    let restored = try PersonalDesks.read(bytes)
    precondition(restored == library)
    var scattered = restored.current
    let screen = CGSize(width: 940, height: 720)
    let placement = scattered.items
    scattered.resetView(in: screen)
    precondition(!scattered.sideBySide && scattered.items == placement)
    precondition(CGRect(origin: .zero, size: screen).contains(scattered.frame(for: placement[0], in: screen)))
    scattered.pin(another)
    scattered.move(another, by: CGSize(width: 80, height: -10))
    scattered.resetView(in: screen)
    precondition(scattered.sideBySide)
    var resumed = restored
    let session = PersonalDesk.Session(layer: UUID(), mode: "Write", tool: "pen", ink: "0,0,0", book: UUID())
    let deskID = resumed.current.id
    resumed.select(before.current.id)
    resumed.remember(session, for: address, on: deskID)
    precondition(resumed.current.focused == nil)
    resumed.select(deskID)
    let reloaded = try PersonalDesks.read(JSONEncoder().encode(resumed))
    precondition(reloaded.current.focused == address && reloaded.current.items.first?.session == session)
    resumed.relocate(address, to: another)
    precondition(resumed.current.focused == another && resumed.current.items.first?.session == session)
    resumed.current.unpin(another)
    precondition(resumed.current.focused == nil)
    library.current.setInfinite(false)
    precondition(library.current.offset == .zero)
    for size in [CGSize(width: 940, height: 720), CGSize(width: 580, height: 1050), CGSize(width: 320, height: 420)] {
        let frame = library.current.frame(for: library.current.items[0], in: size)
        precondition(CGRect(origin: .zero, size: size).contains(frame))
    }
    let viewport = CGSize(width: 720, height: 720)
    library.current.drag(address, translation: CGSize(width: 25, height: -30), in: viewport)
    let moved = library.current.frame(for: library.current.items[0], in: viewport)
    precondition(abs(moved.minX - 25) < 0.001 && abs(moved.maxY - 690) < 0.001)
    var malformed = library
    malformed.current.items.append(library.current.items[0])
    let duplicate = try JSONEncoder().encode(malformed)
    precondition((try? PersonalDesks.read(duplicate)) == nil)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var source = document
    var second = DomainPage(name: "Second")
    second.layers = [.vectorInk()]
    source.pages.append(second)
    try package.save(source)
    for _ in 0..<2 {
        let preview = try package.previewPage(second.id)
        let missing = try package.previewPage(UUID())
        precondition(preview == second && missing == nil)
        PackageCache.shared.forget(root)
    }
    library.removeCurrent()
    precondition(library == before)
    library.removeCurrent()
    precondition(library == before)
    do {
        _ = try PersonalDesks.read(Data("{}".utf8))
        preconditionFailure("Do not overwrite a damaged desk")
    } catch {}
    // Resetting an unreadable layout keeps its bytes, so nothing is lost for good.
    let suite = "desk-reset-\(UUID())"
    guard let defaults = UserDefaults(suiteName: suite) else { throw DomainError.invalid }
    defer { defaults.removePersistentDomain(forName: suite) }
    let unreadable = Data("{\"version\":9}".utf8)
    defaults.set(unreadable, forKey: PersonalDesks.storageKey)
    PersonalDesks.setAside(in: defaults)
    precondition(defaults.object(forKey: PersonalDesks.storageKey) == nil)
    precondition(defaults.data(forKey: PersonalDesks.setAsideKey) == unreadable)
    PersonalDesks.setAside(in: defaults)
    precondition(defaults.data(forKey: PersonalDesks.setAsideKey) == unreadable)
    print("PASS: desk identity, independent layouts, bounds, switching and recovery")
}
