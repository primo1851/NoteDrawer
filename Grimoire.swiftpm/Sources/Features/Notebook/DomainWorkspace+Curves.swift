import SwiftUI

/// A stroke on the page being edited with the Pen (E9): where it lives and how it was drawn.
struct PenEditing: Equatable {
    var pageID: UUID
    var layerID: UUID
    var strokeID: UUID
    var radius: Double
    var rgba: [Double]
    var brushProfile: VectorBrushProfile?
}

// The Pen and Grid tools of precision drawing (E9), split from DomainWorkspace.swift.
extension DomainWorkspace {
    var precisionGridKind: PrecisionGrid.Kind { PrecisionGrid.Kind(rawValue: gridKindName) ?? .square }

    /// The grid for the Grid tool, or for the Pen while Snap is on.
    func precisionGrid(origin: LassoPoint, angle: Double) -> PrecisionGrid? {
        guard precisionTool == .grid || (precisionTool == .pen && precisionSnap) else { return nil }
        let grid = PrecisionGrid(kind: precisionGridKind, spacing: PhysicalLength.points(millimetres: gridMillimetres),
                                 origin: origin, angle: angle, divisions: gridSpokes)
        return grid.valid ? grid : nil
    }

    /// Saves the curve being drawn or edited to its page, in one undo step.
    func commitPen() {
        defer { cancelPen() }
        guard penPath.anchors.count >= 2 else { return }
        let pageID = penEditing?.pageID ?? penPageID ?? page.id
        guard var target = model.document.pages.first(where: { $0.id == pageID }) else { return }
        do {
            if let editing = penEditing {
                guard let stroke = penPath.stroke(radius: editing.radius, rgba: editing.rgba, id: editing.strokeID,
                                                  brushProfile: editing.brushProfile) else { return }
                try target.replaceVectorStroke(stroke, in: editing.layerID)
                model.execute([.replacePage(target)])
                selected = editing.layerID
            } else {
                guard var stroke = penPath.stroke(radius: guidedRadius, rgba: guidedRGBA) else { return }
                stroke.written = VectorInkStroke.stamp()
                let layer = try target.appendGuidedInk([stroke], layerName: "Curves")
                model.execute([.replacePage(target)])
                selected = layer
                rememberColor()
            }
            Haptics.tap()
        } catch {
            model.status = "Could not save the curve. \(error.localizedDescription)"
            statusAlert = true
        }
    }

    func cancelPen() {
        penPath = BezierPath()
        penSelection = nil
        penEditing = nil
        penPicking = false
        penPageID = nil
    }

    /// Opens a stroke on the page as a curve. A freehand stroke becomes a few anchors first.
    func pickStroke(at point: LassoPoint, tolerance: Double, in entry: DomainPage) {
        penPicking = false
        guard let found = entry.vectorStroke(near: point, tolerance: tolerance) else {
            showToast("No stroke there to edit", symbol: "scribble")
            return
        }
        let radius = found.stroke.samples.map(\.radius).reduce(0, +) / Double(max(1, found.stroke.samples.count))
        guard let curve = BezierPath(stroke: found.stroke) ?? BezierPath.simplified(found.stroke, tolerance: max(0.75, min(4, radius * 0.6))) else {
            showToast("This stroke cannot be edited as a curve", symbol: "scribble")
            return
        }
        if !penPath.anchors.isEmpty { commitPen() }
        penPath = curve
        penSelection = nil
        penPageID = entry.id
        penEditing = PenEditing(pageID: entry.id, layerID: found.layer, strokeID: found.stroke.id,
                                radius: radius, rgba: found.stroke.rgba, brushProfile: found.stroke.brushProfile)
        Haptics.selection()
    }

    /// The Pen's surface over a page in precision mode.
    func penLayer(_ entry: DomainPage, scale: Double, grid: PrecisionGrid?, editing: PenEditing?) -> some View {
        BezierPenView(path: $penPath, selection: $penSelection, scale: scale, color: Color(uiColor: guidedColor), // content color
                      lineWidth: (editing?.radius ?? guidedRadius) * 2,
                      snap: { grid?.snap($0) ?? $0 },
                      finishClosed: { penPageID = entry.id; commitPen() },
                      picking: penPicking,
                      pick: { pickStroke(at: $0, tolerance: 12 / scale, in: entry) })
            .onChange(of: penPath.anchors.isEmpty) { _, empty in
                if !empty && penPageID == nil { penPageID = entry.id }
            }
    }

    @ViewBuilder var penControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Button(penPicking ? "Tap a stroke…" : "Edit a stroke") { penPicking.toggle() }
                Button("Figures…", systemImage: "seal") { showingFigures = true }
                    .grimoireTip("Polygons, stars, circles of life, planetary squares and sigils")
                if let i = penSelection, penPath.anchors.indices.contains(i) {
                    Button(penPath.anchors[i].smooth ? "Make corner" : "Make smooth") { penPath.toggleSmooth(i) }
                    Button("Delete point", role: .destructive) {
                        penPath.removeAnchor(i)
                        penSelection = nil
                    }
                }
                if penPath.anchors.count >= 3 {
                    Button(penPath.closed ? "Open" : "Close") { penPath.closed.toggle() }
                }
                Spacer(minLength: 8)
                if !penPath.anchors.isEmpty {
                    Button("Cancel") { cancelPen() }
                    Button(penEditing == nil ? "Add curve" : "Save curve") { commitPen() }
                        .fontWeight(.semibold)
                        .disabled(penPath.anchors.count < 2)
                }
            }
            if let i = penSelection, penPath.anchors.indices.contains(i) {
                HStack(spacing: 8) {
                    Text("Width here")
                    Slider(value: Binding(get: { penPath.anchors[i].width ?? 1 }, set: { value in
                        guard penPath.anchors.indices.contains(i) else { return }
                        penPath.anchors[i].width = abs(value - 1) < 0.02 ? nil : value
                    }), in: 0.1...4)
                    .frame(maxWidth: 220)
                    .accessibilityLabel("Width at this point")
                    Text("\(Int(((penPath.anchors[i].width ?? 1) * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                    if penPath.anchors.contains(where: { $0.width != nil || $0.pressure != nil }) {
                        Button("Even width") {
                            for k in penPath.anchors.indices { penPath.anchors[k].width = nil; penPath.anchors[k].pressure = nil }
                        }
                    }
                }
            }
            Text(penEditing != nil ? "Drag points and handles; tap the curve to add a point. Double-tap a point for smooth or corner."
                 : "Tap to place points, drag to pull out handles. Tap the first point to close. Double-tap a point for smooth or corner.")
                .foregroundStyle(ReleaseAppearance.inkMuted)
        }
        .manuscriptText(.caption)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel)
    }

    /// The grid becomes the page's paper (E10), so it shows outside precision mode and in prints
    /// and exports. Polar paper is centred on the page.
    func useGridAsPaper() {
        let style = GridPaper.style(for: precisionGridKind)
        let spacing = max(4, min(144, PhysicalLength.points(millimetres: gridMillimetres)))
        let previous = (page.paperStyle, page.paperSpacing)
        edit { $0.paperStyle = style; $0.paperSpacing = spacing }
        showToast("Page paper is now \(style.lowercased()) grid", symbol: "grid") {
            edit { $0.paperStyle = previous.0; $0.paperSpacing = previous.1 }
        }
    }

    /// Adds a sacred geometry figure (E11) as curves in the middle of the page, in one undo step.
    /// Numbers and letters become the outlines of their glyphs, drawn finer.
    func addSacredFigure(_ options: SacredOptions, millimetres: Double) {
        var target = page
        let radius = PhysicalLength.points(millimetres: max(10, min(400, millimetres))) / 2
        let drawing = SacredGeometry.drawing(options, center: LassoPoint(x: target.width / 2, y: target.height / 2), radius: radius)
        var strokes = drawing.paths.compactMap { $0.stroke(radius: guidedRadius, rgba: guidedRGBA) }
        let fine = max(0.2, guidedRadius * 0.45)
        strokes += drawing.labels.flatMap { GlyphOutlines.paths($0) }.compactMap { $0.stroke(radius: fine, rgba: guidedRGBA) }
        guard !strokes.isEmpty else { return }
        let written = VectorInkStroke.stamp()
        for i in strokes.indices { strokes[i].written = written }
        do {
            let layer = try target.appendGuidedInk(strokes, layerName: "Figures")
            model.execute([.replacePage(target)])
            selected = layer
            rememberColor()
            Haptics.tap()
            showToast("\(options.figure.rawValue) added. Move or resize it with the lasso.", symbol: "seal")
        } catch {
            model.status = "Could not add the figure. \(error.localizedDescription)"
            statusAlert = true
        }
    }

    @ViewBuilder var gridControls: some View {
        HStack(spacing: 12) {
            Picker("Grid", selection: $gridKindName) {
                ForEach(PrecisionGrid.Kind.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)
            Stepper("\(gridMillimetres, specifier: "%g") mm", value: $gridMillimetres, in: 1...50, step: 0.5)
                .fixedSize()
            if precisionGridKind == .polar {
                Stepper("\(gridSpokes) spokes", value: $gridSpokes, in: 3...36).fixedSize()
            }
            Spacer(minLength: 8)
            Button("Figures…", systemImage: "seal") { showingFigures = true }
            Button("Use as paper") { useGridAsPaper() }
                .grimoireTip("Draw this grid on the page itself, so it prints and exports")
        }
        .manuscriptText(.caption)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel)
    }
}
