import SwiftUI
import UIKit
import Combine

/// Only the overlay observes contact. A stroke never resizes the page or rebuilds the canvas.
struct WritingToolVisibility: ViewModifier {
    let contact: PassthroughSubject<Bool, Never>
    let enabled: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var lift: UUID?
    @State private var hidden = false

    func body(content: Content) -> some View {
        content
            .opacity(enabled && hidden ? 0 : 1)
            .allowsHitTesting(!enabled || !hidden)
            .accessibilityHidden(enabled && hidden)
            .onReceive(contact) { active in
                guard enabled else { return }
                // Even a tap can begin and end before SwiftUI renders a frame.
                lift = active ? nil : UUID()
                hidden = true
            }
            .onChange(of: enabled) { _, _ in hidden = false; lift = nil }
            .onChange(of: scenePhase) { _, phase in
                // An interrupted Pencil touch may not send a lift.
                if phase != .active { hidden = false; lift = nil }
            }
            .task(id: lift) {
                guard let current = lift else { return }
                try? await Task.sleep(for: .milliseconds(750))
                if !Task.isCancelled && lift == current { hidden = false }
            }
    }
}

/// The floating tool island (E7): the drawing tools and recent inks in a small bar that can be
/// dragged anywhere over the page. Against the left or right edge it stands upright.
extension DomainWorkspace {
    // Reading replaces the notebook header, so a docked pen needs a temporary home.
    var floatsOnPage: Bool { floatingTools || (readingBookID != nil && notesOpen) }

    static let islandEdge = 0.12

    var islandVertical: Bool { islandX < Self.islandEdge || islandX > 1 - Self.islandEdge }

    /// The two most recent inks other than the current one, shown beside it.
    var islandInks: [String] {
        let current = currentHex()
        return Array(colorHistory.split(separator: ",").map(String.init).filter { $0 != current }.prefix(2))
    }

    var canAdjustPen: Bool {
        !eraseInk && !smudgeInk && !highlighting && !transforming &&
            currentLayer?.kind == .vectorInk && currentLayer?.brushDefinition == nil
    }

    var quickAdjustmentTitle: String? {
        guard !transforming, !pickingColor, let layer = currentLayer else { return nil }
        if canAdjustPen { return "Pen adjustments" }
        if highlighting { return "Highlighter size" }
        // Write mode uses a fixed or imported eraser. Its size is not the Draw eraser draft.
        if eraseInk { return toolMode == .draw ? "Eraser size" : nil }
        if smudgeInk { return "Smudge size" }
        return layer.kind == .raster && (toolMode == .draw || layer.isWritingBrushLayer) ? "Brush size" : nil
    }

    private func toggleQuickAdjustment() {
        let opening = !showingQuickPen
        closePanels()
        quickPenOwner = active
        showingQuickPen = opening
    }

    @ViewBuilder var quickAdjustmentButton: some View {
        if let title = quickAdjustmentTitle {
            let value = toolSize.formatted(.number.precision(.fractionLength(0...2))) + " pt"
            tool("slider.horizontal.3", title, active: showingQuickPen, action: toggleQuickAdjustment)
                .accessibilityValue(value)
        }
    }

    @ViewBuilder var quickAdjustmentPopover: some View {
        if canAdjustPen {
            quickPenPopover
        } else if let title = quickAdjustmentTitle, let owner = quickPenOwner {
            DrawingSizeControls(title: title, size: toolSize, fraction: sizeFraction,
                                commit: {
                                    guard owner == active, quickAdjustmentTitle == title,
                                          !eraseInk, !smudgeInk, currentLayer?.brushSize != sizeDraft else { return }
                                    updateLayer(owner) {
                                        $0.brushSize = sizeDraft
                                        if highlighting { $0.vectorBrushProfile?.size = sizeDraft }
                                    }
                                }, dismiss: { showingQuickPen = false })
                .presentationCompactAdaptation(.popover)
        }
    }

    var quickPenPopover: some View {
        let owner = quickPenOwner
        let original = currentLayer?.vectorBrushProfile ?? VectorBrushProfile(
            name: "Pen", size: sizeDraft, opacity: opacityDraft, pressureGamma: 1, response: 1, pressureEnabled: true)
        return WritingQuickControls(profile: original, ink: inkColor, width: $sizeDraft, opacity: $opacityDraft,
            commit: { commitQuickPen(owner) },
            details: {
                penMenuFollows = true
                showingQuickPen = false
            }, dismiss: { showingQuickPen = false })
            .presentationCompactAdaptation(.popover)
            // A popover asked for while this one is still closing never shows, so wait until it is gone.
            .onDisappear { DispatchQueue.main.async { openFollowingPenMenu(owner) } }
    }

    private func openFollowingPenMenu(_ owner: UUID?) {
        guard penMenuFollows else { return }
        penMenuFollows = false
        guard active == owner else { return }
        parallelDraft = ParallelSettings(angle: parallelAngle, followsRoll: parallelFollowsRoll,
            relative: UserDefaults.standard.bool(forKey: "grimoire.parallel.relative"),
            streaky: UserDefaults.standard.bool(forKey: "grimoire.parallel.streaky"),
            direction: UserDefaults.standard.bool(forKey: ParallelSettings.directionKey)).forPen(currentLayer?.vectorBrushProfile)
        showPenPresets = true
    }

    func commitQuickPen(_ owner: UUID?) {
        guard canAdjustPen, let owner, active == owner, let layer = currentLayer else { return }
        let changed = abs((layer.brushSize ?? sizeDraft) - sizeDraft) > 0.001 ||
            abs((layer.vectorBrushProfile?.opacity ?? 1) - opacityDraft) > 0.001
        guard changed else { return }
        let profile = layer.vectorBrushProfile ?? VectorBrushProfile(name: "Pen", size: sizeDraft,
            opacity: opacityDraft, pressureGamma: 1, response: 1, pressureEnabled: true)
        let next = WritingToolAdjustment.profile(profile, width: sizeDraft, opacity: opacityDraft)
        updateLayer(owner) {
            $0.brushSize = next.size
            $0.vectorBrushProfile = next
        }
    }

    @ViewBuilder private func standardIslandTools(_ layout: DrawingPaletteLayout) -> some View {
        if layout.slots >= 2 { inkingTool(labeled: false) }
        if layout.showsHighlighter { highlighterTool }
        if layout.slots >= 3 { eraserTool }
        if layout.showsLasso { lassoTool }
        if layout.showsSize { quickAdjustmentButton }
        if layout.showsGuides { guidesButton(labeled: false) }
        if layout.showsCapture { tool("square.and.pencil", "Capture", action: startCapture) }
        if layout.showsLayers { paletteLayersButton }
        if layout.slots >= 4 { colorsTool }
        ForEach(Array(islandInks.prefix(layout.recentCount)), id: \.self) { hex in
            Button { inkColor = swatchColor(hex: hex); Haptics.tap() } label: {
                Circle().fill(swatchColor(hex: hex))
                    .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1))
                    .frame(width: 22, height: 22)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Recent ink #\(hex)")
        }
    }

    @ViewBuilder private func favoriteTools(_ capacity: FavoritePenLayout) -> some View {
        if capacity.slots >= 2 { inkingTool(labeled: false) }
        let quick = quickAdjustmentTitle != nil && capacity.slots >= 6
        ForEach(Array(islandFavorites.prefix(max(0, capacity.favoriteCount - (quick ? 1 : 0))))) { preset in
            favoriteButton(preset)
        }
        if quick { quickAdjustmentButton }
        if capacity.slots >= 3 { eraserTool }
        if capacity.slots >= 4 { colorsTool }
    }

    private func chooseFavorite(_ preset: WritingPreset) {
        endHighlighter()
        closePanels()
        applyWritingPreset(preset)
        if activeWritingPresetID == preset.id { Haptics.selection() }
    }

    func matchesWritingPreset(_ preset: WritingPreset) -> Bool {
        guard preset.id == activeWritingPresetID, toolMode == .write, preset.valid,
              !eraseInk, !smudgeInk, !transforming, !highlighting,
              abs(sizeDraft - preset.width) < 0.001, abs(opacityDraft - preset.opacity) < 0.001 else { return false }
        return currentHex() == ColorHex.string(red: preset.color[0], green: preset.color[1], blue: preset.color[2])
    }

    private func favoriteButton(_ preset: WritingPreset) -> some View {
        let selected = matchesWritingPreset(preset)
        let ink = Color(red: preset.color[0], green: preset.color[1], blue: preset.color[2]) // content color
        let symbol = preset.brushID != nil ? "paintbrush.pointed" :
            (preset.penProfile?.pen == .parallel ? "highlighter" : "pencil.tip")
        let width = preset.width.formatted(.number.precision(.fractionLength(0...2)))
        return Button { chooseFavorite(preset) } label: {
            VStack(spacing: 3) {
                HStack(spacing: 2) {
                    Image(systemName: symbol).font(.grimoireSymbol(size: 15, weight: selected ? .bold : .regular))
                    Text(String(preset.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased())
                        .manuscriptText(.caption).fontWeight(.semibold)
                        .lineLimit(1)
                }
                .frame(width: 38, height: 20)
                .foregroundStyle(selected ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                Capsule()
                    .fill(ink.opacity(preset.opacity))
                    .overlay(Capsule().strokeBorder(ReleaseAppearance.border, lineWidth: 0.5))
                    .frame(width: 24, height: CGFloat(min(7, max(2, preset.width))))
                    .frame(height: 7)
            }
            .frame(width: 44, height: 44)
            .background(selected ? ReleaseAppearance.selection : Color.clear,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .grimoireTip(preset.name, detail: "Width " + width + " points")
        .accessibilityLabel(preset.name)
        .accessibilityValue("Width " + width + " points, opacity " + preset.opacity.formatted(.percent))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var showsToolIsland: Bool {
        !focus && floatsOnPage && !precisionMode && !islandHidden
    }

    /// Use the settled position for collision checks so controls stay still during a drag.
    func islandFrame(in size: CGSize, drag: CGSize = .zero) -> CGRect {
        let x = islandCenter(islandX * size.width + drag.width, length: size.width, extent: islandSize.width)
        let y = islandCenter(islandY * size.height + drag.height, length: size.height, extent: islandSize.height)
        return CGRect(x: x - islandSize.width / 2, y: y - islandSize.height / 2,
                      width: islandSize.width, height: islandSize.height)
    }

    func toolIsland(in size: CGSize) -> some View {
        let frame = islandFrame(in: size, drag: islandDrag)
        let capacity = FavoritePenLayout(size: size, preferVertical: islandVertical)
        let favorites = favoritePensOnly && toolMode == .write && !calmMode
        let palette = DrawingPaletteLayout(size: size, preferVertical: islandVertical,
                                           adjustable: quickAdjustmentTitle != nil,
                                           guidesPinned: guidesPinned, calm: calmMode)
        let vertical = favorites ? capacity.vertical : palette.vertical
        let gap = DrawingPaletteLayout.gap
        let layout = vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
        return layout {
            islandHandle(in: size)
            if !islandCollapsed {
                if favorites {
                    favoriteTools(capacity)
                } else {
                    standardIslandTools(palette)
                }
            }
        }
        .padding(DrawingPaletteLayout.padding)
        .modifier(WorkspacePanelStyle(radius: ReleaseAppearance.Radius.sheet))
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { islandSize = $0 }
        // Before .position: after it this view is as large as the page, and the popover opens squeezed above that.
        .popover(isPresented: $showingQuickPen, arrowEdge: penPopoverEdge) { quickAdjustmentPopover }
        .position(x: frame.midX, y: frame.midY)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: vertical)
        .onChange(of: writingPresetsData, initial: true) { _, data in
            islandFavorites = FavoritePenLayout.pinned(in: WritingPresetCollection.read(data).presets)
        }
        .contextMenu {
            Button(islandCollapsed ? "Expand tools" : "Collapse tools",
                   systemImage: islandCollapsed ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
                   action: toggleIslandSize)
            if let title = quickAdjustmentTitle {
                Button(title, systemImage: "slider.horizontal.3", action: toggleQuickAdjustment)
            }
            Button(layers ? "Close layers" : "Show layers", systemImage: "square.stack", action: toggleLayers)
            Toggle("Hide tools while writing", isOn: $hideToolsWhileWriting)
            if !calmMode {
                Toggle("Favorites palette in Write", isOn: $favoritePensOnly)
                Menu("Favorite pens", systemImage: "star") {
                    ForEach(islandFavorites) { preset in
                        Button(preset.name) { chooseFavorite(preset) }
                    }
                    Button("Manage presets", systemImage: "slider.horizontal.3") {
                        endHighlighter()
                        setToolMode(.write)
                        openWritingPresetEditor()
                    }
                }
            }
            if (favorites || !palette.showsGuides) && guidesPinned && !calmMode {
                Button("Toggle guides", systemImage: "ruler", action: toggleGuides)
            }
            if (favorites || !palette.showsHighlighter) && !calmMode {
                Button("Highlighter", systemImage: "highlighter") {
                    if highlighting { endHighlighter() } else { startHighlighter() }
                }
            }
            if (favorites || !palette.showsLasso) && !calmMode {
                Button("Lasso", systemImage: "lasso") { endHighlighter(); toggleSelection(lasso: true) }
            }
            if favorites || !palette.showsCapture { Button("Capture", systemImage: "square.and.pencil", action: startCapture) }
            if !layoutLocked {
                islandDestinations
                if readingBookID == nil {
                    Button("Put tools in the top bar", systemImage: "menubar.rectangle") { floatingTools = false }
                }
            }
            Button(layoutLocked ? "Unlock the layout" : "Lock the layout", systemImage: layoutLocked ? "lock.open" : "lock") {
                layoutLocked.toggle()
            }
        }
        .onChange(of: active) { _, _ in showingQuickPen = false }
        .onChange(of: quickAdjustmentTitle) { _, _ in showingQuickPen = false }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
    }

    @ViewBuilder var islandDestinations: some View {
        Button("Move to the top", systemImage: "arrow.up.to.line") { islandX = 0.5; islandY = 0.07 }
        Button("Move to the bottom", systemImage: "arrow.down.to.line") { islandX = 0.5; islandY = 0.93 }
        Button("Move to the left edge", systemImage: "arrow.left.to.line") { islandX = 0.04; islandY = 0.5 }
        Button("Move to the right edge", systemImage: "arrow.right.to.line") { islandX = 0.96; islandY = 0.5 }
    }

    // A location saved on a wide page must still leave the handle reachable in split view.
    private func islandCenter(_ desired: CGFloat, length: CGFloat, extent: CGFloat) -> CGFloat {
        let inset = min(length / 2, extent / 2 + 4)
        return min(length - inset, max(inset, desired))
    }

    private func toggleIslandSize() {
        if !islandCollapsed { closeFloatingPanels() }
        islandCollapsed.toggle()
        Haptics.selection()
    }

    private func islandHandle(in size: CGSize) -> some View {
        let title = islandCollapsed ? "Expand tools" : "Collapse tools"
        let detail = layoutLocked ? "Tool position locked." : "Drag to move. Double-tap to return to the bottom."
        return Image(systemName: islandCollapsed ? "pencil.tip" : (layoutLocked ? "lock.fill" : "line.3.horizontal"))
            .rotationEffect(islandCollapsed || islandVertical || layoutLocked ? .zero : .degrees(90))
            .font(.grimoireSymbol(size: islandCollapsed ? 20 : 13, weight: .semibold))
            .foregroundStyle(islandCollapsed ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .gesture(islandDragGesture(in: size), including: layoutLocked ? .none : .all)
            .onTapGesture(count: 2) { if !layoutLocked { islandX = 0.5; islandY = 0.93 } }
            .onTapGesture(perform: toggleIslandSize)
            .grimoireTip(title, detail: detail)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggleIslandSize() }
    }

    private func islandDragGesture(in size: CGSize) -> some Gesture {
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($islandDrag) { value, offset, _ in offset = value.translation }
                    .onEnded { value in
                        let width = max(1, size.width), height = max(1, size.height)
                        var x = islandX + value.translation.width / width
                        var y = islandY + value.translation.height / height
                        // Settle against an edge when dropped near it.
                        if x < Self.islandEdge { x = 0.04 } else if x > 1 - Self.islandEdge { x = 0.96 }
                        x = min(0.96, max(0.04, x))
                        y = min(0.95, max(0.05, y))
                        var settle = Transaction()
                        settle.disablesAnimations = true
                        withTransaction(settle) { islandX = x; islandY = y }
                        Haptics.tap()
                    }
    }
}
