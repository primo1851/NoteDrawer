import Foundation

func sessionGuardTest() {
    // KAN-76: a clean close says nothing; an unclean one says whether work was recovered.
    precondition(SessionGuard.notice(previousSessionOpen: false, recoveredRevision: 7) == nil)
    precondition(SessionGuard.notice(previousSessionOpen: true, recoveredRevision: 7)?.contains("recovered") == true)
    precondition(SessionGuard.notice(previousSessionOpen: true, recoveredRevision: nil)?.contains("as last saved") == true)
    // A save asked for while the Pencil is down waits, but never longer than ten seconds.
    precondition(!SavePacing.shouldWait(penDown: false, waitingSince: nil, now: 100))
    precondition(SavePacing.shouldWait(penDown: true, waitingSince: nil, now: 100))
    precondition(SavePacing.shouldWait(penDown: true, waitingSince: 95, now: 100))
    precondition(!SavePacing.shouldWait(penDown: true, waitingSince: 89, now: 100))

    // An interrupted save, its revision written but the manifest not, comes back on open.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("session-guard-\(UUID().uuidString).grimoire")
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    try! package.save(doc)
    let manifest = try! Data(contentsOf: root.appendingPathComponent("manifest.json"))
    doc.title = "Written just before the crash"
    doc.revision += 1
    try! package.save(doc)
    try! manifest.write(to: root.appendingPathComponent("manifest.json"))   // the manifest write never happened
    precondition(try! package.load().revision == doc.revision - 1)
    let resumed = try! package.resumeAfterInterruption()
    precondition(resumed.recovered && resumed.document.title == "Written just before the crash")
    precondition(SessionGuard.notice(previousSessionOpen: true, recoveredRevision: resumed.document.revision)?.contains("recovered") == true)
    print("PASS: after a crash the person is told, interrupted saves come back, and saves wait for the Pencil to lift")
}
