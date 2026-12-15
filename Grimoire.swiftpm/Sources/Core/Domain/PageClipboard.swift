import Foundation

/// What Copy and Cut put on the clipboard: one or more layers holding only the selected
/// artwork, in the coordinates of the page they came from. Pasting gives every layer and stroke
/// new IDs, so the same clip can be pasted many times, into any page or notebook.
struct PageClip: Codable, Equatable {
    static let pasteboardType = "com.primo.grimoire.clip"
    static let maxBytes = 40_000_000
    /// How far a paste onto its own page is nudged, so the copy is visible beside the original.
    static let nudge = 24.0

    var version = 1
    var layers: [DomainLayer]
    var sourcePageID: UUID?
    var sourceWidth: Double
    var sourceHeight: Double

    var valid: Bool {
        version == 1 && !layers.isEmpty && layers.count <= 64 && sourceWidth.isFinite && sourceHeight.isFinite
            && sourceWidth > 0 && sourceHeight > 0 && layers.allSatisfy { $0.kind != .group || !$0.children.isEmpty }
    }

    func encoded() throws -> Data {
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maxBytes else { throw DomainError.invalid }
        return data
    }

    static func decode(_ data: Data) throws -> PageClip {
        guard data.count <= maxBytes else { throw DomainError.invalid }
        let clip = try JSONDecoder().decode(PageClip.self, from: data)
        guard clip.valid else { throw DomainError.invalid }
        return clip
    }

    /// Adds the clip's layers to `page` above `above` (or on top), as fresh copies. A paste onto
    /// the page it came from, or a repeated paste, is nudged down and right each time.
    /// Returns the new layer IDs, topmost last.
    @discardableResult
    func paste(onto page: inout DomainPage, above: UUID?, repeatCount: Int = 0) -> [UUID] {
        let samePage = sourcePageID == page.id
        let steps = Double((samePage ? 1 : 0) + max(0, repeatCount))
        var added: [DomainLayer] = []
        for layer in layers {
            var copy = layer.cloned()
            if steps > 0 {
                var transform = copy.transform ?? LayerTransform()
                transform.x += Self.nudge * steps
                transform.y += Self.nudge * steps
                copy.transform = transform
            }
            copy.visible = true
            added.append(copy)
        }
        if let above, LayerTree.contains(page.layers, above) {
            var inserted = false
            LayerTree.siblings(&page.layers, above) { siblings, index in
                siblings.insert(contentsOf: added, at: index + 1)
                inserted = true
            }
            if !inserted { page.layers.append(contentsOf: added) }
        } else {
            page.layers.append(contentsOf: added)
        }
        return added.map(\.id)
    }
}

extension PageClip {
    /// A clip of a single new layer, for pasted images and text from other apps.
    static func single(_ layer: DomainLayer, on page: DomainPage) -> PageClip {
        PageClip(layers: [layer], sourcePageID: nil, sourceWidth: page.width, sourceHeight: page.height)
    }

    /// An image from another app, shown at most `fraction` of the page's shorter side and
    /// centred. Image layers draw aspect-fit to the page, so the scale sets its size.
    static func image(_ data: Data, pixelWidth: Double, pixelHeight: Double, on page: DomainPage,
                      fraction: Double = 0.6) -> PageClip? {
        guard pixelWidth > 0, pixelHeight > 0, pixelWidth.isFinite, pixelHeight.isFinite else { return nil }
        var layer = DomainLayer(name: "Pasted image", kind: .image)
        layer.payload = data
        // Aspect-fit fills one page dimension; shrink so the image's longer side is `fraction` of the page.
        let fit = min(page.width / pixelWidth, page.height / pixelHeight)
        let longest = max(pixelWidth, pixelHeight) * fit
        let target = min(page.width, page.height) * min(1, max(0.1, fraction))
        let scale = min(1, max(0.1, target / max(1, longest)))
        if scale < 1 { layer.transform = LayerTransform(x: 0, y: 0, scale: scale, rotation: 0) }
        return single(layer, on: page)
    }

    static func text(_ string: String, on page: DomainPage) -> PageClip? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var layer = DomainLayer(name: "Pasted text", kind: .text)
        layer.payload = Data(String(trimmed.prefix(20_000)).utf8)
        layer.textBox = TextBoxStyle.standard(on: page)
        return single(layer, on: page)
    }
}

extension DomainHistory {
    /// Folds `commands` into the most recent undo step, for a second change that belongs to the
    /// same gesture (an eraser stroke that also clears highlights below the writing).
    mutating func amend(_ commands: [DomainCommand]) throws {
        let revision = document.revision
        let before = canUndo
        try execute(commands)
        // Only a change that made a new step is folded into the one before it.
        guard before, document.revision != revision else { return }
        dropPreviousStep()
    }
}

extension Highlighter {
    /// Erases highlights under an eraser path drawn on another layer. Returns whether anything
    /// was removed. Hidden highlighter layers are left alone.
    @discardableResult
    static func erase(on page: inout DomainPage, path: [LassoPoint], radius: Double) -> Bool {
        guard !path.isEmpty, radius.isFinite, radius > 0 else { return false }
        var changed = false
        for index in page.layers.indices where isHighlighter(page.layers[index]) && page.layers[index].visible {
            guard var artwork = try? VectorInkArtwork.decode(page.layers[index].payload) else { continue }
            let before = artwork
            artwork.erase(path: path, radius: radius)
            guard artwork != before, let data = try? JSONEncoder().encode(artwork) else { continue }
            page.layers[index].payload = data
            changed = true
        }
        return changed
    }
}
