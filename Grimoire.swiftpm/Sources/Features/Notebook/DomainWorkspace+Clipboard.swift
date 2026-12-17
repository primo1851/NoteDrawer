import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Copy, paste, windows and drag and drop, split from DomainWorkspace.swift.
extension DomainWorkspace {
    // MARK: Copy, cut, paste, duplicate and delete (E1)

    /// The current lasso selection with any unapplied movement already applied, so what is
    /// copied or removed is what the outline shows.
    func liveSelection() throws -> (layer: DomainLayer, artwork: LassoArtwork, region: LassoRegion) {
        guard !pixelMode, let region = lassoRegion, let original = lassoOriginal, let layer = currentLayer, layer == original else {
            throw LassoArtwork.Failure.empty
        }
        guard lassoTransform != LassoTransform() else { return (layer, try LassoArtwork(layer: layer, region: region), region) }
        let moved = try LassoArtwork(layer: layer, region: region).transformed(lassoTransform, region: region)
        var next = layer
        next.payload = moved
        let center = region.center
        guard let outline = LassoRegion(region.points.map { lassoTransform.point($0, around: center) }) else {
            throw LassoArtwork.Failure.invalid
        }
        return (next, try LassoArtwork(layer: next, region: outline), outline)
    }

    var canEditSelection: Bool { lassoRegion != nil && !pixelMode && lassoOriginal != nil }

    /// What Copy takes: the lasso selection, or the whole current layer when nothing is lassoed.
    func clipForCopy() throws -> (clip: PageClip, bounds: VectorBounds?) {
        if canEditSelection {
            let selection = try liveSelection()
            var layer = selection.layer
            layer.payload = try selection.artwork.payload(keepingSelection: true)
            layer.name = selection.layer.name + " selection"
            return (PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height),
                    selection.region.bounds)
        }
        guard lassoRegion == nil, let layer = currentLayer, layer.payload != nil || !layer.children.isEmpty else {
            throw LassoArtwork.Failure.empty
        }
        return (PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height), nil)
    }

    func copySelection(cut: Bool = false) {
        do {
            let (clip, bounds) = try clipForCopy()
            var item: [String: Any] = [PageClip.pasteboardType: try clip.encoded()]
            if let png = clipPreviewPNG(clip, bounds: bounds) { item[UTType.png.identifier] = png }
            let whole = !canEditSelection
            UIPasteboard.general.setItems([item])
            lastPaste = nil
            if cut {
                if whole, let id = currentLayer?.id { deleteLayer(id) } else { deleteSelection(announce: false) }
                showToast("Cut", symbol: "scissors", undo: { model.undo() })
            } else {
                showToast(whole ? "Layer copied" : "Selection copied", symbol: "doc.on.doc")
            }
            Haptics.tap()
        } catch {
            if pixelMode { lassoMessage = "Copy works with ordinary selection. Turn off Pixel selection." }
            showToast("Nothing selected to copy", symbol: "exclamationmark.triangle")
        }
    }

    /// The clip as a picture, for pasting into other apps: only its artwork, cropped to the selection.
    func clipPreviewPNG(_ clip: PageClip, bounds: VectorBounds?) -> Data? {
        var sheet = page
        sheet.layers = clip.layers
        sheet.attachments = nil
        guard let full = ProofExport.png(sheet, includePaper: false) else { return nil }
        guard let bounds, let image = UIImage(data: full)?.cgImage, page.width > 0, page.height > 0 else { return full }
        let sx = Double(image.width) / page.width, sy = Double(image.height) / page.height, margin = 12.0
        let rect = CGRect(x: (bounds.minX - margin) * sx, y: (bounds.minY - margin) * sy,
                          width: (bounds.maxX - bounds.minX + margin * 2) * sx,
                          height: (bounds.maxY - bounds.minY + margin * 2) * sy)
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height)).integral
        guard rect.width >= 1, rect.height >= 1, let cropped = image.cropping(to: rect) else { return full }
        return UIImage(cgImage: cropped).pngData() ?? full
    }

    func pasteClip() {
        let board = UIPasteboard.general
        var clip: PageClip?
        if let data = board.data(forPasteboardType: PageClip.pasteboardType) {
            clip = try? PageClip.decode(data)
        }
        if clip == nil, let image = board.image, let data = Self.pastedImageData(image) {
            clip = PageClip.image(data, pixelWidth: Double(image.size.width * image.scale),
                                  pixelHeight: Double(image.size.height * image.scale), on: page)
        }
        if clip == nil, let text = board.string { clip = PageClip.text(text, on: page) }
        guard let clip else {
            showToast("Nothing to paste", symbol: "doc.on.clipboard")
            return
        }
        let repeats: Int
        if let last = lastPaste, last.changeCount == board.changeCount, last.pageID == page.id {
            repeats = last.count + 1
        } else {
            repeats = 0
        }
        lastPaste = PasteRecord(changeCount: board.changeCount, pageID: page.id, count: repeats)
        if lassoRegion != nil { clearLasso() }
        var next = page
        let ids = clip.paste(onto: &next, above: currentLayer?.id, repeatCount: repeats)
        guard !ids.isEmpty else { return }
        model.execute([.replacePage(next)])
        if let top = ids.last { selected = top }
        Haptics.tap()
        showToast("Pasted", symbol: "doc.on.clipboard", undo: { model.undo() })
    }

    /// Photos from other apps, at most 2048 pixels on the long side: PNG when see-through, else JPEG.
    static func pastedImageData(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height) * image.scale
        guard longest > 0 else { return nil }
        let factor = min(1, 2048 / longest)
        let size = CGSize(width: max(1, (image.size.width * image.scale * factor).rounded()),
                          height: max(1, (image.size.height * image.scale * factor).rounded()))
        let opaqueKinds: [CGImageAlphaInfo] = [.none, .noneSkipFirst, .noneSkipLast]
        let alpha = image.cgImage.map { !opaqueKinds.contains($0.alphaInfo) } ?? true
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = !alpha
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        if alpha {
            return renderer.pngData { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }
        return renderer.jpegData(withCompressionQuality: 0.88) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    // MARK: Windows and drag and drop (E3)

    func openNotebookWindow(_ id: UUID) {
        _ = model.save()
        openWindow(value: id)
    }

    /// A layer dragged from the Layers panel: its ID for reordering here, and the layer as a
    /// clip for dropping onto a page in another window or notebook.
    func layerDragProvider(_ layer: DomainLayer) -> NSItemProvider {
        let clip = PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height)
        let provider = NotebookDrag.provider(clip: clip, name: layer.name, preview: nil)
        provider.registerObject(layer.id.uuidString as NSString, visibility: .ownProcess)
        return provider
    }

    /// A page, layers, a picture or text dropped onto the page.
    /// `point` is where the drop landed, in window coordinates.
    func receiveDrop(_ payload: NotebookDrag.Payload, at point: CGPoint? = nil) {
        switch payload {
        case let .quote(quote):
            // Single pages only: in continuous and spread layouts it goes below the writing.
            let single = !continuous && !spreadMode && !writingMode
            let onPage: CGPoint? = single ? point.flatMap { readingPosition.surface?.pagePoint(fromWindow: $0) } : nil
            placeQuote(quote, at: onPage)
        case let .page(dropped):
            // A page from another notebook or window arrives as a copy after this page.
            guard !model.document.pages.contains(where: { $0.id == dropped.id }) else {
                showToast("That page is already in this notebook", symbol: "doc.on.doc"); return
            }
            var copy = dropped.duplicated()
            copy.name = dropped.name
            copy.heading = nil
            copy.sectionID = model.document.sections?.contains(where: { $0.id == dropped.sectionID }) == true ? dropped.sectionID : nil
            copy.links = nil
            copy.objectLinks = nil
            model.execute([.insertPage(copy, after: page.id)])
            selectPage(copy.id)
            showToast("Page added", symbol: "doc.badge.plus", undo: { model.undo() })
        case let .clip(clip):
            insertClip(clip, toast: "Dropped")
        case let .image(data):
            guard let image = UIImage(data: data), let png = Self.pastedImageData(image) else { return }
            if let clip = PageClip.image(png, pixelWidth: Double(image.size.width * image.scale),
                                         pixelHeight: Double(image.size.height * image.scale), on: page) {
                insertClip(clip, toast: "Image added")
            }
        case let .text(text):
            if let clip = PageClip.text(text, on: page) { insertClip(clip, toast: "Text added") }
        }
    }

    func insertClip(_ clip: PageClip, toast: String) {
        if lassoRegion != nil { clearLasso() }
        var next = page
        let ids = clip.paste(onto: &next, above: currentLayer?.id)
        guard !ids.isEmpty else { return }
        model.execute([.replacePage(next)])
        if let top = ids.last { selected = top }
        Haptics.tap()
        showToast(toast, symbol: "square.and.arrow.down", undo: { model.undo() })
    }

    /// A contents page at the front of the notebook, listing pages marked as chapters and sections.
    func insertContentsPage() {
        guard let first = model.document.pages.first else { return }
        let contents = NotebookContents.page(for: model.document)
        model.execute([.insertPage(contents, after: first.id)])
        model.execute([.movePage(contents.id, -1)])
        selectPage(contents.id)
        showToast("Contents page added", symbol: "list.bullet.indent", undo: { model.undo(); model.undo() })
    }

    func duplicateSelection() {
        do {
            let (clip, _) = try clipForCopy()
            clearLasso()
            var next = page
            let ids = clip.paste(onto: &next, above: currentLayer?.id)
            guard !ids.isEmpty else { return }
            model.execute([.replacePage(next)])
            if let top = ids.last { selected = top }
            Haptics.tap()
            showToast("Duplicated", symbol: "plus.square.on.square", undo: { model.undo() })
        } catch {
            lassoMessage = error.localizedDescription
        }
    }

    func deleteSelection(announce: Bool = true) {
        do {
            let selection = try liveSelection()
            let remainder = try selection.artwork.payload(keepingSelection: false)
            updateLayer(selection.layer.id) { $0.payload = remainder.isEmpty ? nil : remainder }
            clearLasso()
            lassoMessage = "Deleted. Draw another loop or tap Done."
            if announce {
                Haptics.tap()
                showToast("Selection deleted", symbol: "trash", undo: { model.undo() })
            }
        } catch {
            lassoMessage = error.localizedDescription
        }
    }

}
