import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Passages, layouts, tool memory and page navigation, split from DomainWorkspace.swift.
extension DomainWorkspace {
    func openLibrary() { openShell(.library) }

    /// Covers the notebook with Home or the Library, keeping the reading position (KAN-129).
    func openShell(_ place: ShellPlace) {
        if shellPlace == nil {
            saveDeskSession()
            deskID = nil
            deskAddress = nil
            deskReference = nil
            libraryPositions[model.document.id] = readingPosition.surface?.captureReadingPosition(for: page.id)
            closePanels()
        }
        shellPlace = place
    }

    func closeShell() { shellPlace = nil }

    /// Back from the notebook: to the place it was opened from.
    func leaveNotebook() { openShell(returnPlace) }

    /// Goes from All through every space and back (⇧⌘S). The shell shows the change; a notebook
    /// on screen stays, so a notice says which space is chosen.
    func switchToNextSpace() {
        let list = spaceList
        let next = list.next(after: list.space(shellSpaceName))
        shellSpaceName = next?.key ?? ""
        let name = next.map(list.name) ?? "All"
        if shellPlace == nil { showToast("Space: \(name)", symbol: next.map(list.symbol) ?? "square.stack") }
        UIAccessibility.post(notification: .announcement, argument: "Space: \(name)")
    }

    func openNotebookSetup(in space: LibrarySpace? = nil) {
        closePanels()
        notebookSetup = NotebookSetup(space: space)
    }

    func createNotebook(_ draft: NotebookCreation, folder: String, cover: IllustratedCover?,
                        jacket: NotebookJacket?) -> String? {
        let coverData = cover?.data()
        if cover != nil, coverData == nil { return "The selected cover could not be loaded." }
        let book = draft.document(cover: coverData)
        // Prepare the local preference before inserting. A failed save must leave no orphaned
        // preference. A damaged one is never overwritten, and never stops a new notebook:
        // the notebook takes its default cover instead.
        let defaults = UserDefaults.standard
        var styles: String?
        if cover == nil {
            let key = NotebookJacket.storageKey
            let stored = defaults.object(forKey: key) ?? "{}"
            styles = (stored as? String).flatMap {
                try? NotebookJacket.replacing(book.id, with: jacket?.style ?? "First page", in: $0)
            }
        }
        guard model.createNotebook(book) else { return model.status }
        if let styles { defaults.set(styles, forKey: NotebookJacket.storageKey) }
        rememberToolMode(.write)
        if !folder.isEmpty {
            folderName = folder
            assignFolder(book.id)
        }
        if let space = draft.space { model.assignSpace(book.id, to: space) }
        library = false
        if jacket != nil && cover == nil && styles == nil {
            showToast("Notebook created. Its cover design couldn’t be saved.", symbol: "exclamationmark.triangle")
        }
        return nil
    }

    func selectPage(_ id:UUID){guard id != page.id,model.document.pages.contains(where:{$0.id==id}) else{return};closePanels();model.execute([.selectPage(id)])}
    var storedLayouts: [String: NotebookLayout] {
        let values = (try? JSONDecoder().decode([String: String].self, from: Data(notebookLayouts.utf8))) ?? [:]
        return values.compactMapValues(NotebookLayout.init(rawValue:))
    }

    func restoreNotebookLayout() {
        let id = model.document.id.uuidString
        let layout = storedLayouts[id] ?? (legacyContinuous ? .scrolling : .single)
        layoutBeforeWritingZoom = legacyContinuous ? .scrolling : .single
        toolMode = WorkspaceToolMode.restored(storedToolModes[id], writingZoom: layout == .writing)
        applyNotebookLayout(layout, remember: false)
        if toolMode == .write { selectWritingLayer() }
        else if let remembered = drawLayers[page.id], LayerTree.isVisible(page.layers, remembered) {
            selected = remembered
        }
        syncToolControls()
    }

    /// Applies the last ink and tool once per launch, after the notebook's own writing setup,
    /// so the writer's most recent choice wins.
    func restoreInkAndTool() {
        guard !toolStateRestored else { return }
        defer { toolStateRestored = true }
        if let ink = ToolResume.decodeInk(resumeInk) {
            inkColor = Color(uiColor: UIColor(red: ink.red, green: ink.green, blue: ink.blue, alpha: 1))
        }
        switch ToolResume.decodeTool(resumeTool) {
        case .pen:
            break
        case .eraser:
            smudgeInk = false
            eraseInk = true
        case .smudge:
            // Smudge needs a textured layer; otherwise resume with the pen and no alert.
            if currentLayer?.kind == .raster, currentLayer?.brushDefinition != nil {
                eraseInk = false
                smudgeInk = true
            }
        }
    }

    /// Loads saved passages and queues the current notebook's position for the canvas.
    /// Falls back to the fitted page when the saved page is no longer current or was removed.
    func restorePassageAtLaunch() {
        guard !passageRestored else { return }
        passageRestored = true
        let passages = PassageMemory.decode(storedPassages)
        libraryPositions = passages.mapValues {
            ReadingPosition(pageID: $0.pageID, center: CGPoint(x: $0.x, y: $0.y),
                            scale: CGFloat($0.scale), angle: CGFloat($0.angle))
        }
        if PassageMemory.passage(for: model.document.id, currentPage: page.id,
                                 pages: model.document.pages.map(\.id), in: passages) != nil {
            readingPosition.pending = libraryPositions[model.document.id]
            readingPosition.surface?.restoreReadingPosition()
        }
        readingPosition.settled = { rememberPassagePosition() }
        model.willSwitchNotebook = {
            saveDeskSession()
            rememberPassagePosition()
        }
    }

    /// Saves the current notebook's passage. Whole-page fit clears it; an unavailable or
    /// not-yet-restored viewport leaves the saved passage alone.
    func rememberPassagePosition() {
        guard toolStateRestored, readingPosition.pending == nil, let surface = readingPosition.surface else { return }
        let notebook = model.document.id
        let stored: StoredPassage?
        switch surface.persistentViewport(for: page.id) {
        case .unavailable:
            return
        case .fitted:
            stored = nil
            libraryPositions[notebook] = nil
        case .custom(let position):
            stored = StoredPassage(pageID: position.pageID, x: Double(position.center.x), y: Double(position.center.y),
                                   scale: Double(position.scale), angle: Double(position.angle), updated: Date())
            libraryPositions[notebook] = position
        }
        if readingBookID != nil && notesOpen {
            var pair = readingSplit
            let fitted = stored == nil ? page.id : nil
            if pair.viewport == nil && pair.fittedPage == fitted && stored == nil { return }
            pair.fittedPage = fitted
            pair.viewport = stored
            readingSplit = pair
            return
        }
        let next = PassageMemory.remember(stored, for: notebook, in: PassageMemory.decode(storedPassages))
        let data = PassageMemory.encode(next)
        if data != storedPassages { storedPassages = data }
    }

    func storeInk() {
        guard toolStateRestored else { return }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        guard UIColor(inkColor).getRed(&r, green: &g, blue: &b, alpha: &a) else { return }
        resumeInk = ToolResume.encodeInk(red: Double(r), green: Double(g), blue: Double(b))
    }

    func storeTool() {
        guard toolStateRestored else { return }
        resumeTool = ToolResume.tool(eraser: eraseInk, smudge: smudgeInk).rawValue
    }

    var storedToolModes: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(notebookToolModes.utf8))) ?? [:]
    }

    func setToolMode(_ mode: WorkspaceToolMode) {
        guard mode != toolMode else { return }
        endHighlighter()
        closePanels()
        eraseInk = false
        smudgeInk = false
        soloLayer = nil
        if mode == .write {
            drawLayers[page.id] = active
            selectWritingLayer()
        } else {
            writingLayers[page.id] = activeWritingLayer
            if let previous = drawLayers[page.id], LayerTree.isVisible(page.layers, previous) {
                selected = previous
            } else if let raster = LayerTree.rows(page.layers).first(where: {
                $0.layer.kind == .raster && !$0.layer.isWritingBrushLayer &&
                $0.layer.assetID == nil && LayerTree.isVisible(page.layers, $0.id)
            }) {
                selected = raster.id
            }
        }
        toolMode = mode
        syncToolControls()
        rememberToolMode(mode)
    }

    func rememberToolMode(_ mode: WorkspaceToolMode) {
        var entries = storedToolModes
        entries[model.document.id.uuidString] = mode.rawValue
        if let data = try? JSONEncoder().encode(entries) {
            notebookToolModes = String(decoding: data, as: UTF8.self)
        }
    }

    var activeWritingLayer: UUID? {
        guard let layer = currentLayer, WorkspaceToolMode.acceptsWriting(layer),
              LayerTree.isVisible(page.layers, layer.id) else { return nil }
        return layer.id
    }

    func selectWritingLayer() {
        let remembered = writingLayers[page.id].flatMap { id -> UUID? in
            guard let layer = LayerTree.find(page.layers, id), WorkspaceToolMode.acceptsWriting(layer),
                  LayerTree.isVisible(page.layers, id) else { return nil }
            return id
        }
        selected = WorkspaceToolMode.writingLayer(in: page.layers, preferred: remembered ?? active)
        if let layer = currentLayer, layer.fromManuscriptSetup == true, let rgba = layer.inkRGBA, rgba.count == 4 {
            inkColor = Color(red: Double(rgba[0]), green: Double(rgba[1]), blue: Double(rgba[2]))
            if layer.kind == .ink { writingPresetInkOpacity = (layer.id, Double(rgba[3])) }
        }
        syncToolControls()
    }

    func openWritingZoom() {
        guard !writingMode else { return }
        layoutBeforeWritingZoom = spreadMode ? .spread : (continuous ? .scrolling : .single)
        beforeWritingZoom = nil
        if layoutBeforeWritingZoom == .single, let surface = readingPosition.surface,
           case .custom(let position) = surface.persistentViewport(for: page.id) {
            beforeWritingZoom = (writingPlaceKey, position)
        }
        setToolMode(.write)
        applyNotebookLayout(.writing, remember: false)
    }

    func closeWritingZoom() {
        if let previous = beforeWritingZoom, previous.key == writingPlaceKey, layoutBeforeWritingZoom == .single {
            readingPosition.pending = previous.position
        }
        beforeWritingZoom = nil
        applyNotebookLayout(layoutBeforeWritingZoom)
    }

    func applyNotebookLayout(_ layout: NotebookLayout, remember: Bool = true) {
        writingMode = layout == .writing
        spreadMode = layout == .spread
        continuous = layout == .scrolling
        precisionMode = false
        if layout == .writing {
            restoreWritingPlace()
        } else {
            showPinnedOverview = false
        }
        if continuous { scrollPage = page.id }
        fit += 1
        guard remember else { return }
        var entries = storedLayouts
        entries[model.document.id.uuidString] = layout
        if let data = try? JSONEncoder().encode(entries.mapValues(\.rawValue)) {
            notebookLayouts = String(decoding: data, as: UTF8.self)
        }
    }

    func toggleContinuous() {
        closePanels()
        applyNotebookLayout(continuous ? .single : .scrolling)
    }

    var pageIndex:Int { model.document.pages.firstIndex(where:{$0.id==page.id}) ?? 0 }
    func navigate(_ delta:Int){let i=pageIndex+delta;guard model.document.pages.indices.contains(i) else{return};closePanels();model.execute([.selectPage(model.document.pages[i].id)])}
    func newPage() { appendPage() }

    /// A page for a day of the moon calendar (E11), at the end of the notebook and dated that
    /// day, so it shows under it. A template fills in that day's date, weekday and moon.
    func newCalendarPage(_ template: PageTemplate?, on day: Date) {
        let calendar = Calendar.current
        let when = calendar.isDateInToday(day) ? Date() : day.addingTimeInterval(12 * 3600)
        var made: DomainPage
        if let template {
            made = Self.writable(template.instantiate(context: TemplateClock.context(pageNumber: model.document.pages.count + 1,
                                                                                    notebook: model.document.title, at: when),
                                                      values: [:]))
        } else {
            made = model.document.newPage(following: model.document.pages.last ?? page, layers: writingLayersForNewPage()).page
        }
        made.created = when
        model.execute([.addPage(made), .selectPage(made.id)])
        model.synchronizeAssets()
        Haptics.tap()
    }

    var templateLibrary: TemplateLibrary { TemplateLibrary(notebooks: model.root) }

    /// A page from a template, after the current one. The template's own layers come first; the
    /// pen in use gets a writing layer on top unless the template brings one.
    func insertTemplatePage(_ template: PageTemplate, values: [String: String]) {
        let index = model.document.pages.firstIndex { $0.id == page.id } ?? (model.document.pages.count - 1)
        var made = template.instantiate(context: TemplateClock.context(pageNumber: index + 2, notebook: model.document.title), values: values)
        made.sectionID = page.sectionID
        let drawable = LayerTree.rows(made.layers).contains { row in
            [.ink, .vectorInk, .raster].contains(row.layer.kind) && row.layer.assetID == nil
        }
        if !drawable { made.layers.append(contentsOf: writingLayersForNewPage()) }
        model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        model.synchronizeAssets()
        closePanels()
        Haptics.tap()
    }

}
