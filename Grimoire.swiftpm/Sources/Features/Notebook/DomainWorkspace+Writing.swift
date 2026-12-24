import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Beta 31/32 tools are grouped in Actions rather than changing the main toolbar.
extension DomainWorkspace {
    var writingPlaceKey: WritingPlace.Key {
        let address = PageAddress(notebookID: model.document.id, pageID: page.id)
        return .init(page: address, book: readingBookID)
    }

    var writingPlace: WritingPlace? {
        // During a notebook switch the document can change one render before its layout.
        // Never attach the outgoing coordinates to the incoming page.
        guard writingMode, writingWindowOwner == writingPlaceKey else { return nil }
        return WritingPlace(key: writingPlaceKey,
                            window: WritingViewport(x: writingX, y: writingY, zoom: writingZoom))
    }

    func saveWritingPlace(_ place: WritingPlace?) {
        guard let place else { return }
        let data = place.saving(to: writingPlaces)
        if data != writingPlaces { writingPlaces = data }
    }

    func restoreWritingPlace() {
        guard writingMode else { return }
        writingWindowOwner = writingPlaceKey
        showPinnedOverview = false
        if let saved = WritingPlace.restore(writingPlaceKey, from: writingPlaces) {
            writingX = saved.x
            writingY = saved.y
            writingZoom = saved.zoom
        } else {
            startWritingPage()
        }
    }

    func startWritingPage() {
        writingX = WritingViewport.lineStart(visibleWidth: writingWidth(at: writingZoom))
        writingY = 0.15
    }

    func writingWidth(at zoom: Double) -> Double {
        readingPosition.surface?.visibleWritingWidth(for: zoom) ?? 1 / max(1, zoom)
    }

    var writingWorkspace:some View {
        GeometryReader{g in
            VStack(spacing:8){
                let pinned = notesExpanded && pinnedPassage != nil
                let showOverview = !pinned || showPinnedOverview
                if showOverview {
                    writingPageOverview
                }
                VStack(spacing: 0) {
                    writingControls
                    editableCanvas(page, embedded: false)
                        .frame(height: showOverview ? max(100, min(260, g.size.height * 0.34)) : nil)
                        .frame(maxWidth: .infinity, maxHeight: showOverview ? nil : .infinity)
                        .clipped()
                }
                .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                .padding(pinned ? 0 : 8)
            }.background(ReleaseAppearance.deskColor)
        }
    }

    private var writingPageOverview: some View {
        GeometryReader{area in
            let w=max(1,min(area.size.width-20,max(1,(area.size.height-12)*CGFloat(page.width/page.height))))
            let h=w*CGFloat(page.height/page.width)
            ZStack{
                PagePreview23(page:page,maxWidth:w,maxDimension:640).frame(width:w,height:h)
                Circle().strokeBorder(ReleaseAppearance.accent,lineWidth:2).frame(width:16,height:16).position(x:w*CGFloat(writingX),y:h*CGFloat(writingY)).allowsHitTesting(false)
            }.frame(width:w,height:h).contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { event in
                    let x = event.location.x / w
                    let y = event.location.y / h
                    if pickingColor {
                        pickColor(at: CGPoint(x: x, y: y), from: page)
                    } else {
                        showPinnedOverview = false
                        writingX = min(0.95, max(0.05, Double(x)))
                        writingY = min(0.95, max(0.05, Double(y)))
                    }
                })
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }.accessibilityLabel("Page overview. Tap to choose writing position.")
    }

    var writingControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                writingZoomSettings.frame(minWidth: 240)
                writingRegionButtons
            }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) {
                writingZoomSettings
                writingRegionButtons
            }
        }.padding(.horizontal, ReleaseAppearance.Spacing.control)
    }

    var writingZoomSettings: some View {
        HStack(spacing: 4) {
            tool("xmark", "Exit writing zoom", action: closeWritingZoom)
            tool("arrow.right.circle", "Automatic writing advance", active: writingAutoAdvance) {
                writingAutoAdvance.toggle()
            }.accessibilityValue(writingAutoAdvance ? "On" : "Off")
            if notesExpanded && pinnedPassage != nil {
                tool("doc.viewfinder", "Page overview", active: showPinnedOverview) {
                    showPinnedOverview.toggle()
                }
            }
            Slider(value: Binding(get: { writingZoom }, set: { zoom in
                let start = WritingViewport.lineStart(visibleWidth: writingWidth(at: writingZoom))
                if abs(writingX - start) < 0.001 {
                    writingX = WritingViewport.lineStart(visibleWidth: writingWidth(at: zoom))
                }
                writingZoom = zoom
            }), in: 1.5...5) { Text("Writing magnification") }
                .frame(minHeight: 44)
                .grimoireTip("Writing magnification")
                .accessibilityValue("\(writingZoom.formatted(.number.precision(.fractionLength(0...1)))) times")
        }
    }

    var writingRegionButtons: some View {
        HStack(spacing: 2) {
            tool("chevron.left", "Previous writing region") { writingX = max(0.1, writingX - 0.2) }
            tool("chevron.right", "Next writing region") { writingX = min(0.9, writingX + 0.2) }
            tool("chevron.up", "Previous line") { writingY = max(0.05, writingY - page.guideSpacing / page.height) }
                .contextMenu {
                    Button("Return to top of page", systemImage: "arrow.up.to.line", action: startWritingPage)
                }
                .accessibilityAction(named: "Return to top of page") { startWritingPage() }
            tool("arrow.turn.down.left", "Next line") {
                let next = WritingViewport(x: writingX, y: writingY, zoom: writingZoom)
                    .nextLine(pageHeight: page.height, spacing: page.guideSpacing,
                              visibleWidth: writingWidth(at: writingZoom))
                writingX = next.x
                writingY = next.y
            }
        }
    }

    var spreadCanvas: some View {
        let start = (pageIndex / 2) * 2
        let pair = Array(model.document.pages.dropFirst(start).prefix(2))
        return VStack(spacing: 8) {
            HStack {
                Button { turnSpread(-1) } label: { Image(systemName: "chevron.left").padding(ReleaseAppearance.Spacing.control) }
                    .accessibilityLabel("Previous spread")
                    .disabled(start == 0)
                Spacer(minLength: 4)
                Text("Spread \(start / 2 + 1)")
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 35).onEnded { drag in
                        let x = drag.translation.width
                        guard abs(x) > abs(drag.translation.height) else { return }
                        turnSpread(x < 0 ? 1 : -1)
                    })
                Spacer(minLength: 4)
                Button { turnSpread(1) } label: { Image(systemName: "chevron.right").padding(ReleaseAppearance.Spacing.control) }
                    .accessibilityLabel("Next spread")
                    .disabled(start + 2 >= model.document.pages.count)
            }
            ViewThatFits(in: .horizontal) {
                HStack { spreadInkControls(available: pair.count == 2) }.fixedSize(horizontal: true, vertical: false)
                VStack { spreadInkControls(available: pair.count == 2) }
            }
            GeometryReader { proxy in
                let totalWidth = pair.reduce(0.0) { $0 + $1.width }
                let tallest = pair.map(\.height).max() ?? 1
                let scale = max(0.001, min(Double(proxy.size.width - 16) / totalWidth,
                                           Double(proxy.size.height - 16) / tallest))
                spreadDrawing(pair, scale: scale)
                    .id(pair.map(\.id))
                    .transition(spreadTransition)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(.horizontal, ReleaseAppearance.Spacing.control).manuscriptText(.caption)
    }

    @ViewBuilder func spreadInkControls(available: Bool) -> some View {
        Toggle("Cross-gutter ink", isOn: $spreadInk)
            .toggleStyle(.button)
            .disabled(!available)
            .onChange(of: spreadInk) { _, active in if !active { eraseSpreadInk = false } }
        if available && spreadInk {
            Toggle("Erase shared stroke", isOn: $eraseSpreadInk)
                .toggleStyle(.button)
                .accessibilityHint("Tap either side of a shared stroke with Apple Pencil")
        }
    }

    var spreadTransition: AnyTransition {
        guard animateSpread, !reduceMotion, spreadTurnDirection != 0 else { return .identity }
        let next = spreadTurnDirection > 0
        return .asymmetric(insertion: .move(edge: next ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: next ? .leading : .trailing).combined(with: .opacity))
    }

    func turnSpread(_ offset: Int) {
        let target = (pageIndex / 2) * 2 + offset * 2
        guard model.document.pages.indices.contains(target) else { return }
        let id = model.document.pages[target].id
        spreadTurnDirection = Double(offset)
        withAnimation(animateSpread && !reduceMotion ? .easeInOut(duration: 0.2) : nil) { selectPage(id) }
    }

    func spreadDrawing(_ pair: [DomainPage], scale: Double) -> some View {
        let notebookID = model.document.id
        let spanning = spreadInk && pair.count == 2 && !transforming && !pickingColor
        let erasing = eraseSpreadInk
        let rgba = guidedRGBA
        let width = pair.reduce(0.0) { $0 + $1.width } * scale
        let height = (pair.map(\.height).max() ?? 1) * scale
        return ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(pair) { entry in
                    let partner = entry.id != page.id
                    editableCanvas(entry, embedded: true, partner: partner)
                        .frame(width: entry.width * scale, height: entry.height * scale)
                        .clipped()
                        .allowsHitTesting(!spanning && (!partner || (!transforming && !pickingColor)))
                        .overlay(alignment: .bottomTrailing) {
                            if partner && !spanning {
                                Button {
                                    selectPage(entry.id)
                                } label: {
                                    Image(systemName: "pencil").padding(ReleaseAppearance.Spacing.control).background(.regularMaterial, in: Circle())
                                }.accessibilityLabel("Select \(entry.name)").padding(ReleaseAppearance.Spacing.control)
                            }
                        }
                }
            }
            if spanning {
                GuidedPencilInput(pointsPerScreenPoint: 1 / scale, radius: guidedRadius,
                                  color: guidedColor, paths: { erasing ? [] : [$0] }) { samples in
                    let start = (pageIndex / 2) * 2
                    let visibleIDs = model.document.pages.dropFirst(start).prefix(2).map(\.id)
                    guard model.document.id == notebookID, visibleIDs == pair.map(\.id) else { return }
                    if erasing {
                        guard let point = samples.last?.point else { return }
                        eraseSharedStroke(at: point, in: pair, tolerance: 10 / scale)
                        return
                    }
                    var x = 0.0
                    var commands: [DomainCommand] = []
                    do {
                        let stroke = VectorInkStroke(samples: samples, rgba: rgba, written: VectorInkStroke.stamp())
                        guard stroke.valid else { return }
                        for entry in pair {
                            guard var target = model.document.pages.first(where: { $0.id == entry.id }),
                                  target.width == entry.width, target.height == entry.height else { return }
                            let fragments = SpreadPageFrame(x: x, width: target.width, height: target.height)
                                .fragments(of: stroke)
                            x += target.width
                            if !fragments.isEmpty {
                                _ = try target.appendGuidedInk(fragments, layerName: "Spread ink")
                                commands.append(.replacePage(target))
                            }
                        }
                        model.execute(commands)
                        if !commands.isEmpty { rememberColor() }
                    } catch { model.status = "Could not save the spread stroke. \(error.localizedDescription)" }
                }
            }
        }.frame(width: width, height: height)
    }

    func eraseSharedStroke(at point: LassoPoint, in pair: [DomainPage], tolerance: Double) {
        let pages = pair.compactMap { entry in model.document.pages.first { $0.id == entry.id } }
        guard pages.count == 2, let left = pages.first, let right = pages.last else { return }
        let onLeft = point.x < left.width
        let target = onLeft ? left : right
        let local = LassoPoint(x: onLeft ? point.x : point.x - left.width, y: point.y)
        guard (0...target.width).contains(local.x), (0...target.height).contains(local.y),
              let id = target.spreadStroke(at: local, tolerance: tolerance) else { return }
        do {
            let commands: [DomainCommand] = try model.document.pages.compactMap { page in
                var updated = page
                try updated.removeSpreadStroke(id)
                return updated == page ? nil : .replacePage(updated)
            }
            model.execute(commands)
        } catch { model.status = "Could not erase the shared stroke. \(error.localizedDescription)" }
    }

    var guidedRadius: Double { max(0.25, min(100, sizeDraft / 2)) }
    var guidedColor: UIColor { UIColor(inkColor).withAlphaComponent(CGFloat(opacityDraft)) }
    var guidedRGBA: [Double] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        guidedColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha].map { min(1, max(0, Double($0))) }
    }

    var precisionWorkspace: some View {
        VStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack { precisionControls }.fixedSize(horizontal: true, vertical: false)
                VStack { precisionControls }
            }.manuscriptText(.caption).padding(.horizontal, ReleaseAppearance.Spacing.control)
            if precisionTool == .pen { penControls }
            if precisionTool == .grid || (precisionTool == .pen && precisionSnap) { gridControls }
            if [.ruler, .protractor, .symmetry, .isometric, .grid].contains(precisionTool) {
                HStack {
                    Text("Axis \(precisionAngle, specifier: "%.0f")°").monospacedDigit()
                    Slider(value: $precisionAngle, in: -180...180, step: 1)
                        .accessibilityLabel("Guide angle")
                }.manuscriptText(.caption).padding(.horizontal, ReleaseAppearance.Spacing.panel)
            }
            if settingPrecisionAnchor { Text("Tap the page with Apple Pencil to move the guide origin.").manuscriptText(.caption) }
            GeometryReader { proxy in
                let scale = max(0.001, min(Double(proxy.size.width - 16) / page.width,
                                           Double(proxy.size.height - 16) / page.height))
                precisionDrawing(page, scale: scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: page.id) { old, _ in
            // A curve in progress is saved to the page it was drawn on.
            if !penPath.anchors.isEmpty { penPageID = penPageID ?? old; commitPen() }
            precisionAnchor = nil; precisionMeasurement = ""
        }
        .onChange(of: precisionTool) { old, _ in
            if old == .pen { commitPen() }
            precisionMeasurement = ""
        }
        .onDisappear { commitPen() }
    }

    @ViewBuilder var precisionControls: some View {
        HStack {
            Button("Done") { commitPen(); precisionMode = false }
            Picker("Precision tool", selection: $precisionTool) {
                ForEach(PrecisionTool.allCases) { Text($0.rawValue).tag($0) }
            }
        }
        HStack {
            Toggle("Snap", isOn: $precisionSnap).toggleStyle(.button)
                .accessibilityHint("Snap lengths to the paper spacing and protractor angles to five degrees")
            Button(settingPrecisionAnchor ? "Cancel origin" : "Set origin") { settingPrecisionAnchor.toggle() }
        }
        if !precisionMeasurement.isEmpty { Text(precisionMeasurement).monospacedDigit() }
    }

    func precisionDrawing(_ entry: DomainPage, scale: Double) -> some View {
        let notebookID = model.document.id
        let origin = precisionAnchor ?? LassoPoint(x: entry.width / 2, y: entry.height / 2)
        let angle = precisionAngle * .pi / 180
        let tool = precisionTool
        let settingOrigin = settingPrecisionAnchor
        let spacing = precisionSnap ? entry.guideSpacing : nil
        // Snap ticks (E7): lengths on the paper spacing, directions on perspective and isometric lines
        // and on the protractor's five-degree steps.
        let snapLength = spacing != nil && tool != .symmetry && !settingOrigin
        let snapDirection = !settingOrigin && ([.perspective, .isometric].contains(tool) || (spacing != nil && tool == .protractor))
        let rgba = guidedRGBA
        let vanishingPoints = [LassoPoint(x: 0, y: origin.y), LassoPoint(x: entry.width, y: origin.y)]
        let grid = precisionGrid(origin: origin, angle: angle)
        let editing = penEditing.flatMap { $0.pageID == entry.id ? $0 : nil }
        let shown = editing.map { entry.removingVectorStroke($0.strokeID, in: $0.layerID) } ?? entry
        func guidedPaths(_ samples: [VectorInkSample]) -> [[VectorInkSample]] {
            guard !settingOrigin else { return [] }
            let points = samples.map(\.point)
            return tool.paths(for: points, origin: origin, angle: angle, spacing: spacing,
                                       vanishingPoints: vanishingPoints, grid: grid).map { path in
                if path == points { return samples }
                if path.count == samples.count && tool == .symmetry {
                    return zip(path, samples).map { point, sample in
                        var reflected = sample
                        reflected.x = point.x
                        reflected.y = point.y
                        return reflected
                    }
                }
                let radius = samples.last?.radius ?? guidedRadius
                return path.map { VectorInkSample(x: $0.x, y: $0.y, radius: radius) }
            }
        }
        return ZStack {
            editableCanvas(shown, embedded: true).allowsHitTesting(false)
            PrecisionGuides(tool: precisionTool, origin: origin, angle: angle, vanishingPoints: vanishingPoints, scale: scale,
                            grid: grid, pageSize: CGSize(width: entry.width, height: entry.height))
                .allowsHitTesting(false)
            if tool == .pen && !settingOrigin {
                penLayer(entry, scale: scale, grid: grid, editing: editing)
            } else {
            GuidedPencilInput(pointsPerScreenPoint: 1 / scale, radius: guidedRadius, color: guidedColor,
                              paths: guidedPaths, ended: { samples in
                guard model.document.id == notebookID, page.id == entry.id, let point = samples.last?.point else { return }
                if settingOrigin {
                    precisionAnchor = LassoPoint(x: min(entry.width, max(0, point.x)), y: min(entry.height, max(0, point.y)))
                    settingPrecisionAnchor = false
                    return
                }
                let written = VectorInkStroke.stamp()
                let strokes = guidedPaths(samples).map { VectorInkStroke(samples: $0, rgba: rgba, written: written) }.filter(\.valid)
                guard !strokes.isEmpty else { return }
                if let first = strokes[0].samples.first, let last = strokes[0].samples.last {
                    let dx = last.x - first.x, dy = last.y - first.y
                    if tool == .compass {
                        precisionMeasurement = String(format: "Radius %.1f mm", hypot(first.x - origin.x, first.y - origin.y) * 25.4 / 72)
                    } else if [.ruler, .protractor, .perspective, .isometric, .grid].contains(tool) {
                        precisionMeasurement = String(format: "%.1f mm · %.0f°", hypot(dx, dy) * 25.4 / 72, atan2(dy, dx) * 180 / .pi)
                    } else {
                        precisionMeasurement = ""
                    }
                }
                do {
                    var target = page
                    let layer = try target.appendGuidedInk(strokes, layerName: "Precision ink")
                    model.execute([.replacePage(target)])
                    selected = layer
                    rememberColor()
                } catch { model.status = "Could not save the precision stroke. \(error.localizedDescription)" }
            }, snapsLength: snapLength, snapsDirection: snapDirection)
            }
        }.frame(width: entry.width * scale, height: entry.height * scale)
    }

    var notebookToolsPanel:some View {
        NavigationStack {
            Form {
                Section("Reading and writing") {
                    Toggle("Animate spread turns", isOn: $animateSpread)
                    Button("Writing zoom window"){applyNotebookLayout(.writing);notebookTools=false}
                    Button(spreadMode ? "Return to single page" : "Two-page spread"){applyNotebookLayout(spreadMode ? .single : .spread);notebookTools=false}
                    Toggle("Bookmark this page",isOn:Binding(get:{page.hasBookmark},set:{v in edit{$0.bookmarked=v}}))
                    Picker("In contents", selection: Binding(get: { page.headingLevel ?? 0 }, set: { level in edit { $0.heading = level == 0 ? nil : level } })) {
                        Text("Not listed").tag(0); Text("Chapter").tag(1); Text("Section").tag(2)
                    }
                    Toggle("Endless page", isOn: Binding(get: { page.kind == .infinite }, set: { on in edit { $0.kind = on ? .infinite : .fixed } }))
                        .disabled(page.pdfBackground != nil)
                    Text("Writing near the foot of an endless page adds room below, about half a page at a time.")
                        .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    Button("Add space below", systemImage: "arrow.down.to.line") { extendPage(page.id) }
                        .disabled(page.pdfBackground != nil)
                    ForEach(model.document.pages.filter(\.hasBookmark)){p in Button(p.name,systemImage:"bookmark.fill"){selectPage(p.id);notebookTools=false}}
                }
                Section("Notebook cover") {
                    PhotosPicker(selection: $coverPhoto, matching: .images) {
                        Label("Choose cover image", systemImage: "book.closed")
                    }
                    Menu("Illustrated covers", systemImage: "photo.artframe") {
                        ForEach(IllustratedCover.allCases) { cover in
                            Button(cover.title) {
                                if let data = cover.data() { model.execute([.setCover(data)]) }
                                else { model.status = "Could not load the cover."; statusAlert = true }
                            }
                        }
                    }
                    if model.document.coverImage != nil {
                        Button("Remove cover image", role: .destructive) { model.execute([.setCover(nil)]) }
                    }
                }
                Section("Paper template") {
                    PaperStylePicker(selection: paperStyleBinding, spacing: page.guideSpacing, previewHeight: 84)
                    Text("Spacing: \(page.guideSpacing/72*25.4,specifier:"%.1f") mm")
                    Slider(value:Binding(get:{page.guideSpacing},set:{v in edit{$0.paperSpacing=v}}),in:8...72).accessibilityLabel(Text("Spacing"))
                    PhotosPicker(selection: $notebookPaperPhoto, matching: .images) {
                        Label("Custom paper for every page…", systemImage: "doc.richtext")
                    }
                    Button("Custom paper from Files…", systemImage: "folder") { importingPaperFile = true }
                    PhotosPicker(selection:$paperPhoto,matching:.images){Label("Custom paper for this page only…",systemImage:"photo")}
                        .disabled(page.scan != nil)
                    Text("A scanned or photographed sheet, such as a paper texture, stretched to fit. The image appears in exports.")
                        .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    if page.paperBackground != nil {Button("Remove custom paper from this page",role:.destructive){edit{$0.paperBackground=nil}}}
                    if model.document.pagesWithPaper > 1 {
                        Button("Remove custom paper from every page", role: .destructive) { model.execute([.setNotebookPaper(nil)]) }
                    }
                    paperTemplateControls
                    Text("Choose how new pages get their paper in Page settings under New pages.").manuscriptText(.caption)
                }
                Section("Reference and tracing") {
                    PhotosPicker(selection:$referencePhoto,matching:.images){Label("Import tracing reference",systemImage:"photo.on.rectangle")}
                    if page.referenceImage != nil {
                        Button(floatingReference ? "Show tracing overlay" : "Open floating reference") {
                            floatingReference.toggle()
                            notebookTools = false
                        }
                        Text("Overlay opacity: \(Int(page.tracingOpacity*100))%")
                        Slider(value:Binding(get:{page.tracingOpacity},set:{v in edit{$0.referenceOpacity=v}}),in:0...1).accessibilityLabel(Text("Overlay opacity"))
                        Button("Remove reference",role:.destructive){edit{$0.referenceImage=nil}}
                    }
                    Text("The non-interactive tracing overlay appears above artwork but is excluded from PNG, PDF and SVG exports.").manuscriptText(.caption)
                }
                Section("Precision geometry") {
                    Button("Open interactive precision tools", systemImage: "ruler") {
                        writingMode = false
                        spreadMode = false
                        continuous = false
                        precisionAnchor = nil
                        precisionMeasurement = ""
                        settingPrecisionAnchor = false
                        closePanels()
                        precisionMode = true
                        notebookTools = false
                    }
                    Text("Length / diameter: \(precisionLength,specifier:"%.1f") mm")
                    Slider(value:$precisionLength,in:1...max(1,min(page.width,page.height)/72*25.4)).accessibilityLabel(Text("Length or diameter"))
                    Text("Angle: \(precisionAngle,specifier:"%.0f")°")
                    Slider(value:$precisionAngle,in:-180...180,step:1).accessibilityLabel(Text("Angle"))
                    Button("Insert measured line (ruler)"){insertPrecision(circle:false)}
                    Button("Insert measured circle (compass)"){insertPrecision(circle:true)}
                    Text("The angle sets the line direction. Inserted geometry is editable and exportable as SVG.").manuscriptText(.caption)
                }
                Section("Stencil export") {
                    Text("Threshold: \(Int(stencilThreshold)) / 255")
                    Slider(value:$stencilThreshold,in:1...255,step:1).accessibilityLabel(Text("Threshold"))
                    Toggle("Invert black and white",isOn:$stencilInvert)
                    Button("Export stencil PNG"){if let data=ProofExport.stencil(page,threshold:UInt8(stencilThreshold),invert:stencilInvert){exportType = .png;exportName=ExportNaming.filename(title:model.document.title,scope:.page(pageIndex+1,variant:"stencil"));export=ExportFile(data:data);notebookTools=false;exporting=true}else{model.status="Stencil export failed";statusAlert=true}}
                    Text("A monochrome 300 DPI template when the page uses 300 DPI. No automatic bridges or STL generation.").manuscriptText(.caption)
                }
            }.scrollContentBackground(.hidden).grimoireSheetSurface().navigationTitle("Notebook tools").toolbar{Button("Done"){notebookTools=false}}
        }.onChange(of:paperPhoto){_,item in loadNotebookImage(item,reference:false)}
        .onChange(of: notebookPaperPhoto) { _, item in loadNotebookPaper(item) }
        .fileImporter(isPresented: $importingPaperFile, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { model.status = "Could not read that image."; statusAlert = true; return }
            applyNotebookPaper(data)
        }.onChange(of:referencePhoto){_,item in loadNotebookImage(item,reference:true)}
            .onChange(of: coverPhoto) { _, item in loadCover(item) }
            .onAppear {
                do { paperPresets = try AssetLibrary(notebooks: model.root).load().filter { $0.paperPreset != nil } }
                catch { paperMessage = "Could not read saved paper templates." }
            }
    }

    @ViewBuilder var paperTemplateControls: some View {
        TextField("Paper template name", text: $paperName)
        Button("Save current paper as template") { savePaperPreset() }
            .disabled(paperName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if !paperPresets.isEmpty {
            Menu("Apply paper template to this page") {
                ForEach(paperPresets) { preset in
                    Button(preset.name) { edit { target in preset.paperPreset?.applying(preset.layer.payload, to: &target) } }
                }
            }
        }
        if !paperMessage.isEmpty { Text(paperMessage).manuscriptText(.caption) }
    }

    func savePaperPreset() {
        let name = paperName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let store = AssetLibrary(notebooks: model.root)
        do {
            var assets = try store.load()
            var layer = DomainLayer(name: name, kind: .image)
            layer.payload = page.paperBackground
            let preset = PaperPreset(style: page.paperStyle, spacing: page.paperSpacing)
            assets.append(ReusableAsset(name: name, layer: layer, paperPreset: preset))
            try store.save(assets)
            paperPresets = assets.filter { $0.paperPreset != nil }
            paperName = ""
            paperMessage = "Template saved."
        } catch { paperMessage = "Could not save the paper template." }
    }

    func loadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let notebookID = model.document.id
        Task { @MainActor in
            defer { if coverPhoto == item { coverPhoto = nil } }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), image.size.width > 0, image.size.height > 0,
                  model.document.id == notebookID, coverPhoto == item else { return }
            let scale = min(1, 1024 / max(image.size.width, image.size.height))
            let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            let bytes = renderer.jpegData(withCompressionQuality: 0.85) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            model.execute([.setCover(bytes)])
        }
    }

    func floatingReferencePanel(_ image: UIImage) -> some View {
        ReferenceWindow(image: image, center: $referenceCenter,
                        size: Binding(get: { CGSize(width: referenceWidth, height: referenceHeight) },
                                      set: { referenceWidth = $0.width; referenceHeight = $0.height }),
                        onPick: { color in
                            inkColor = Color(uiColor: color) // content color
                            rememberColor()
                        },
                        onClose: { floatingReference = false })
    }

    func openReferenceWindow(_ item: PhotosPickerItem?) {
        guard let item else { return }
        floatingReference = true
        loadNotebookImage(item, reference: true)
        referenceWindowPhoto = nil
    }
    func insertPrecision(circle:Bool){
        let layer=DomainLayer.measured(circle:circle,millimetres:precisionLength,angle:precisionAngle,on:page)
        model.execute([.addLayer(page.id,layer)]);selected=layer.id;notebookTools=false
    }
    func loadNotebookPaper(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let did = model.document.id
        Task { @MainActor in
            notebookPaperPhoto = nil
            guard let data = try? await item.loadTransferable(type: Data.self), model.document.id == did else { return }
            applyNotebookPaper(data)
        }
    }
    /// Paper is opaque, so it is kept as a JPEG at most 4096 pixels on the long side: a
    /// full-page scan stays a few megabytes, stored once for the whole notebook.
    func applyNotebookPaper(_ data: Data) {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
            model.status = "That file is not an image Grimoire can read."; statusAlert = true; return
        }
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let factor = min(1, 4096 / max(pixels.width, pixels.height))
        let size = CGSize(width: max(1, (pixels.width * factor).rounded()), height: max(1, (pixels.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        var quality: CGFloat = 0.9
        var jpeg = renderer.jpegData(withCompressionQuality: quality) { _ in
            UIColor.white.setFill(); UIRectFill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        while jpeg.count > NotebookPaper.maxBytes, quality > 0.4 {
            quality -= 0.15
            jpeg = renderer.jpegData(withCompressionQuality: quality) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }
        guard jpeg.count <= NotebookPaper.maxBytes else { model.status = "That image is too large to use as paper."; statusAlert = true; return }
        model.execute([.setNotebookPaper(jpeg)])
        showToast("Custom paper on every page", symbol: "doc.richtext", undo: { model.undo() })
    }
    func loadNotebookImage(_ item:PhotosPickerItem?,reference:Bool){
        guard let item=item else{return};let pid=page.id,did=model.document.id
        Task { @MainActor in
            guard let data=try? await item.loadTransferable(type:Data.self),let image=UIImage(data:data),image.size.width>0,image.size.height>0,model.document.id==did,var p=model.document.pages.first(where:{$0.id==pid}) else{return}
            let factor=min(1,4096/max(image.size.width,image.size.height));let format=UIGraphicsImageRendererFormat();format.scale=1
            let size=CGSize(width:max(1,image.size.width*factor),height:max(1,image.size.height*factor))
            let result=UIGraphicsImageRenderer(size:size,format:format).image{_ in image.draw(in:CGRect(origin:.zero,size:size))}.pngData()
            guard let png=result else{return}
            if reference {p.referenceImage=png;p.referenceOpacity=0.35;referencePhoto=nil}else{p.paperBackground=png;paperPhoto=nil}
            model.execute([.replacePage(p)])
        }
    }
    func makeBackup(){
        guard model.save() else{statusAlert=true;return}
        // A backup copies the library: check there is room first (KAN-26).
        let space=model.availableCapacity,operation=StorageGuard.Operation.backup(bytes:DiagnosticSummary.bytes(under:model.root))
        if let warning=StorageGuard.warning(available:space,for:operation){
            if StorageGuard.blocks(available:space,for:operation){model.status=warning;statusAlert=true;return}
            model.storageWarning=warning
        }
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("Grimoire-Backup-\(UUID().uuidString)",isDirectory:true)
        do {backupLeftOut=try PortableBackup.make(at:folder,notebooks:model.root,archives:BrushArchiveStore.standard.folder,brushes:NativeBrush.folder,preferences:UserDefaults.standard).leftOut;backupFolder=folder;backupSheet=true}catch{try? FileManager.default.removeItem(at:folder);model.status=StorageGuard.failed("Backup",error);statusAlert=true}
    }
    /// Makes the copy due in the automatic backup folder, a little after Grimoire opens (KAN-59).
    func checkAutomaticBackup() {
        AutomaticBackups.shared.runWhenDue { showToast($0, symbol: "externaldrive.badge.exclamationmark") }
    }
    func exportSelection() {
        guard let request = pendingExport else { return }
        pendingExport = nil
        let format = request.format
        if let data = (request.look ?? InkLook.current).drawing({
            ShowThroughView.drawing(request.showsThrough ? model.document.otherSides : [:]) { exportData(request) }
        }) {
            exportType = format.contentType
            let scope = request.lookName.map { ExportNaming.Scope.page(pageIndex + 1, variant: $0) } ?? exportScope(format, range: request.pageRange)
            exportName = ExportNaming.filename(title: model.document.title, scope: scope)
            export = ExportFile(data: data)
            exporting = true
        } else {
            model.status = format.failure
            statusAlert = true
        }
    }
    /// The file a request asks for, drawn with the look in force, or nil if it can't be made.
    private func exportData(_ request: NotebookExportRequest) -> Data? {
        var exportPage = page
        if let dpi = request.imageDPI { exportPage.printDPI = dpi }
        switch request.format {
        case .pdf:
            let pages = model.document.pages
            if let range = request.pageRange, range.lowerBound >= 1, range.upperBound <= pages.count {
                return ProofExport.pdf(Array(pages[(range.lowerBound - 1)..<range.upperBound]), includeGuides: request.includeGuides)
            }
            return request.pageRange == nil ? ProofExport.pdf(pages, includeGuides: request.includeGuides) : nil
        case .png: return ProofExport.png(exportPage, includeGuides: request.includeGuides)
        case .transparent: return ProofExport.png(exportPage, includePaper: false)
        case .highDepth: return ProfessionalExport.png16(exportPage)
        case .ink: return try? VectorInkSVG.data(page, look: .current)
        case .paths: return try? NativeSVGArtwork.pageSVG(page)
        case .geometry: return GeometrySVG.data(page)
        case .editable: return try? JSONEncoder().encode(model.document)
        case .markdown: return try? ProfessionalExport.markdown(exportPage, notebook: model.document.id)
        }
    }

    func exportScope(_ format: NotebookExportFormat, range: ClosedRange<Int>?) -> ExportNaming.Scope {
        let number = pageIndex + 1
        switch format {
        case .pdf: return range.map { .pages($0) } ?? .notebook
        case .editable: return .notebook
        case .png: return .page(number, variant: nil)
        case .transparent: return .page(number, variant: "transparent")
        case .highDepth: return .page(number, variant: "16-bit")
        case .ink: return .page(number, variant: "ink")
        case .paths: return .page(number, variant: "paths")
        case .geometry: return .page(number, variant: "geometry")
        case .markdown: return .page(number, variant: "Markdown")
        }
    }

    var historyPanel: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Current revision", value: String(model.document.revision))
                }.listRowBackground(ReleaseAppearance.panel)
                Section("Saved versions") {
                    ForEach(revisions, id: \.self) { revision in
                        Button {
                            pendingRevision = revision
                        } label: {
                            LabeledContent("Revision \(revision)") {
                                Image(systemName: revision == model.document.revision ? "checkmark" : "arrow.counterclockwise")
                            }
                        }.disabled(revision == model.document.revision)
                    }
                }.listRowBackground(ReleaseAppearance.panel)
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Version history")
            .toolbar { Button("Done") { restoreHistory = false } }
            .confirmationDialog("Restore this revision?", isPresented: Binding(
                get: { pendingRevision != nil }, set: { if !$0 { pendingRevision = nil } }
            ), titleVisibility: .visible, presenting: pendingRevision) { revision in
                Button("Restore revision \(revision)") { restoreRevision(revision) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The restored content becomes a new revision. The current revision stays in history.")
            }
        }
    }

    func restoreRevision(_ revision: Int) {
        do {
            guard model.save() else { statusAlert = true; return }
            let old = try model.package(model.document.id).readRevision(revision)
            model.execute([.restoreDocument(old)])
            if model.save() { restoreHistory = false }
            else { statusAlert = true }
        } catch {
            model.status = "Revision unavailable: \(error.localizedDescription)"
            statusAlert = true
        }
    }
}
