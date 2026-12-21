import SwiftUI

// Shortcut strokes and sigils (E7): in command mode one Pencil stroke runs a command.
extension DomainWorkspace {
    var sigilLibrary: SigilLibrary { SigilLibrary(notebooks: model.root) }

    /// Reads a stroke drawn in command mode, given as fractions of the page, and runs what it means.
    func runCommandStroke(_ fractions: [SigilPoint], on pageID: UUID) {
        guard let target = model.document.pages.first(where: { $0.id == pageID }) else { return }
        let points = fractions.map { SigilPoint($0.x * target.width, $0.y * target.height) }
        let sigils = sigilLibrary.load()
        guard let found = StrokeMatcher.match(points, sigils: sigils) else {
            showToast("Not recognized. Draw it again, or tap with a finger to stop.", symbol: "questionmark.circle")
            return
        }
        drawingCommand = false
        Haptics.tap()
        switch found.match {
        case .builtIn(let kind): runShortcutStroke(kind, points: points, on: target)
        case .sigil(let id): if let sigil = sigils.first(where: { $0.id == id }) { runSigil(sigil) }
        }
    }

    func runShortcutStroke(_ kind: ShortcutStroke, points: [SigilPoint], on target: DomainPage) {
        let place = StrokeMatcher.bounds(points)
        switch kind {
        case .box:
            if let id = addStrokeText("☐ ", at: place, on: target, size: 17) {
                editingTextBox = TextBoxEditTarget(pageID: target.id, layerID: id)
            }
        case .arrow:
            connectionsCategory = "Links"
            connected = true
        case .circle:
            // The loop is drawn on the page; the selection is in the current layer's coordinates.
            let drawn = points.map { LassoPoint(x: $0.x, y: $0.y) }
            let local = currentLayer.map { target.layerPoints(drawn, for: $0.id) } ?? drawn
            guard let region = LassoRegion(local) else { return }
            closePanels()
            panelPlacement = .toolbarLeft
            transforming = true
            lassoMode = true
            captureLasso(region)
        case .crescent:
            let now = Date()
            let phase = MoonPhase.name(at: now)
            let glyph = MoonPhase.fraction(at: now) < 0.5 ? "☽" : "☾"
            _ = addStrokeText("\(glyph) \(phase)", at: place, on: target, size: 17)
            showToast("Today's moon added", symbol: PageCardView.moonSymbol(phase))
        case .line:
            let created = model.document.newPage(following: target, layers: writingLayersForNewPage())
            var section = created.page
            section.heading = 2
            section.name = "New section"
            if let nib = created.setupNib { writingLayers[section.id] = nib }
            model.execute([.insertPage(section, after: target.id), .selectPage(section.id)])
            showToast("New section", symbol: "list.bullet.indent")
        case .zigzag:
            model.undo()
        }
    }

    /// A text box where the symbol was drawn; returns its layer id.
    @discardableResult
    func addStrokeText(_ text: String, at place: (minX: Double, minY: Double, maxX: Double, maxY: Double)?, on target: DomainPage, size: Double) -> UUID? {
        guard var updated = model.document.pages.first(where: { $0.id == target.id }) else { return nil }
        var box = TextBoxStyle.standard(on: updated)
        box.size = size
        if let place {
            box.x = min(max(8, place.minX), max(8, updated.width - 120))
            box.y = min(max(8, place.minY), max(8, updated.height - 40))
            box.width = max(120, min(360, updated.width - box.x - 24))
        }
        var layer = DomainLayer(name: "Text", kind: .text, payload: Data(text.utf8))
        layer.textBox = box
        updated.layers.append(layer)
        model.execute([.replacePage(updated)])
        return layer.id
    }

    func runSigil(_ sigil: Sigil) {
        switch sigil.action {
        case .template(let id):
            guard let template = templateLibrary.load().first(where: { $0.id == id }) ?? StarterTemplates.all.first(where: { $0.id == id }) else {
                showToast("“\(sigil.name)”: its template is no longer saved", symbol: "exclamationmark.triangle"); return
            }
            insertTemplatePage(template, values: template.prefill(from: page))
        case .page(let address):
            guard followPage(address) else { showToast("“\(sigil.name)”: that page is unavailable", symbol: "exclamationmark.triangle"); return }
        case .shortcut(let name):
            guard let shortcut = PencilShortcut(rawValue: name), shortcut != .command else { return }
            runShortcut(shortcut)
        }
        showToast(sigil.name, symbol: "sparkle")
    }

    /// Shown while command mode waits for a stroke.
    var commandBanner: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "scribble.variable").foregroundStyle(ReleaseAppearance.accent)
                Text("Draw a command").manuscriptText(.headline)
                Spacer(minLength: 8)
                Button("Sigils…") { drawingCommand = false; editingSigils = true }.manuscriptText(.callout)
                Button("Cancel") { drawingCommand = false }.manuscriptText(.callout).fontWeight(.semibold)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ShortcutStroke.allCases) { kind in
                        Label("\(kind.shape.prefix(1).uppercased() + kind.shape.dropFirst()) · \(kind.title)", systemImage: kind.symbol)
                            .manuscriptText(.caption)
                            .padding(.horizontal, ReleaseAppearance.Spacing.control).padding(.vertical, ReleaseAppearance.Spacing.small)
                            .background(ReleaseAppearance.tile, in: Capsule())
                    }
                }
            }
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .frame(maxWidth: 560)
        .modifier(WorkspacePanelStyle(radius: ReleaseAppearance.Radius.card))
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.top, ReleaseAppearance.Spacing.control)
    }

    /// Saved templates, then starter ones not saved over.
    var sigilTemplates: [PageTemplate] {
        let saved = templateLibrary.load()
        return saved + StarterTemplates.all.filter { starter in !saved.contains(where: { $0.id == starter.id }) }
    }

    /// Pages of this notebook a sigil can open, index pages first.
    var sigilPageChoices: [SigilPageChoice] {
        let pages = model.document.pages
        let ordered = pages.filter { $0.indexQuery != nil } + pages.filter { $0.indexQuery == nil }
        return ordered.map { p in
            let number = (pages.firstIndex { $0.id == p.id } ?? 0) + 1
            return SigilPageChoice(address: PageAddress(notebookID: model.document.id, pageID: p.id),
                                   title: (p.indexQuery != nil ? "Index · " : "") + "\(number). " + (p.name.isEmpty ? "Page" : p.name))
        }
    }
}
