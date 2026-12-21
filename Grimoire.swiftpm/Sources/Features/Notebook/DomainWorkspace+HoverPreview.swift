import SwiftUI

/// What hovering still over a quote or an index row shows (E7).
struct HoverPreviewCard: Equatable {
    var windowPoint: CGPoint
    var symbol: String
    var title: String
    var subtitle: String
    var body: String
    var lines: [String] = []
    var hint: String
    /// The layer it describes, so a late-loading passage lands on the right card.
    var layerID: UUID
}

extension DomainWorkspace {
    /// Finds what is under the hovering tip and describes it; nil hides the card.
    func showHoverPreview(_ fraction: SigilPoint?, at windowPoint: CGPoint?, on pageID: UUID) {
        guard let fraction, let windowPoint, !focus, !drawingCommand,
              let target = model.document.pages.first(where: { $0.id == pageID }) else { hoverPreview = nil; return }
        let x = fraction.x * target.width, y = fraction.y * target.height
        for row in LayerTree.rows(target.layers).reversed() where row.layer.kind == .text && row.layer.visible {
            let layer = row.layer
            guard let box = layer.textBox, layer.bookLink != nil || layer.indexText == true else { continue }
            let text = layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let height = max(box.size * 1.45, Double(TextBoxRenderer.height(text, style: box))) + 8
            guard x >= box.x - 4, x <= box.x + box.width + 4, y >= box.y - 4, y <= box.y + height else { continue }
            if let link = layer.bookLink {
                previewQuote(link, layer: layer.id, at: windowPoint)
                return
            }
            if let query = target.indexQuery,
               let line = TextBoxRenderer.line(at: CGFloat(y - box.y), in: text, style: box),
               let index = IndexHover.row(in: text, line: line) {
                let rows = PageIndex.rows(model.document, query, excluding: target.id)
                guard rows.indices.contains(index),
                      let page = model.document.pages.first(where: { $0.id == rows[index].pageID }) else { break }
                let number = (model.document.pages.firstIndex { $0.id == page.id } ?? 0) + 1
                let properties = (page.properties ?? [:]).sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
                hoverPreview = HoverPreviewCard(
                    windowPoint: windowPoint, symbol: "doc.text", title: page.name.isEmpty ? "Page \(number)" : page.name,
                    subtitle: "Page \(number)" + ((page.tags ?? []).isEmpty ? "" : " · " + (page.tags ?? []).map { "#" + $0 }.joined(separator: " ")),
                    body: "", lines: properties.prefix(6).map { "\($0.key): \($0.value)" },
                    hint: "Open it from the index banner’s list", layerID: layer.id)
                return
            }
        }
        hoverPreview = nil
    }

    /// The paragraph around a quote, read from its book off the main thread the first time.
    func previewQuote(_ link: BookLink, layer: UUID, at windowPoint: CGPoint) {
        func card(_ book: ReflowBook?) -> HoverPreviewCard {
            guard let book else {
                return HoverPreviewCard(windowPoint: windowPoint, symbol: "book", title: "Quote", subtitle: "",
                                        body: "Reading the book…", hint: "Open in book from the text box", layerID: layer)
            }
            let start = book.clamped(link.start) ?? link.start
            let chapter = book.chapters.indices.contains(start.chapter) ? book.chapters[start.chapter].title : ""
            let paragraph = book.block(at: start)?.text ?? book.excerpt(from: link.start, to: link.end)
            let page = book.sourcePage(at: start).map { " · p. \($0)" } ?? ""
            return HoverPreviewCard(windowPoint: windowPoint, symbol: "book", title: book.title,
                                    subtitle: chapter + page, body: String(paragraph.prefix(480)) + (paragraph.count > 480 ? "…" : ""),
                                    hint: "Tap the quote, then Open in book", layerID: layer)
        }
        if let book = hoverBook, book.id == link.bookID { hoverPreview = card(book); return }
        hoverPreview = card(nil)
        let library = BookLibrary(notebooks: model.root)
        Task {
            let book = await Task.detached(priority: .userInitiated) { library.load(link.bookID) }.value
            guard let book else {
                if hoverPreview?.layerID == layer { hoverPreview = nil }
                return
            }
            hoverBook = book
            if hoverPreview?.layerID == layer { hoverPreview = card(book) }
        }
    }

    func runAirGesture(_ gesture: AirGesture, at windowPoint: CGPoint, on pageID: UUID) {
        guard !focus, !library, !settingsOpen, !drawingCommand else { return }
        hoverPreview = nil
        switch gesture {
        case .flick(let offset):
            turnPage(from: pageID, by: offset)
            pencilDialText = offset > 0 ? "Next page" : "Previous page"
            let shown = pencilDialText
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if pencilDialText == shown { pencilDialText = nil } }
        case .circle:
            closePanels()
            panelPlacement = .hover(quickMenuCoordinates.local(windowPoint))
            quickActions = true
        }
    }

    /// The preview card beside the tip, kept inside the page area.
    func hoverPreviewOverlay(in size: CGSize) -> some View {
        Group {
            if let card = hoverPreview, let point = quickMenuCoordinates.local(card.windowPoint) {
                let width: CGFloat = 300
                let x = min(max(width / 2 + 8, point.x + width / 2 + 24), max(width / 2 + 8, size.width - width / 2 - 8))
                let y = min(max(90, point.y + 80), max(90, size.height - 120))
                HoverPreviewView(card: card).frame(width: width).position(x: x, y: y)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
    }
}

struct HoverPreviewView: View {
    let card: HoverPreviewCard
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(card.title, systemImage: card.symbol).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(2)
            if !card.subtitle.isEmpty { Text(card.subtitle).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted).lineLimit(2) }
            if !card.body.isEmpty { Text(card.body).manuscriptText(.callout).lineLimit(9) }
            ForEach(card.lines, id: \.self) { Text($0).manuscriptText(.caption).lineLimit(2) }
            Text(card.hint).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
    }
}
