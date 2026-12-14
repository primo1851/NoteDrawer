import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

@MainActor final class Store: ObservableObject {
    @Published var book = Notebook(); @Published var status = "Ready"; @Published var books: [UUID] = []; @Published var history: [URL] = []
    let root = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("GrimoireNotebooks",isDirectory:true)
    var pending: Task<Void,Never>?; var ready = false
    var folder: URL { root.appendingPathComponent(book.id.uuidString + ".grimoire",isDirectory:true) }
    func read(_ url:URL) throws -> Notebook { try JSONDecoder().decode(Envelope.self,from:Data(contentsOf:url)).decode() }
    func bytes() throws -> Data { try JSONEncoder().encode(Envelope(book)) }
    func refresh() { books = ((try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []).filter{$0.pathExtension == "grimoire"}.compactMap{UUID(uuidString:$0.deletingPathExtension().lastPathComponent)}; history = ((try? FileManager.default.contentsOfDirectory(at:folder.appendingPathComponent("history"),includingPropertiesForKeys:nil)) ?? []).sorted{$0.lastPathComponent > $1.lastPathComponent} }
    func prepare() { guard !ready else { return }; ready = true; refresh(); if let id = UserDefaults.standard.string(forKey:"grimoire.lastNotebook").flatMap(UUID.init(uuidString:)) ?? books.first { open(id) } else { commit() } }
    func open(_ id:UUID) { pending?.cancel(); let dir = root.appendingPathComponent(id.uuidString + ".grimoire"); let candidates = [dir.appendingPathComponent("journal.json"),dir.appendingPathComponent("manifest.json")] + (((try? FileManager.default.contentsOfDirectory(at:dir.appendingPathComponent("history"),includingPropertiesForKeys:nil)) ?? []).sorted{$0.lastPathComponent > $1.lastPathComponent}); let valid = candidates.compactMap { u -> (Notebook,URL)? in guard let b = try? read(u), b.id == id else { return nil }; return (b,u) }; guard let best = valid.max(by:{$0.0.revision < $1.0.revision}) else { status = "No valid checkpoint; files preserved"; return }; book = best.0; UserDefaults.standard.set(id.uuidString,forKey:"grimoire.lastNotebook"); refresh(); status = best.1.lastPathComponent == "manifest.json" ? "Opened checkpoint" : "Recovered revision \(book.revision)" }
    func journal() { guard ready else { return }; pending?.cancel(); book.revision += 1; do { try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true); try bytes().write(to:folder.appendingPathComponent("journal.json"),options:.atomic); status = "Journal saved · revision \(book.revision)"; pending = Task { try? await Task.sleep(nanoseconds:1_200_000_000); if !Task.isCancelled { commit() } } } catch { status = "Journal failed: \(error.localizedDescription)" } }
    func commit() { pending?.cancel(); do { let fm = FileManager.default; let h = folder.appendingPathComponent("history"); try fm.createDirectory(at:h,withIntermediateDirectories:true); let data = try bytes(); let manifest = folder.appendingPathComponent("manifest.json"); if let old = try? read(manifest), old.revision != book.revision { let dest = h.appendingPathComponent(String(format:"%012d.json",old.revision)); try Data(contentsOf:manifest).write(to:dest,options:.atomic) }; try data.write(to:manifest,options:.atomic); _ = try read(manifest); let j = folder.appendingPathComponent("journal.json"); if fm.fileExists(atPath:j.path) { try fm.removeItem(at:j) }; UserDefaults.standard.set(book.id.uuidString,forKey:"grimoire.lastNotebook"); refresh(); for u in history.dropFirst(12) { try? fm.removeItem(at:u) }; refresh(); status = "Committed revision \(book.revision)" } catch { status = "Save failed: \(error.localizedDescription)" } }
    func title(_ id: UUID) -> String { if id == book.id { return book.name }; let dir = root.appendingPathComponent(id.uuidString + ".grimoire"); return (try? read(dir.appendingPathComponent("journal.json")))?.name ?? (try? read(dir.appendingPathComponent("manifest.json")))?.name ?? String(id.uuidString.prefix(8)) }
    func newBook() { commit(); book = Notebook(); commit() }
    func restore(_ url:URL) { do { var b = try read(url); b.revision = book.revision + 1; book = b; commit(); status = "Restored historical checkpoint" } catch { status = error.localizedDescription } }
    func importBook(_ data:Data) { do { var b = try JSONDecoder().decode(Envelope.self,from:data).decode(); commit(); b.id = UUID(); b.name += " (imported)"; book = b; commit() } catch { status = "Import rejected: \(error.localizedDescription)" } }
}
