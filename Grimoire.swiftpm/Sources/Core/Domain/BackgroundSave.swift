import Foundation

// Single writer for all packages. Pending snapshots coalesce by notebook ID;
// a snapshot already being written is never mutated by a subsequent edit.
final class BackgroundSave {
    typealias Completion = (UUID, Int, Result<Void, Error>) -> Void
    private struct Job {
        let document: DomainDocument
        let package: DomainPackage
        let completion: Completion
    }
    private let queue = DispatchQueue(label: "grimoire.package.writer", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: [UUID: Job] = [:]
    private var running = false

    func submit(_ document: DomainDocument, to package: DomainPackage, completion: @escaping Completion) {
        lock.lock()
        if let old = pending[document.id], old.document.revision > document.revision { lock.unlock(); return }
        pending[document.id] = Job(document: document, package: package, completion: completion)
        if !running {
            running = true
            queue.async { self.drain() }
        }
        lock.unlock()
    }
    private func take() -> Job? {
        lock.lock(); defer { lock.unlock() }
        guard let id = pending.keys.first else { running = false; return nil }
        return pending.removeValue(forKey: id)
    }
    private func drain() {
        while let job = take() {
            let result = Result { try job.package.save(job.document) }
            job.completion(job.document.id, job.document.revision, result)
        }
    }
    // Call from the workspace actor, never from a writer callback.
    // Explicit flush is a barrier and retries the newest snapshot on failure.
    func flush(_ document: DomainDocument, to package: DomainPackage) throws {
        try queue.sync { try package.save(document) }
    }
    func waitUntilIdle() { queue.sync {} }
}
