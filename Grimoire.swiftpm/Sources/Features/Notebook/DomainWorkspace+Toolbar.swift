import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Toolbar, tools, presets and highlighter, split from DomainWorkspace.swift.
extension DomainWorkspace {
    /// The notebook title's menu (KAN-129): the open notebooks, New and Close, then the
    /// notebook's own items from the navigation map. Narrow bars show it as a book icon.
    func notebookSwitcher(titled: Bool = true) -> some View {
        Menu {
            ForEach(model.tabs.ids, id: \.self) { id in
                Button {
                    guard id != model.document.id else { return }
                    closePanels()
                    if !model.open(id) { statusAlert = true }
                } label: {
                    let title = model.tabTitles[id] ?? "Notebook"
                    if id == model.document.id {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
            Button("New notebook", systemImage: "plus") { openNotebookSetup() }
            if model.tabs.ids.count > 1 {
                Button("Close current tab", systemImage: "xmark") { closePanels(); model.close(model.document.id) }
            }
            Divider()
            mapItems(NavigationMap.notebookMenu)
        } label: {
            if titled {
                HStack(spacing: 4) {
                    Text(model.document.title)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down").font(.grimoireSymbol(.caption2, weight: .semibold)).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .manuscriptText(.subheadline).fontWeight(.semibold)
                .foregroundStyle(ReleaseAppearance.ink)
                .frame(minWidth: 100, idealWidth: 205, maxWidth: 320, alignment: .leading)
                .frame(minHeight: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
            } else {
                ReleaseToolLabel(symbol: "book.closed")
            }
        }
        .simultaneousGesture(TapGesture().onEnded { closeFloatingPanels() })
        .accessibilityLabel("Notebook menu")
        .accessibilityValue(model.document.title)
    }

    var notebookControls:some View {
        HStack(spacing:8){
            tool("arrow.uturn.backward","Undo"){model.undo()}.disabled(!model.history.canUndo)
            tool("arrow.uturn.forward","Redo"){model.redo()}.disabled(!model.history.canRedo)
            Divider().frame(height:22)
            Image(systemName:"lineweight").font(.grimoireSymbol(.caption)).accessibilityHidden(true)
            Slider(value:sizeFraction,in:0...1,onEditingChanged: commitToolSize).grimoireTip("Brush size")
            Text("\(Int((controlRange.fraction(toolSize)*100).rounded()))%").manuscriptText(.caption).monospacedDigit().frame(width:32)
            Image(systemName:"drop.halffull").font(.grimoireSymbol(.caption)).accessibilityHidden(true)
            Slider(value:toolOpacityBinding,in:0.01...1).grimoireTip("Brush opacity")
            Text("\(Int(toolOpacity*100))%").manuscriptText(.caption).monospacedDigit().frame(width:32)
            Menu{Button("Drawing layer"){add(.raster)};Button("Vector ink"){add(.vectorInk)};Button("PencilKit handwriting"){add(.ink)};Button("Image"){add(.image);layers=true;layerDetails=true};Button("Text"){add(.text)};Button("Geometry"){add(.geometry);layers=true;layerDetails=true}}label:{Image(systemName:"plus.circle").frame(width:32,height:36)}.grimoireTip("Insert")
        }.padding(.horizontal,ReleaseAppearance.Spacing.control).frame(height:44).background(ReleaseAppearance.chrome)
    }
    var currentLayer:DomainLayer? { LayerTree.find(page.layers,active) }
    func tool(_ symbol:String,_ title:String,active:Bool=false,action:@escaping ()->Void)->some View {
        Button(action: action) {
            Image(systemName: symbol).font(.grimoireSymbol(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(active ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                .background(active ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).grimoireTip(title).accessibilityAddTraits(active ? .isSelected : [])
        // Bar icons keep their size at large text; a long press shows the large label instead.
        .accessibilityShowsLargeContentViewer { Label(title, systemImage: symbol) }
    }
    func closePanels(){showingQuickPen=false;showPenPresets=false;brushLibraryMode=nil;selectingLayers=false;selectedLayers=[];actionsSection=nil;backupActionsExpanded=false;if colors{rememberColor()};studio=false;layers=false;pages=false;colors=false;quickActions=false;panelPlacement = .toolbar;pickingColor=false;transforming=false;lassoMode=false;clearLasso()}
    /// A toolbar menu opening over a floating panel closes the panel first, as one popover
    /// replaces another. A selection or lasso in progress is left alone.
    func closeFloatingPanels() {
        guard colors || layers || pages || studio || quickActions || actionsSection != nil || showPenPresets || showingQuickPen else { return }
        showingQuickPen = false
        if colors { rememberColor() }
        showPenPresets = false
        actionsSection = nil
        studio = false
        layers = false
        pages = false
        colors = false
        quickActions = false
        panelPlacement = .toolbar
    }
    func openActions(_ section:WorkspaceActionsSection){
        let next=actionsSection != section
        closePanels()
        if next {panelPlacement = .toolbarLeft;actionsSection=section}
    }
    func actionRow(_ title:String,_ symbol:String,action:@escaping ()->Void)->some View {
        Button{closePanels();action()}label:{
            Label(title,systemImage:symbol).manuscriptText(.subheadline)
                .frame(maxWidth:.infinity,minHeight:40,alignment:.leading)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).grimoireTip(title)
    }
    var currentLayout: NotebookLayout {
        writingMode ? .writing : spreadMode ? .spread : continuous ? .scrolling : .single
    }
    /// A page layout choice that shows, and tells VoiceOver, which layout is active.
    func layoutRow(_ title: String, _ symbol: String, _ layout: NotebookLayout) -> some View {
        let active = currentLayout == layout
        return Button { closePanels(); applyNotebookLayout(layout) } label: {
            HStack {
                Label(title, systemImage: symbol).manuscriptText(.subheadline)
                Spacer(minLength: 4)
                if active { Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .grimoireTip(title)
    }
    func actionHeading(_ title:String)->some View {
        Text(title).manuscriptText(.caption).fontWeight(.semibold).foregroundStyle(ReleaseAppearance.inkMuted).padding(.top,ReleaseAppearance.Spacing.small)
    }
    func actionsPanel(_ section:WorkspaceActionsSection)->some View {
        VStack(alignment:.leading,spacing:8){
            HStack{Text(section.rawValue).manuscriptText(.headline);Spacer();Button{closePanels()}label:{Image(systemName:"xmark").frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).grimoireTip("Close actions")}
            HStack(spacing:4){ForEach(WorkspaceActionsSection.allCases){tab in
                Button{actionsSection=tab;backupActionsExpanded=false}label:{
                    VStack(spacing:4){Image(systemName:tab.symbol).font(.grimoireSymbol(size: 17));Text(tab.rawValue).manuscriptText(.caption).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8)}
                        .frame(maxWidth:.infinity,minHeight:48).background(section == tab ? ReleaseAppearance.selection : ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))
                }.buttonStyle(.plain).accessibilityAddTraits(section == tab ? .isSelected : []).grimoireTip(tab.rawValue)
            }}
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:2){
                    switch section {
                    case .notebook:
                        actionHeading("Document")
                        actionRow("Pages and page settings","book.closed"){panelPlacement = .toolbarLeft;pages=true}
                        actionRow("New notebook","plus.rectangle"){openNotebookSetup()}
                        actionRow("Import from Files", "square.and.arrow.down") { openImportChooser() }
                        actionRow("Save now","checkmark.circle"){model.save();statusAlert=true}
                        actionRow("Version history","clock.arrow.circlepath"){model.save();revisions=model.package(model.document.id).availableRevisions();restoreHistory=true}
                        actionRow("Paper, tracing and geometry","ruler"){notebookTools=true}
                        Divider()
                        actionRow("Export", "square.and.arrow.up") { choosingExport = true }
                        actionRow("Replay page", "play.circle") { replayingPage = true }
                        actionRow("Age the page", "hourglass") { agingPage = true }
                        actionRow("Shade older ink", "drop") { shadeOlderInk() }
                        DisclosureGroup(isExpanded:$backupActionsExpanded){
                            actionRow("Export portable backup","externaldrive.badge.plus"){makeBackup()}
                            actionRow("Import portable backup", "externaldrive.badge.checkmark") { openImportChooser() }
                            actionRow("Automatic backups", "externaldrive") { settingsCategory = .storage; settingsOpen = true }
                            actionRow("Export everything", "archivebox") { settingsCategory = .storage; settingsOpen = true }
                        }label:{Label("Backup and restore",systemImage:"externaldrive").manuscriptText(.subheadline).frame(minHeight:40)}
                        actionRow("Settings","gearshape"){settingsOpen=true}
                    case .view:
                        actionHeading("Page layout")
                        layoutRow("Single page","rectangle.portrait",.single)
                        layoutRow("Continuous scrolling","rectangle.stack",.scrolling)
                        layoutRow("Two-page spread","book",.spread)
                        actionRow("Writing zoom","magnifyingglass"){openWritingZoom()}
                        Divider()
                        actionHeading("Navigation and canvas")
                        actionRow("Page overview","square.grid.2x2"){overview=true}
                        actionRow(showPageRail ? "Hide page thumbnails":"Show page thumbnails","sidebar.left"){showPageRail.toggle()}
                        actionRow("Fit canvas","arrow.up.left.and.arrow.down.right"){fit += 1}
                        actionRow("Page only","viewfinder"){focus=true}
                        actionRow("Lasso selection","lasso"){panelPlacement = .toolbarLeft;transforming=true;lassoMode=true}
                        actionRow("Settings","gearshape"){settingsOpen=true}
                    case .knowledge:
                        actionHeading("Find and connect")
                        actionRow("Search all notebooks","magnifyingglass"){searchSeed="";searching=true}
                        actionRow("Recognize handwriting","text.viewfinder"){recognizing=true}
                        actionRow("Connections and tags","point.3.connected.trianglepath.dotted"){connectionsCategory="Links";connected=true}
                        actionRow("Reusable assets","square.stack"){assetsOpen=true}
                }
                }.padding(.horizontal,ReleaseAppearance.Spacing.small)
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(ReleaseAppearance.Spacing.panel)
    }
    func toggleLayers() {
        let next = !layers
        closePanels()
        layers = next
    }

    func toggleSelection(lasso: Bool) {
        let next = !transforming || lassoMode != lasso
        closePanels()
        if next { panelPlacement = .toolbarLeft; transforming = true; lassoMode = lasso }
    }

    func activatePen(width: Double? = nil) {
        closePanels()
        eraseInk = false
        smudgeInk = false
        if let id = WorkspaceToolMode.writingLayer(in: page.layers, preferred: active, tool: .pen) {
            selected = id
            if let width {
                sizeDraft = width
                updateLayer(id) { $0.brushSize = width }
            }
        } else {
            add(.vectorInk, brushSize: width)
        }
    }

    func resumeInking() {
        closePanels()
        eraseInk = false
        smudgeInk = false
        if toolMode == .write && activeWritingLayer == nil {
            activatePen()
        } else if toolMode == .draw && !brushToolSelected && currentLayer?.kind != .ink {
            setToolMode(.write)
            if activeWritingLayer == nil { activatePen() }
        }
    }

    /// The pen. A tap on the pen in use opens its presets, size and opacity.
    func inkingTool(labeled: Bool) -> some View {
        let isBrush = activeBrush != nil
        let title = isBrush ? "Brush" : "Pen"
        let selected = !eraseInk && !smudgeInk && !transforming && !highlighting
        return Button {
            if showPenPresets {
                showPenPresets = false
            } else if selected {
                closePanels()
                parallelDraft = ParallelSettings(
                    angle: parallelAngle, followsRoll: parallelFollowsRoll,
                    relative: UserDefaults.standard.bool(forKey: "grimoire.parallel.relative"),
                    streaky: UserDefaults.standard.bool(forKey: "grimoire.parallel.streaky"),
                    direction: UserDefaults.standard.bool(forKey: ParallelSettings.directionKey)
                ).forPen(currentLayer?.vectorBrushProfile)
                showPenPresets = true
            } else {
                endHighlighter()
                resumeInking()
            }
        } label: {
            ReleaseToolLabel(symbol: isBrush ? "paintbrush.pointed" : "pencil.line",
                             title: labeled ? title : nil, selected: selected)
        }
        .buttonStyle(.plain)
        .grimoireTip(title, detail: "Tap again for pens, brushes, size and opacity.")
        .accessibilityValue(activeBrush?.name ?? currentLayer?.vectorBrushProfile?.name ?? title)
        .accessibilityHint(selected ? "Opens pens, brushes, size and opacity." : "Resumes the current pen or brush.")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .popover(isPresented: $showPenPresets, arrowEdge: penPopoverEdge) {
            penPresetPopover.presentationCompactAdaptation(.popover)
        }
    }

    var lassoTool: some View {
        tool("lasso", "Lasso", active: transforming && lassoMode) {
            endHighlighter()
            toggleSelection(lasso: true)
        }
    }

    func guidesButton(labeled: Bool) -> some View {
        let visible = page.ruling?.visible == true
        return Button(action: toggleGuides) {
            ReleaseToolLabel(symbol: "ruler", title: labeled ? "Guides" : nil, selected: visible)
        }
        .buttonStyle(.plain)
        .grimoireTip("Guides", detail: "Show or hide calligraphy guides.")
        .accessibilityValue(visible ? "On" : "Off")
        .accessibilityAddTraits(visible ? .isSelected : [])
    }

    func toggleGuides() {
        var ruling = page.ruling ?? CalligraphyRuling()
        ruling.visible = page.ruling?.visible != true
        edit { $0.ruling = ruling }
    }

    func addPageTool(labeled: Bool) -> some View {
        Button(action: newPage) {
            ReleaseToolLabel(symbol: "plus", title: labeled ? "Add page" : nil)
        }
        .buttonStyle(.plain)
        .grimoireTip("Add page")
    }

    /// Which side of the pen button the pens popover opens from: away from the screen edge the
    /// tool island sits against, so it always opens towards the page and stays on screen.
    var penPopoverEdge: Edge {
        guard floatsOnPage else { return .top }
        if islandVertical { return islandX < 0.5 ? .leading : .trailing }
        return islandY > 0.5 ? .bottom : .top
    }

    var penPresetPopover: some View {
        let pinned = FavoritePenLayout.pinned(in: writingPresets)
        return WritingNibPicker(presets: pinned, selectedID: pinned.first(where: matchesWritingPreset)?.id,
                         select: applyWritingPreset, usePen: usePenFromPopover,
                         manage: openWritingPresetEditor, dismiss: { showPenPresets = false },
                         recent: recentWritingBrushes.map { $0.brush },
                         selectRecent: { brush in
                             setToolMode(.write)
                             activeWritingPresetID = nil
                             let key = recentWritingBrushes.first { $0.brush.id == brush.id }?.key
                             useWritingBrush(brush, key: key)
                         },
                         penWidth: activeBrush == nil && !eraseInk && !smudgeInk &&
                            (activeWritingPresetID == nil || currentLayer?.vectorBrushProfile?.pen != nil) ? toolSize : nil,
                         inkColor: inkColor,
                         penOpacity: toolOpacity,
                         openLibrary: { mode in openBrushLibrary(for: mode) },
                         activePen: currentLayer?.vectorBrushProfile?.pen,
                         usePenKind: { kind, width in
                             if kind == .parallel { saveParallelSettings() }
                             usePenKind(kind, width: width)
                         },
                         settings: $parallelDraft,
                         parallelChanged: {
                             saveParallelSettings()
                             refreshParallelNib()
                         },
                         openGuides: { showPenGuides = true })
            .sheet(isPresented: $showPenGuides) { calligraphyGuideEditor }
    }

    private func saveParallelSettings() {
        parallelAngle = parallelDraft.angle
        parallelFollowsRoll = parallelDraft.followsRoll
        UserDefaults.standard.set(parallelDraft.relative, forKey: "grimoire.parallel.relative")
        UserDefaults.standard.set(parallelDraft.streaky, forKey: "grimoire.parallel.streaky")
        UserDefaults.standard.set(parallelDraft.direction, forKey: ParallelSettings.directionKey)
    }

    func usePenFromPopover(width: Double? = nil) {
        setToolMode(.write)
        showPenPresets = false
        activeWritingPresetID = nil
        activatePen(width: width)
        // The plain pen is round: leave any real pen behind.
        if let id = selected, currentLayer?.vectorBrushProfile?.pen != nil {
            updateLayer(id) { $0.vectorBrushProfile = nil }
        }
    }

    /// Writes with a real pen: pencil, ballpoint, fineliner, sketch pen, inker, fountain, dip or parallel.
    func usePenKind(_ kind: PenKind, width: Double) {
        setToolMode(.write)
        showPenPresets = false
        activeWritingPresetID = nil
        closePanels()
        BarrelSession.reset(in: readingPosition.surface?.window)
        useVectorProfile(PenFeel.profile(kind, width: width, opacity: 1, angle: parallelAngle,
                                         followsRoll: parallelFollowsRoll, relativeRoll: UserDefaults.standard.bool(forKey: "grimoire.parallel.relative"),
                                         streaky: UserDefaults.standard.bool(forKey: "grimoire.parallel.streaky"),
                                         followsAzimuth: UserDefaults.standard.bool(forKey: ParallelSettings.directionKey)))
        Haptics.selection()
        if kind == .parallel { matchGuidesToPen() }
    }

    /// Guides on this page that follow the pen take the Parallel pen's width, so letters sized
    /// in nib widths stay right when the pen changes.
    func matchGuidesToPen() {
        guard let width = parallelNibWidth, let ruling = page.ruling, let next = ruling.matching(penWidth: width) else { return }
        edit { $0.ruling = next }
    }

    /// The Parallel pen's width in points, when it is the pen in use.
    var parallelNibWidth: Double? {
        guard let layer = currentLayer, layer.vectorBrushProfile?.pen == .parallel else { return nil }
        return layer.brushSize
    }

    /// A new nib angle, or barrel turning, applies to the parallel pen in use at once.
    func refreshParallelNib() {
        guard let id = selected, let profile = currentLayer?.vectorBrushProfile, profile.pen == .parallel else { return }
        BarrelSession.reset(in: readingPosition.surface?.window)
        let next = PenFeel.profile(.parallel, width: profile.size, opacity: profile.opacity, angle: parallelAngle,
                                   followsRoll: parallelFollowsRoll, relativeRoll: UserDefaults.standard.bool(forKey: "grimoire.parallel.relative"),
                                   streaky: UserDefaults.standard.bool(forKey: "grimoire.parallel.streaky"),
                                   followsAzimuth: UserDefaults.standard.bool(forKey: ParallelSettings.directionKey))
        updateLayer(id) { $0.vectorBrushProfile = next }
    }

    var writingPresets: [WritingPreset] {
        WritingPresetCollection.read(writingPresetsData).presets
    }

    var writingPresetsBinding: Binding<[WritingPreset]> {
        Binding(get: { writingPresets }, set: { presets in
            if let data = try? JSONEncoder().encode(WritingPresetCollection(presets: presets)) {
                writingPresetsData = data
            }
        })
    }

    func openWritingPresetEditor() {
        showPenPresets = false
        closePanels()
        showWritingPresetEditor = true
    }

    func saveWritingPreset(_ name: String) -> Bool {
        let brush = activeBrush
        let rgb = UIColor(inkColor)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 1
        guard rgb.getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return false }
        let color = [r, g, b].map { min(1, max(0, Double($0))) }
        var preset = WritingPreset(name: name, penProfile: currentLayer?.vectorBrushProfile,
                                   pencilKit: currentLayer?.kind == .ink ? true : nil,
                                   width: min(960, max(0.5, sizeDraft)), opacity: max(0.05, opacityDraft), color: color)
        if let brush {
            do {
                let url = NativeBrush.folder.appendingPathComponent(brush.id.uuidString).appendingPathExtension("grimoirebrush")
                if let data = try? Data(contentsOf: url), let saved = try? NativeBrush.decode(data), saved == brush {
                    preset.brushID = saved.id
                } else {
                    var snapshot = brush
                    snapshot.id = UUID()
                    try snapshot.save()
                    preset.brushID = snapshot.id
                }
            } catch {
                model.status = error.localizedDescription
                statusAlert = true
                return false
            }
        }
        writingPresetsBinding.wrappedValue = writingPresets + [preset]
        activeWritingPresetID = preset.id
        return true
    }

    func applyWritingPreset(_ preset: WritingPreset) {
        showPenPresets = false
        if let id = preset.brushID {
            let url = NativeBrush.folder.appendingPathComponent(id.uuidString).appendingPathExtension("grimoirebrush")
            guard let data = try? Data(contentsOf: url), var brush = try? NativeBrush.decode(data) else {
                model.status = "The brush for \(preset.name) is unavailable."
                statusAlert = true
                return
            }
            setToolMode(.write)
            brush.settings.opacity = preset.opacity
            guard useWritingBrush(brush, key: "native:" + id.uuidString, width: preset.width) else { return }
        } else {
            setToolMode(.write)
            closePanels()
            var profile = preset.penProfile ?? VectorBrushProfile(name: "Pen", size: preset.width, opacity: preset.opacity,
                pressureGamma: 1, response: 1, pressureEnabled: true, curve: nil)
            profile.name = preset.name
            profile.size = preset.width
            profile.opacity = preset.opacity
            let kind: DomainLayerKind = preset.pencilKit == true ? .ink : .vectorInk
            let layers = page.layers
            let candidates = LayerTree.rows(layers).filter { row in
                row.layer.kind == kind && row.layer.assetID == nil && LayerTree.isVisible(layers, row.id)
            }
            let target = candidates.first { $0.id == active } ?? candidates.first
            if let target {
                selected = target.id
                updateLayer(target.id) {
                    if kind == .vectorInk { $0.vectorBrushProfile = profile }
                    $0.brushSize = preset.width
                }
            } else {
                var layer = kind == .vectorInk ? DomainLayer.vectorInk() : DomainLayer(name: "Handwriting", kind: .ink)
                if kind == .vectorInk { layer.vectorBrushProfile = profile }
                layer.brushSize = preset.width
                model.execute([.addLayer(page.id, layer)])
                selected = layer.id
            }
            if kind == .ink, let selected { writingPresetInkOpacity = (selected, preset.opacity) }
            eraseInk = false
            smudgeInk = false
            sizeDraft = preset.width
            opacityDraft = preset.opacity
        }
        inkColor = Color(red: preset.color[0], green: preset.color[1], blue: preset.color[2]) // content color
        activeWritingPresetID = preset.id
    }



    func openBrushLibrary(for mode: WorkspaceToolMode) {
        closePanels()
        brushLibraryMode = mode
        studio = true
        eraseInk = false
        smudgeInk = false
    }

    func openSmudge() {
        let was = smudgeInk, wasOpen = studio
        closePanels()
        guard currentLayer?.kind == .raster, currentLayer?.brushDefinition != nil else {
            model.status = "Select a textured drawing layer to smudge."
            statusAlert = true
            return
        }
        eraseInk = false
        smudgeInk = true
        if was { studio = !wasOpen }
    }

    func toggleWritingZoom() {
        closePanels()
        if writingMode { closeWritingZoom() } else { openWritingZoom() }
    }

    // The page menu (⋯, still named More): one level, in the Page, Tools and View sections the
    // navigation map lists (KAN-129). The Grimoire and Work places live in the sidebar, the
    // notebook's own items in its title menu.
    var moreTools: some View {
        Menu {
            ForEach(PageMenuSection.allCases, id: \.self) { section in
                Section(section.rawValue) { mapItems(NavigationMap.pageMenu(section)) }
            }
        } label: {
            ReleaseToolLabel(symbol: "ellipsis.circle")
        }
        .simultaneousGesture(TapGesture().onEnded { closeFloatingPanels() })
        .grimoireTip("More")
    }

    /// The map's name, or the command's when it says the thing is on ("Hide page card",
    /// "Close reference window").
    static func menuTitle(_ item: NavigationDestination, _ command: PaletteCommand) -> String {
        let title = command.entry.title
        return title.hasPrefix("Hide") || title.hasPrefix("Close") ? title : item.name
    }

    /// Menu rows for map destinations: each runs its palette command, and is left out where
    /// that command does not apply now (no brush eraser, one window, no passage to go back to).
    @ViewBuilder func mapItems(_ items: [NavigationDestination]) -> some View {
        let commands = Dictionary(paletteCommands.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ForEach(items, id: \.paletteID) { item in
            if item.paletteID == "app.palette" {
                Button(item.name, systemImage: item.symbol) { closePanels(); commandPaletteOpen = true }
            } else if let command = commands[item.paletteID] {
                Button(Self.menuTitle(item, command), systemImage: item.symbol) {
                    runPaletteCommand(item.paletteID)
                }
                .disabled(!command.enabled)
            }
        }
    }

    var brushToolSelected: Bool {
        guard !eraseInk && !smudgeInk && !transforming else { return false }
        if toolMode == .write { return activeWritingLayer != nil && currentLayer?.isWritingBrushLayer == true }
        return currentLayer?.kind == .raster || currentLayer?.kind == .vectorInk
    }

    func startHighlighter() {
        closePanels()
        if toolMode != .write { setToolMode(.write) }
        eraseInk = false
        smudgeInk = false
        let below = activeWritingLayer
        var edited = page
        let id = Highlighter.ensure(on: &edited, below: below)
        if edited != page { model.execute([.replacePage(edited)]) }
        beforeHighlight = HighlightReturn(layer: below, color: inkColor, size: sizeDraft)
        selected = id
        inkColor = swatchColor(hex: highlighterHex)
        sizeDraft = LayerTree.find(edited.layers, id)?.brushSize ?? Highlighter.size
        highlighting = true
        Haptics.selection()
    }

    func endHighlighter() {
        guard highlighting else { return }
        highlighting = false
        if let hex = currentHex() { highlighterHex = hex }
        if let before = beforeHighlight {
            if let layer = before.layer, LayerTree.contains(page.layers, layer) { selected = layer }
            inkColor = before.color
            sizeDraft = before.size
        }
        beforeHighlight = nil
    }

    func chooseHighlightColor(_ hex: String) {
        highlighterHex = hex
        if highlighting { inkColor = swatchColor(hex: hex) } else { startHighlighter() }
    }

    var highlighterTool: some View {
        Button {
            if highlighting { endHighlighter() } else { startHighlighter() }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "highlighter").font(.grimoireSymbol(size: 19, weight: .medium))
                    .foregroundStyle(highlighting ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                Capsule().fill(swatchColor(hex: highlighterHex))
                    .frame(width: 14, height: 5)
                    .overlay(Capsule().strokeBorder(.black.opacity(0.25), lineWidth: 0.5))
                    .offset(x: 4, y: 2)
            }
            .frame(width: 44, height: 44)
            .background(highlighting ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Highlighter", detail: "Highlights stay behind your writing. Touch and hold for colors.")
        .accessibilityAddTraits(highlighting ? .isSelected : [])
        .contextMenu {
            ForEach(Highlighter.colors.indices, id: \.self) { index in
                let hex = Highlighter.colors[index]
                Button {
                    chooseHighlightColor(hex)
                } label: {
                    Label(Highlighter.colorNames[index], systemImage: hex == highlighterHex ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        }
    }

    var eraserTool: some View {
        eraserButton {
            let was = eraseInk, wasOpen = studio
            knife = false
            endHighlighter()
            closePanels()
            if toolMode == .write {
                eraseInk = !was
                smudgeInk = false
            } else {
                smudgeInk = false
                eraseInk = true
                if was && currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil {
                    studio = !wasOpen
                }
            }
        }
        .contextMenu {
            if currentLayer?.kind == .vectorInk {
                if scraping {
                    Button("Use the eraser", systemImage: "eraser") { useEraser() }
                } else {
                    Button("Use the scribe's knife", systemImage: "eraser.line.dashed") { useKnife() }
                }
            }
            Button("Keep the eraser on", systemImage: "pin") { keepEraser() }
            Toggle("Erase whole strokes", isOn: $eraserWhole)
        }
    }

    /// The eraser's place in the tools. With the scribe's knife it shows and reads as the knife.
    @ViewBuilder private func eraserButton(_ action: @escaping () -> Void) -> some View {
        if scraping {
            Button(action: action) {
                ScribesKnifeIcon()
                    .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                    .foregroundStyle(ReleaseAppearance.accent)
                    .background(ReleaseAppearance.selection, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .grimoireTip("Scribe's knife")
            .accessibilityLabel("Scribe's knife")
            .accessibilityHint("Scrapes ink and leaves a faint trace")
            .accessibilityAddTraits(.isSelected)
            .accessibilityShowsLargeContentViewer { Label("Scribe's knife", systemImage: "eraser.line.dashed") }
        } else {
            tool("eraser", "Eraser", active: eraseInk && !transforming, action: action)
        }
    }

    func useEraser() {
        endHighlighter()
        smudgeInk = false
        knife = false
        eraseInk = true
    }

    /// The knife stays until the pen or the eraser is chosen, so nobody scrapes by mistake.
    func useKnife() {
        guard currentLayer?.kind == .vectorInk else {
            showToast("The scribe's knife scrapes ink. Choose a pen layer first.", symbol: "eraser.line.dashed")
            return
        }
        endHighlighter()
        closePanels()
        smudgeInk = false
        eraseInk = true
        knife = true
        showToast("Scribe's knife: what you scrape leaves a faint trace", symbol: "eraser.line.dashed")
    }

    /// The eraser that stays: lifting the Pencil does not go back to the pen.
    func keepEraser() {
        endHighlighter()
        closePanels()
        smudgeInk = false
        knife = false
        eraseInk = true
        eraserPinned = true
        showToast("The eraser stays on until you choose the pen", symbol: "pin")
    }

    /// Half a second after an erasing Pencil lifts (and stays up): back to the pen, when writing
    /// with the plain eraser. Not while a pad button holds the eraser, or when it was kept on.
    func eraserLifted() {
        guard eraseInk, eraserBackToPen, !eraserPinned, !scraping, toolMode == .write,
              padReturn == nil, activeEraserBrush == nil else { return }
        eraseInk = false
    }

    /// The current ink, ringed. A tap opens the colours.
    var colorsTool: some View {
        Button {
            let next = !colors
            closePanels()
            if next { colorSection = .wheel; colors = true }
        } label: {
            Circle()
                .fill(inkColor)
                .overlay { Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1) }
                .frame(width: 22, height: 22)
                .padding(ReleaseAppearance.Spacing.small)
                .overlay { Circle().strokeBorder(ReleaseAppearance.accent, lineWidth: 2) }
                .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Ink color")
        .accessibilityValue(currentHex().map { "#" + $0 } ?? "Current ink")
        .accessibilityAddTraits(colors ? .isSelected : [])
    }

    /// The drawing tools for the top bar when they do not float.
    var barTools: some View {
        HStack(spacing: 0) {
            inkingTool(labeled: false)
            highlighterTool
            eraserTool
            lassoTool
            if !calmMode {
                quickAdjustmentButton
                paletteLayersButton
            }
            if guidesPinned { guidesButton(labeled: false) }
            colorsTool
            ForEach(islandInks, id: \.self) { hex in
                Button { inkColor = swatchColor(hex: hex); Haptics.tap() } label: {
                    Circle().fill(swatchColor(hex: hex))
                        .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1))
                        .frame(width: 22, height: 22)
                        .frame(width: 34, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recent ink #\(hex)")
            }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.small)
        .background(ReleaseAppearance.tile.opacity(0.7), in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius + 2))
    }

    var workspaceToolbar: some View {
        ViewThatFits(in: .horizontal) {
            AnyView(workspaceToolbarRow(showsTitle: true))
            AnyView(workspaceToolbarRow(showsTitle: false))
            ReleaseToolbarLayout {
                backTool
                notebookSwitcher(titled: false)
                if !floatingTools {
                    inkingTool(labeled: false)
                    highlighterTool
                    eraserTool
                    lassoTool
                    if !calmMode {
                        quickAdjustmentButton
                        paletteLayersButton
                    }
                    colorsTool
                }
                workspaceUndoTool
                workspaceRedoTool
                workspacePagesMenu
                notesPageButton
                addPageTool(labeled: false)
                AnyView(moreTools)
            }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.control)
        .frame(maxWidth: .infinity)
        .background(ReleaseAppearance.chrome)
        .background {
            // Only the visible host presents, even when ViewThatFits measures multiple rows.
            if !floatsOnPage {
                Color.clear
                    .onChange(of: active) { _, _ in showingQuickPen = false }
                    .onChange(of: quickAdjustmentTitle) { _, _ in showingQuickPen = false }
                    .popover(isPresented: $showingQuickPen, arrowEdge: .top) { quickAdjustmentPopover }
            }
        }
        // The bar's text stops growing past the largest standard size: its icons have fixed
        // sizes, and a long press on any of them shows the large content viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Library and the notebook on the left, undo and redo in the middle, the page and
    /// notebook actions on the right.
    func workspaceToolbarRow(showsTitle: Bool) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                backTool
                notebookSwitcher(titled: showsTitle)
            }
            Spacer(minLength: showsTitle ? 12 : 4)
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                if !floatingTools { barTools }
                HStack(spacing: 0) {
                    workspaceUndoTool
                    workspaceRedoTool
                }
            }.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: showsTitle ? 12 : 4)
            HStack(spacing: 0) {
                if model.document.bookID != nil {
                    tool("book", readingBookID == nil ? "Read" : "Close book", active: readingBookID != nil) { toggleBook() }
                } else if canReflowNotebook {
                    tool("text.book.closed", "Read reflowed") { reflowNotebook() }
                }
                workspacePagesMenu.padding(.trailing, ReleaseAppearance.Spacing.small)
                notesPageButton
                addPageTool(labeled: false)
                // Calm mode (E19): Search and Export wait in the notebook title menu and the command palette.
                if !calmMode {
                    tool("magnifyingglass", "Search notebooks") { closePanels(); searchSeed = ""; searching = true }
                    tool("square.and.arrow.up", "Export notebook") { closePanels(); choosingExport = true }
                }
                AnyView(moreTools)
            }.fixedSize(horizontal: true, vertical: false)
        }
    }
    /// Back to Home or the Library, wherever the notebook was opened from (KAN-129).
    var backTool: some View {
        tool("chevron.backward", "Back", action: leaveForLibrary)
            .accessibilityValue(returnPlace.rawValue)
    }

    var workspaceUndoTool: some View {
        tool("arrow.uturn.backward", "Undo") { model.undo() }.disabled(!model.history.canUndo)
    }

    var workspaceRedoTool: some View {
        tool("arrow.uturn.forward", "Redo") { model.redo() }.disabled(!model.history.canRedo)
    }

    var workspacePagesMenu: some View {
        Menu {
            Button("Previous page", systemImage: "chevron.left") { navigate(-1) }.disabled(pageIndex == 0)
            Button("Next page", systemImage: "chevron.right") { navigate(1) }
                .disabled(pageIndex + 1 >= model.document.pages.count)
            Button("Page thumbnails", systemImage: "square.grid.2x2") { closePanels(); panelPlacement = .toolbarLeft; pages = true }
            Button("Notebook outline", systemImage: "list.bullet.indent") { closePanels(); showingOutline = true }
            Divider()
            Button("Pin to desk", systemImage: "pin") {
                let address = PageAddress(notebookID: model.document.id, pageID: page.id)
                DeskStore.shared.update { $0.current.pin(address) }
                openShell(.desks)
            }
            Button("Page setup", systemImage: "doc.badge.gearshape") { closePanels(); editingPageSettings = true }
            Button(page.ruling?.visible == true ? "Hide guides" : "Show guides",
                   systemImage: page.ruling?.visible == true ? "eye.slash" : "eye", action: toggleGuides)
            Button(guidesPinned ? "Unpin guides" : "Pin guides to toolbar",
                   systemImage: guidesPinned ? "pin.slash" : "pin") { guidesPinned.toggle() }
            Button("Edit guides", systemImage: "slider.horizontal.3") { closePanels(); editingRuling = true }
            Button(writingMode ? "Close writing zoom" : "Writing zoom", systemImage: "magnifyingglass",
                   action: toggleWritingZoom)
            if !returnTrail.isEmpty {
                Divider()
                Button("Back to previous passage", systemImage: "arrow.uturn.left") { returnToPassage() }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.2x2").font(.grimoireSymbol(size: 13, weight: .medium))
                Text("\(pageIndex + 1) / \(model.document.pages.count)")
                    .manuscriptText(.subheadline).monospacedDigit().fontWeight(.medium)
            }
            .foregroundStyle(ReleaseAppearance.ink)
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
            .frame(height: 32)
            .background(ReleaseAppearance.tile, in: Capsule())
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .simultaneousGesture(TapGesture().onEnded { closeFloatingPanels() })
        .accessibilityShowsLargeContentViewer {
            Label("Page \(pageIndex + 1) of \(model.document.pages.count)", systemImage: "square.grid.2x2")
        }
        .accessibilityLabel("Pages")
        .accessibilityValue("Page \(pageIndex + 1) of \(model.document.pages.count)")
    }

}
