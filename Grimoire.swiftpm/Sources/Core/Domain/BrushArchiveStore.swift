import Foundation

/// Original archives are retained so updated importers can interpret them on demand.
struct BrushArchiveStore {
    let folder: URL
    static var standard: Self {
        Self(folder: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ImportedBrushsets", isDirectory: true))
    }
    static func supported(_ url: URL) -> Bool {
        ["brush", "brushset", "kpp", "bundle"].contains(url.pathExtension.lowercased())
    }
    func archives() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { Self.supported($0) && ((try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    /// A different archive with the same filename is preserved as a separate collection.
    /// Identical files reuse the existing archive. Validate before publication.
    func install(_ source: URL, validate: (URL) throws -> Void) throws -> URL {
        guard Self.supported(source) else { throw CocoaError(.fileReadUnsupportedScheme) }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let stage = folder.appendingPathComponent(".import-" + UUID().uuidString).appendingPathExtension(source.pathExtension)
        defer { try? fm.removeItem(at: stage) }
        try fm.copyItem(at: source, to: stage)
        let base = source.deletingPathExtension().lastPathComponent
        var index = 1
        while true {
            let name = index == 1 ? base : "\(base) (\(index))"
            let target = folder.appendingPathComponent(name).appendingPathExtension(source.pathExtension.lowercased())
            if fm.fileExists(atPath: target.path) {
                if fm.contentsEqual(atPath: stage.path, andPath: target.path) { try validate(target); return target }
                index += 1
            } else {
                try validate(stage)
                try fm.moveItem(at: stage, to: target)
                return target
            }
        }
    }
}
