import Foundation

/// File names for exports (GRI-1002): the notebook title plus what was exported,
/// so a page PNG, a page range PDF and the whole notebook never share a name.
/// The system adds the extension from the content type.
enum ExportNaming {
    /// The toast after an export, naming the folder as the Files app shows it.
    static func exportedMessage(to file: URL?) -> String {
        guard let file else { return "Exported" }
        let folder = file.deletingLastPathComponent()
        let name: String
        switch folder.lastPathComponent {
        case "com~apple~CloudDocs": name = "iCloud Drive"
        case "File Provider Storage": name = "On My iPad"
        case "Documents" where folder.path.contains("/Containers/Data/Application/"): name = "Grimoire"
        case "", "/": return "Exported"
        case let other: name = other
        }
        return "Exported to \(name)"
    }

    enum Scope: Equatable {
        case notebook
        case pages(ClosedRange<Int>)
        case page(Int, variant: String?)
    }

    static let fallback = "Grimoire notebook"
    static let maximumLength = 120

    static func filename(title: String, scope: Scope) -> String {
        let base = clean(title)
        let suffix: String
        switch scope {
        case .notebook:
            suffix = ""
        case .pages(let range):
            suffix = range.lowerBound == range.upperBound
                ? " – page \(range.lowerBound)" : " – pages \(range.lowerBound)–\(range.upperBound)"
        case .page(let number, let variant):
            suffix = " – page \(number)" + (variant.map { " " + clean($0) } ?? "")
        }
        // Shorten the title, never the part that says what the file holds.
        let room = max(1, maximumLength - suffix.count)
        let trimmed = base.count > room
            ? String(base.prefix(room)).trimmingCharacters(in: .whitespaces) : base
        return trimmed + suffix
    }

    /// Removes characters that Files or other file systems reject or misread.
    static func clean(_ text: String) -> String {
        var result = ""
        var lastWasSpace = false
        for scalar in text.unicodeScalars {
            let character: Character
            if "/\\:".unicodeScalars.contains(scalar) {
                character = "-"
            } else if CharacterSet.controlCharacters.contains(scalar) || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                character = " "
            } else if "*?\"<>|".unicodeScalars.contains(scalar) {
                continue
            } else {
                character = Character(scalar)
            }
            if character == " " {
                if lastWasSpace { continue }
                lastWasSpace = true
            } else {
                lastWasSpace = false
            }
            result.append(character)
        }
        // A leading dot hides the file; trailing dots and spaces are dropped by some systems.
        var trimmed = result.trimmingCharacters(in: .whitespaces)
        while trimmed.hasPrefix(".") { trimmed.removeFirst() }
        while trimmed.hasSuffix(".") || trimmed.hasSuffix(" ") { trimmed.removeLast() }
        trimmed = trimmed.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
