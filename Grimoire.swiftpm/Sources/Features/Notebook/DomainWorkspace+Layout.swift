import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Layout, sheets, panels and import, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var workspaceBody: some View {
        // Type erasure bounds SwiftUI's generic nesting; without it the runtime
        // overflows the device's main-thread stack resolving this view's type.
        AnyView(workspaceLookupSheets)
            .alert("Notebook status", isPresented: $statusAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.status)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: importFormat?.allowedTypes ?? [.json, .pdf, .svg, .data, .folder]) { result in
                handleWorkspaceImport(result)
            }
            .fileExporter(isPresented: $exporting, document: export, contentType: exportType,
                          defaultFilename: exportName) { result in
                // Release the exported bytes whether it was saved, canceled or failed.
                export = ExportFile(data: Data())
                switch result {
                case .success(let file):
                    showToast(ExportNaming.exportedMessage(to: file), symbol: "checkmark.circle.fill")
                    Haptics.success()
                case .failure(let error):
                    model.status = "Export was not saved. \(error.localizedDescription)"
                    statusAlert = true
                }
            }
    }

    // MARK: Ribbon bookmark and page turns

    func neighborPages(of id: UUID) -> (previous: DomainPage?, next: DomainPage?) {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return (nil, nil) }
        let previous: DomainPage? = index > 0 ? pages[index - 1] : nil
        let next: DomainPage? = index + 1 < pages.count ? pages[index + 1] : nil
        return (previous, next)
    }

    func pageStack(of id: UUID) -> (before: Int, after: Int)? {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return nil }
        return (index, pages.count - index - 1)
    }

    func turnPage(from id: UUID, by offset: Int) {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + offset) else { return }
        selectPage(pages[index + offset].id)
    }

    func ribbonPlacement(on id: UUID) -> RibbonView.Placement {
        guard let marked = model.document.ribbonPageID,
              model.document.pages.contains(where: { $0.id == marked }) else { return .loose }
        return marked == id ? .here : .elsewhere
    }

    func handleRibbon(_ action: RibbonView.Action, on id: UUID) {
        guard model.document.pages.contains(where: { $0.id == id }) else { return }
        switch action {
        case .goToMarked:
            guard let marked = model.document.ribbonPageID, marked != page.id else { return }
            Haptics.tap()
            selectPage(marked)
        case .placeHere:
            let previous = model.document.ribbonPageID
            model.execute([.setRibbon(id)])
            Haptics.selection()
            showToast("Ribbon marks this page", symbol: "bookmark.fill", undo: {
                model.execute([.setRibbon(previous.flatMap { old in model.document.pages.contains { $0.id == old } ? old : nil })])
            })
        case .remove:
            model.execute([.setRibbon(nil)])
            Haptics.selection()
        }
    }

    // MARK: Sticky notes and paper clips

    func editAttachments(on id: UUID, _ change: (inout DomainPage) -> Void) {
        guard var target = model.document.pages.first(where: { $0.id == id }) else { return }
        let before = target.attachments
        change(&target)
        guard target.attachments != before else { return }
        model.execute([.replacePage(target)])
    }

    func handleAttachment(_ action: AttachmentAction, on id: UUID) {
        guard let source = model.document.pages.first(where: { $0.id == id }) else { return }
        switch action {
        case .edit(let item):
            guard let attachment = source.attachmentList.first(where: { $0.id == item }) else { return }
            editingAttachment = AttachmentEditTarget(pageID: id, attachment: attachment)
        case let .move(item, dx, dy):
            editAttachments(on: id) { target in
                guard let moved = target.attachmentList.first(where: { $0.id == item })?
                    .moved(by: dx, dy, pageWidth: target.width, pageHeight: target.height) else { return }
                target.updateAttachment(item) { $0 = moved }
                target.bringAttachmentToFront(item)
            }
        case .fold(let item):
            Haptics.selection()
            editAttachments(on: id) { $0.updateAttachment(item) { $0.folded = $0.folded == true ? nil : true } }
        case let .color(item, name):
            Haptics.selection()
            editAttachments(on: id) { $0.updateAttachment(item) { $0.color = name } }
        case .front(let item):
            editAttachments(on: id) { $0.bringAttachmentToFront(item) }
        case .remove(let item):
            let kind = source.attachmentList.first(where: { $0.id == item })?.kind
            editAttachments(on: id) { $0.removeAttachment(item) }
            Haptics.tap()
            showToast(kind == .clip ? "Clip removed" : "Note peeled off", symbol: "trash", undo: { model.undo() })
        }
    }

    func addStickyNote() {
        let target = page
        guard target.attachmentList.count < PageAttachment.maxCount else {
            showToast("This page holds as many notes as it can", symbol: "exclamationmark.triangle")
            return
        }
        let count = target.attachmentList.count
        var note = PageAttachment.note(on: target, color: lastNoteColor, seed: count)
        // Each new note lands a little below the last, like a stack being fanned out.
        let offset = Double(count % 6) * 28
        note = note.moved(by: -offset, offset, pageWidth: target.width, pageHeight: target.height)
        editAttachments(on: target.id) { _ = $0.addAttachment(note) }
        Haptics.tap()
        editingAttachment = AttachmentEditTarget(pageID: target.id, attachment: note)
    }

    var lastNoteColor: String {
        model.document.pages.lazy.flatMap(\.attachmentList).last(where: { $0.kind == .note })?.color ?? "Yellow"
    }

    func addClip(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let notebookID = model.document.id, pageID = page.id
        Task { @MainActor in
            defer { if clipPhoto == item { clipPhoto = nil } }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), image.size.width > 0, image.size.height > 0,
                  model.document.id == notebookID,
                  let target = model.document.pages.first(where: { $0.id == pageID }) else {
                showToast("That photo could not be clipped", symbol: "exclamationmark.triangle")
                return
            }
            // Small enough to keep notebooks light, sharp enough for a close look.
            var side: CGFloat = 1400, quality: CGFloat = 0.82
            var bytes = Data()
            for _ in 0..<5 {
                let scale = min(1, side / max(image.size.width, image.size.height))
                let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                bytes = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { _ in
                    image.draw(in: CGRect(origin: .zero, size: size))
                }
                if bytes.count <= PageAttachment.maxImageBytes { break }
                side *= 0.75
                quality = max(0.6, quality - 0.08)
            }
            guard bytes.count <= PageAttachment.maxImageBytes else { return }
            let clip = PageAttachment.clip(on: target, image: bytes, aspect: Double(image.size.width / image.size.height),
                                           seed: target.attachmentList.count)
            var added = false
            editAttachments(on: pageID) { added = $0.addAttachment(clip) }
            if added {
                Haptics.tap()
                showToast("Photo clipped to the page", symbol: "paperclip", undo: { model.undo() })
            } else {
                showToast("This page holds as many clips as it can", symbol: "exclamationmark.triangle")
            }
        }
    }

    func showToast(_ text: String, symbol: String, undo: (() -> Void)? = nil) {
        toast = GrimoireToast(text: text, symbol: symbol, actionTitle: undo == nil ? nil : "Undo", action: undo)
    }

    var workspaceLookupSheets: some View {
        AnyView(workspaceManuscriptSheets)
            .sheet(isPresented: $recognizing) {
                HandwritingPanel28(model: model, pageID: page.id, notebookID: model.document.id)
            }
            .sheet(isPresented: $overview) { overviewPanel }
            .sheet(isPresented: $choosingNotebook) { sendPagesSheet }
            .fullScreenCover(item: $scanning, onDismiss: showScannedPages) { request in
                ScanPagesSheet(model: model, open: request.open) { outcome in
                    scanned = outcome
                    scanning = nil
                }
            }
            .sheet(item: $notebookSetup) { setup in
                CreateNotebookSheet(folders: InterfaceLibrary.folderTree(Array(folders.values)),
                                    initialSpace: setup.space, onCreate: createNotebook)
                    .grimoireHoverHost()
            }
            .sheet(isPresented: $choosingImport, onDismiss: finishImportSelection) {
                NotebookImportSheet(conflict: $backupConflict) { format in
                    importFormat = format
                    choosingImport = false
                }
            }
            .sheet(isPresented: $choosingExport, onDismiss: exportSelection) {
                NotebookExportSheet(document: model.document, pageIndex: pageIndex) { request in
                    pendingExport = request
                    choosingExport = false
                }
            }
            .sheet(isPresented: $replayingPage) {
                InkReplaySheet(page: page)
            }
            .sheet(isPresented: $agingPage, onDismiss: exportSelection) {
                AgedPageSheet(page: page) { look, name, format in
                    let number = pageIndex + 1
                    pendingExport = NotebookExportRequest(format: format, pageRange: number...number, look: look,
                                                          lookName: look.years > 0 ? "in " + name : nil)
                    agingPage = false
                }
            }
            .sheet(isPresented: $choosingPageTemplate) {
                PageTemplateSheet(library: templateLibrary, previous: page,
                                  context: TemplateClock.context(pageNumber: (model.document.pages.firstIndex { $0.id == page.id } ?? 0) + 2,
                                                                 notebook: model.document.title),
                                  insert: { template, values in insertTemplatePage(template, values: values) },
                                  madeCount: { template in pagesMade(from: template) },
                                  updatePages: { template in updatePages(from: template) },
                                  edit: { template in editTemplate(template) },
                                  updateEverywhere: { template in updatePagesEverywhere(from: template) })
                    .grimoireHoverHost()
            }
            .sheet(item: $savingTemplatePage, onDismiss: {
                if let template = replacedTemplate { offeringTemplateUpdate = template }
                replacedTemplate = nil
            }) { source in
                SaveTemplateSheet(library: templateLibrary, page: source) { template, replaced in
                    if replaced { replacedTemplate = template }
                }
            }
            .alert("A page can’t be read",
                   isPresented: Binding(get: { unreadablePDF != nil }, set: { if !$0 { unreadablePDF = nil } }),
                   presenting: unreadablePDF) { failed in
                Button("Import Without It") { unreadablePDF = nil; importSkippingUnreadable(failed) }
                Button("Cancel", role: .cancel) { unreadablePDF = nil }
            } message: { failed in
                Text("Page \(failed.page) of “\(failed.name)” could not be read safely. You can import the other pages, or re-export the PDF and try again. Nothing was changed.")
            }
            .confirmationDialog("A similar book is already in your Library",
                                isPresented: Binding(get: { pendingBookImport != nil }, set: { if !$0 { pendingBookImport = nil } }),
                                titleVisibility: .visible, presenting: pendingBookImport) { pending in
                Button("Open the book in the Library") { openSimilarBook(pending); pendingBookImport = nil }
                Button("Import as another book") { finishBookImport(pending); pendingBookImport = nil }
                Button("Cancel", role: .cancel) { pendingBookImport = nil }
            } message: { pending in
                Text("“\(pending.book.title)” has nearly the same title and author as a book you imported before.")
            }
            .confirmationDialog("Update pages made from this template?",
                                isPresented: Binding(get: { offeringTemplateUpdate != nil }, set: { if !$0 { offeringTemplateUpdate = nil } }),
                                titleVisibility: .visible, presenting: offeringTemplateUpdate) { template in
                let count = pagesMade(from: template)
                if count > 0 {
                    Button("Update \(count) page\(count == 1 ? "" : "s") in this notebook") { updatePages(from: template); offeringTemplateUpdate = nil }
                }
                Button("Update pages in every notebook") { updatePagesEverywhere(from: template); offeringTemplateUpdate = nil }
                Button("Only new pages", role: .cancel) { offeringTemplateUpdate = nil }
            } message: { _ in
                Text("Paper, where text boxes sit and how they look, parts added to the template and linked components follow it. Writing, drawing and field values stay as they are. Undo puts the pages back.")
            }
            .sheet(isPresented: $editingSigils) {
                SigilListSheet(library: sigilLibrary, templates: sigilTemplates, pages: sigilPageChoices).grimoireHoverHost()
            }
            .sheet(item: $editingProperties) { source in
                PagePropertiesSheet(page: source) { properties in
                    guard var updated = model.document.pages.first(where: { $0.id == source.id }) else { return }
                    updated.properties = properties
                    model.execute([.replacePage(updated)])
                }
            }
            .sheet(isPresented: $choosingPaper) {
                AddPaperTemplateSheet(presets: paperPresets,
                                      current: PaperPreset(style: page.paperStyle, spacing: page.paperSpacing),
                                      currentHasImage: page.paperBackground != nil) { preset, image in
                    appendPage(template: preset, image: image)
                }.grimoireHoverHost()
            }
            .sheet(isPresented: $showWritingPresetEditor) {
                WritingPresetEditor(presets: writingPresetsBinding, saveCurrent: saveWritingPreset, apply: applyWritingPreset)
            }
    }

    var workspaceManuscriptSheets: some View {
        AnyView(workspaceConnectionSheets)
            .sheet(isPresented: $showingSetups) {
                PageSetupLibrary(model: model, capture: { name in
                    var pen = currentLayer
                    if activeWritingLayer != nil {
                        pen?.brushSize = sizeDraft
                        if pen?.kind == .vectorInk {
                            var profile = pen?.vectorBrushProfile ?? VectorBrushProfile(name: "Pen", size: sizeDraft, opacity: opacityDraft, pressureGamma: 1, response: 1, pressureEnabled: true)
                            profile.opacity = opacityDraft
                            pen?.vectorBrushProfile = profile
                        }
                        if var brush = activeBrush, pen?.isWritingBrushLayer == true {
                            brush.settings.opacity = opacityDraft
                            pen?.brushDefinition = try? JSONEncoder().encode(brush)
                        }
                    }
                    return ManuscriptSetup(name: name, page: page, pen: pen, color: guidedRGBA.map { Float($0) })
                }, apply: { setup in
                    var updated = page
                    let nib = setup.apply(to: &updated)
                    model.execute([.replacePage(updated)])
                    setToolMode(.write)
                    selected = nib
                    writingLayers[page.id] = nib
                    if let rgba = updated.layers.last?.inkRGBA, rgba.count >= 3 {
                        inkColor = Color(red: Double(rgba[0]), green: Double(rgba[1]), blue: Double(rgba[2]))
                    }
                    if let layer = updated.layers.last, layer.kind == .ink, let alpha = layer.inkRGBA?.last {
                        writingPresetInkOpacity = (nib, Double(alpha))
                    }
                    eraseInk = false
                    smudgeInk = false
                    syncToolControls()
                })
            }
            .sheet(isPresented: $showingOutline) {
                NotebookOutlinePanel(
                    model: model, current: page.id, open: selectPage,
                    openConnections: { category in
                        // Present Connections after the outline sheet has finished closing.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            connectionsCategory = category
                            connected = true
                        }
                    },
                    backToPassage: returnTrail.isEmpty ? nil : {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { returnToPassage() }
                    }
                )
            }
            .sheet(isPresented: $editingRuling) { calligraphyGuideEditor }
            .sheet(isPresented: $editingPageSettings, onDismiss: finishPageSettings) { pageSettingsPanel }
    }

    var calligraphyGuideEditor: some View {
        CalligraphyGuidePanel(draft: page.ruling.flatMap { $0.valid ? $0 : nil } ?? CalligraphyRuling(),
                              penNib: parallelNibWidth) { ruling in
            edit { $0.ruling = ruling }
        }
    }

    var workspaceConnectionSheets: some View {
        AnyView(workspaceEditingSheets)
            .sheet(isPresented: $commandPaletteOpen, onDismiss: {
                let action = pendingCommand
                pendingCommand = nil
                action?()
            }) {
                CommandPaletteView(commands: paletteCommands) { command in
                    // A notebook command from Home or the Library shows the notebook it acts on.
                    let closes = shellPlace != nil && NavigationMap.closesShell(command.id)
                    pendingCommand = { if closes { closeShell() }; command.run() }
                    commandPaletteOpen = false
                }
            }
            .sheet(isPresented: $switching, onDismiss: {
                if searchAfterSwitcher { searchAfterSwitcher = false; searching = true }
            }) {
                QuickSwitcherView(model: model, onOpen: { item in
                    guard model.open(item.notebookID) else { return false }
                    if let pageID = item.pageID { model.execute([.selectPage(pageID)]) }
                    closeShell()
                    return true
                }, onSearchEverything: { text in
                    searchSeed = text
                    searchAfterSwitcher = true
                    switching = false
                })
            }
            .sheet(isPresented: $searching, onDismiss: {
                let action = afterSearch
                afterSearch = nil
                action?()
            }) {
                GlobalSearch28(model: model, initialQuery: searchSeed,
                               openNotebook: library ? nil : model.document.id) { hit in
                    let opened = openSearchResult(hit)
                    if opened { closeShell() }
                    return opened
                }
            }
            .sheet(isPresented: $showingThemes, onDismiss: {
                themesFocus = nil
                let action = afterSearch
                afterSearch = nil
                action?()
            }) {
                ThemesSheet(model: model, focus: $themesFocus,
                            openNotebook: library ? nil : model.document.id) { ref in openThemeItem(ref) }
            }
            .sheet(isPresented: $connected, onDismiss: revealLinkedObject) {
                ConnectionsPanel(model: model, pageID: page.id, openPage: followPage, onOpenObject: followObject,
                                 onOpenSource: openQuoteSource, requestedCategory: $connectionsCategory).grimoireHoverHost()
            }
            .sheet(isPresented: $assetsOpen) {
                ReusableAssetsPanel(model: model, pageID: page.id, selected: active, onInsert: { selected = $0 })
                    .grimoireHoverHost()
            }
    }

    var workspaceEditingSheets: some View {
        AnyView(workspaceSelectionEvents)
            .sheet(isPresented: $showWritingBrushSettings) { writingBrushSettings }
            .onChange(of: model.document.id) { _, _ in resetWorkspaceForNotebook() }
            .sheet(isPresented: $editingVectorHandles) {
                if let original = lassoOriginal {
                    VectorHandleEditor(layer: original, indices: vectorHandleIndices) { data in
                        guard currentLayer == original else { return }
                        updateLayer(original.id) { $0.payload = data }
                        clearLasso()
                    }
                }
            }
            .sheet(item: $adjustmentLayer) { target in
                let original = adjustmentOriginal ?? target
                ImageAdjustmentPanel(layer: target, convertsLayer: original.kind != .image) { data in
                    guard LayerTree.find(page.layers, original.id) == original else { return }
                    if original.kind == .image {
                        updateLayer(original.id) { $0.payload = data }
                    } else {
                        var flat = target
                        flat.payload = data
                        edit { p in LayerTree.edit(&p.layers, original.id) { $0 = flat } }
                        selected = original.id
                    }
                }
            }
            .sheet(item: $fillReference) { reference in
                ReferenceFillPanel(page: page, reference: reference, ink: inkColor) { data, above in
                    guard LayerTree.find(page.layers, reference.id) == reference else { return }
                    let fill = DomainLayer(name: reference.name + " fill", kind: .image, payload: data)
                    edit { page in
                        LayerTree.siblings(&page.layers, reference.id) { siblings, index in
                            siblings.insert(fill, at: above ? index + 1 : index)
                        }
                    }
                    selected = fill.id
                    soloLayer = nil
                }
            }
            .sheet(item: $maskEditor) { layer in
                PaintMaskPanel(page: page, original: layer) { data in
                    guard currentLayer == layer else { return }
                    updateLayer(layer.id) { $0.maskPNG = data }
                }
            }
    }

    var workspaceSelectionEvents: some View {
        AnyView(workspaceNotebookSheets)
            .onChange(of: page.id) { _, _ in resetWorkspaceForPage() }
            .onChange(of: active) { _, next in updateWorkspaceSelection(next) }
            .onChange(of: currentLayer?.brushSize) { _, _ in syncSize() }
            .onChange(of: currentLayer?.brushDefinition) { _, _ in
                if toolMode == .write { syncToolControls() }
            }
    }

    var workspaceNotebookSheets: some View {
        AnyView(workspaceSceneEvents)
            .sheet(isPresented: $notebookTools) { notebookToolsPanel }
            .sheet(isPresented: $restoreHistory) { historyPanel }
            .sheet(isPresented: $backupSheet, onDismiss: cleanupBackupExport) {
                if let folder = backupFolder {
                    BackupExportPicker(url: folder, onSaved: {
                        lastBackup = Date().timeIntervalSince1970
                        Haptics.success()
                        if backupLeftOut.isEmpty {
                            showToast("Backup saved", symbol: "externaldrive.badge.checkmark")
                        } else {
                            showToast("Backup saved without \(backupLeftOut.joined(separator: ", ")), which can't be read.",
                                      symbol: "externaldrive.badge.exclamationmark")
                        }
                    }, onFinished: { backupSheet = false })
                }
            }
    }

    var workspaceSceneEvents: some View {
        AnyView(workspaceLayout)
            // The previous snapshot carries the old page even after the model has switched.
            // Save on transitions only. Slider movements and Pencil lifts stay in memory.
            .onChange(of: writingPlace) { previous, next in
                guard previous?.key != next?.key else { return }
                saveWritingPlace(previous)
                if previous != nil {
                    beforeWritingZoom = nil
                    if writingMode && writingWindowOwner != writingPlaceKey { restoreWritingPlace() }
                }
            }
            .onDisappear { saveWritingPlace(writingPlace) }
            .onChange(of: hasWorkspacePanel) { _, visible in
                if !visible { panelPlacement = .toolbar }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase != .active else { UserDefaults.standard.set(true, forKey: SessionGuard.openKey); return }
                if panelPlacement.isContextual { closePanels() }
                saveWritingPlace(writingPlace)
                rememberPassagePosition()
                model.penDown = false
                // A clean move to the background: the next launch has nothing to explain (KAN-76).
                if model.save() && phase == .background { UserDefaults.standard.set(false, forKey: SessionGuard.openKey) }
            }
    }

    /// Hardware keyboard shortcuts (GRI-1104). They are listed when ⌘ is held. No single-letter
    /// keys, so typing in a field never triggers them; undo and redo pause while a panel is open.
    /// What each key command does here (KAN-129): the actions and conditions the hidden
    /// shortcut buttons had (KAN-92), now run from the scene's menus (WorkspaceCommands.swift).
    func runKeyCommand(_ id: String) {
        switch id {
        case "edit.undo": model.undo()
        case "edit.redo": model.redo()
        case "edit.copy": copySelection()
        case "edit.cut": copySelection(cut: true)
        case "edit.paste": pasteClip()
        case "edit.duplicate": duplicateSelection()
        case "page.previous": navigate(-1)
        case "page.next": navigate(1)
        case "page.add": newPage()
        case "page.today": openTodayPage()
        case "notebook.goto": closePanels(); switching = true
        case "notebook.search": closePanels(); searchSeed = ""; searching = true
        case "app.palette", "app.palette-k": closePanels(); commandPaletteOpen = true
        case "notebook.export": closePanels(); choosingExport = true
        case "notebook.library": openLibrary()
        case "shell.next-space": switchToNextSpace()
        case "app.settings": closePanels(); settingsOpen = true
        case "page.only": focus.toggle()
        case "page.show-toolbar": focus = false
        default: break
        }
    }

    func keyCommandEnabled(_ id: String) -> Bool {
        // Keys that change the page wait while Home or the Library covers it.
        if shellPlace != nil && !KeyCommandMap.worksInShell(id) { return false }
        switch id {
        case "edit.undo": return model.history.canUndo && !hasWorkspacePanel
        case "edit.redo": return model.history.canRedo && !hasWorkspacePanel
        case "edit.copy", "edit.cut", "edit.paste": return !(hasWorkspacePanel && !transforming)
        case "edit.duplicate": return canEditSelection
        case "page.previous": return pageIndex > 0
        case "page.next": return pageIndex + 1 < model.document.pages.count
        case "page.show-toolbar": return focus
        default: return true
        }
    }

    var workspaceLayout: some View {
        VStack(spacing: 0) {
            // While reading, the book has its own floating controls and the notes their own bar.
            if !focus && readingBookID == nil { AnyView(workspaceHeader) }
            AnyView(workspacePageArea)
                .overlay(alignment: .bottomLeading) {
                    if !welcomeSeen && !focus { AnyView(WelcomeCard(dismiss: { welcomeSeen = true }, onTour: { showingTour = true }).padding(ReleaseAppearance.Spacing.inset)) }
                }
                .grimoireToast($toast)
        }
        .focusedSceneValue(\.workspaceCommands, WorkspaceCommandActions(run: runKeyCommand, isEnabled: keyCommandEnabled))
        .onChange(of: page.id) { _, _ in endHighlighter() }
        .onChange(of: referenceWindowPhoto) { _, item in openReferenceWindow(item) }
        .onChange(of: clipPhoto) { _, item in addClip(item) }
        .sheet(item: $editingTextBox) { target in
            if let source = model.document.pages.first(where: { $0.id == target.pageID }),
               let layer = LayerTree.find(source.layers, target.layerID) {
                TextBoxEditor(text: layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? "",
                              style: layer.textBox ?? TextBoxStyle.standard(on: source),
                              pageWidth: source.width,
                              openInBook: layer.bookLink.map { link -> () -> Void in { openQuoteSource(link) } },
                              note: layer.indexText == true ? "The index writes this list and rewrites it when it refreshes. Change what it lists with Edit on the index banner; the box's size and place are yours." : nil) { text, style in
                    guard var updated = model.document.pages.first(where: { $0.id == target.pageID }),
                          LayerTree.edit(&updated.layers, target.layerID, { $0.payload = Data(text.utf8); $0.textBox = style }) else { return }
                    model.execute([.replacePage(updated)])
                }
            }
        }
        .sheet(isPresented: $showingWhatsNew) { WhatsNewView() }
        .sheet(isPresented: $editingSpaces) { SpacesSheet(model: model, chosen: $shellSpaceName) }
        .sheet(isPresented: $showingTour) { FeatureTourView() }
        .sheet(isPresented: $showingCalendar) {
            MoonCalendarView(model: model, templates: templateLibrary.load(),
                             open: { address in if followPage(address) { closeShell() } }, newPage: { template, day in closeShell(); newCalendarPage(template, on: day) })
        }
        .sheet(isPresented: $showingActions) {
            ActionItemsView(model: model, open: { address in if followPage(address) { closeShell() } })
        }
        .sheet(isPresented: $showingReview) {
            WeeklyReviewView(model: model, open: { address in if followPage(address) { closeShell() } },
                             addPage: { name, text in addNotesPages([text], name: name, properties: nil) })
        }
        .sheet(isPresented: $showingFigures) {
            SacredGeometrySheet { options, millimetres in addSacredFigure(options, millimetres: millimetres) }
        }
        .sheet(isPresented: $showingCorrespondences, onDismiss: { correspondenceTable = nil }) {
            CorrespondenceTablesView(
                library: CorrespondenceLibrary(notebooks: model.root),
                openTable: correspondenceTable,
                currentPage: PageAddress(notebookID: model.document.id, pageID: page.id),
                currentPageName: page.name.isEmpty ? "this page" : page.name,
                pageName: { address in model.snapshot(address.notebookID)?.pages.first { $0.id == address.pageID }?.name },
                open: { address in if followPage(address) { closeShell() } })
        }
        .sheet(isPresented: $showingContents) {
            ContentsSheet(contents: NotebookContents(model.document), current: page.id,
                          open: { id in showingContents = false; selectPage(id) },
                          insertPage: { showingContents = false; insertContentsPage() })
        }
        .sheet(item: $editingAttachment) { target in
            AttachmentEditor(original: target.attachment, onSave: { updated in
                editAttachments(on: target.pageID) { $0.updateAttachment(updated.id) { $0 = updated } }
            }, onDelete: {
                handleAttachment(.remove(target.attachment.id), on: target.pageID)
            }, onFront: {
                editAttachments(on: target.pageID) { $0.bringAttachmentToFront(target.attachment.id) }
            })
        }
        .ignoresSafeArea(.container, edges: focus ? .all : [])
        // Fill the home-indicator inset with the desk color; content stays in the safe area.
        .background(Color(uiColor: ReleaseAppearance.desk).ignoresSafeArea())
        .onChange(of: focus) { _, active in
            if active && !focusHintSeen { showFocusHint = true; focusHintSeen = true }
        }
        .alert("Page only", isPresented: $showFocusHint) {
            Button("Continue") {}
        } message: { Text("Hold two fingers on the page to turn pages, add a page, or show the toolbar.") }
        .confirmationDialog("Page controls", isPresented: $pageOnlyMenu) {
            Button("Previous page") { navigate(-1) }.disabled(pageIndex == 0)
            Button("Next page") { navigate(1) }.disabled(pageIndex + 1 >= model.document.pages.count)
            Button("Add page") { newPage() }
            Button("Show toolbar") { focus = false }
            Button("Cancel", role: .cancel) {}
        }
        .accessibilityAction(.escape) {
            if focus { focus = false }
        }
        .statusBarHidden(focus)
        .persistentSystemOverlays(focus ? .hidden : .automatic)
    }

    var workspaceHeader: some View {
        VStack(spacing: 0) {
            AnyView(workspaceToolbar)
            Divider()
        }
    }

    var workspacePageArea: some View {
        GeometryReader { geometry in
            if let bookID = readingBookID, !focus || notesOpen {
                #if targetEnvironment(simulator)
                let limited = UserDefaults.standard.bool(forKey: "grimoire.uitest.limitedReading")
                let size = CGSize(width: limited ? min(768, geometry.size.width) : geometry.size.width,
                                  height: geometry.size.height)
                AnyView(readingArea(bookID, in: size)).frame(width: size.width, height: size.height)
                #else
                AnyView(readingArea(bookID, in: geometry.size))
                #endif
            } else {
                AnyView(notebookPageArea(in: geometry))
            }
        }
    }

    func notebookPageArea(in geometry: GeometryProxy) -> some View {
        Group {
            let docked = layers && dockLayersInLandscape && !focus &&
                geometry.size.width >= 980 && geometry.size.width > geometry.size.height
            HStack(spacing: 0) {
                let hasRailSpace = toolMode != .write || geometry.size.width >= 980
                let showsPages = showPageRail && !focus && horizontalSizeClass == .regular && hasRailSpace
                if showsPages && docked { AnyView(pageRail) }
                AnyView(workspaceCanvas)
                if showsPages && !docked { AnyView(pageRail) }
                if docked {
                    Divider()
                    AnyView(layerPanel).frame(width: 320).background(ReleaseAppearance.panel)
                }
                if pageCardDocked(width: geometry.size.width, layersDocked: docked) {
                    Divider()
                    AnyView(pageCard).frame(width: Self.pageCardWidth).background(ReleaseAppearance.panel)
                }
            }
            .overlay(alignment: .topTrailing) {
                if pageCardOpen && !focus && !pageCardDocked(width: geometry.size.width, layersDocked: docked) && !hasWorkspacePanel {
                    floatingPageCard(in: geometry.size)
                }
            }
            .overlay(alignment: .topTrailing) { if !focus { AnyView(workspacePanelOverlay(dockedLayers: docked)) } }
            .overlay { if hoverPreviews && hoverPreview != nil { AnyView(hoverPreviewOverlay(in: geometry.size)) } }
        }
    }

    var showsWritingPrompt: Bool {
        !focus && toolMode == .write && activeWritingLayer == nil && !precisionMode && !transforming && !pickingColor
    }

    var showsDrawingControls: Bool {
        !focus && toolMode == .draw && showSidebar && !precisionMode
    }

    var workspaceCanvas: some View {
        ZStack {
            AnyView(workspaceCanvasContent)
                .allowsHitTesting(!model.following)
                .onDrop(of: NotebookDrag.dropTypes, isTargeted: nil) { providers, location in
                    guard !model.following else { return false }
                    let origin = canvasOrigin
                    let point = CGPoint(x: origin.x + location.x, y: origin.y + location.y)
                    return NotebookDrag.load(providers) { payload in receiveDrop(payload, at: point) }
                }
                .background {
                    GeometryReader { area in
                        Color.clear
                            .onAppear { canvasOrigin = area.frame(in: .global).origin }
                            .onChange(of: area.frame(in: .global).origin) { _, origin in canvasOrigin = origin }
                    }
                }
                .overlay(alignment: .top) {
                    if model.following {
                        FollowingBanner { model.editHere() }.padding(.top, ReleaseAppearance.Spacing.control)
                    } else if !focus, let query = page.indexQuery {
                        PageIndexBanner(count: PageIndex.rows(model.document, query, excluding: page.id).count,
                                        open: { listingIndex = true },
                                        edit: { editingIndex = IndexEdit(pageID: page.id) })
                            .padding(.top, ReleaseAppearance.Spacing.control)
                    } else if !focus, let swatches = page.swatches {
                        SwatchBookBanner(count: swatches.count, full: SwatchBook.isFull(page),
                                         choose: { choosingSwatch = true }, addPage: { addSwatchPage() })
                            .padding(.top, ReleaseAppearance.Spacing.control)
                    }
                }
            if showsDrawingControls {
                AnyView(workspaceDrawingControls)
            }
            if showsWritingPrompt {
                AnyView(workspaceWritingPrompt)
            }
            if !focus && pickingColor { AnyView(workspaceColorPrompt) }
            VStack { AnyView(pencilDialReadout); Spacer() }.allowsHitTesting(false)
            if drawingCommand && !focus { VStack { AnyView(commandBanner); Spacer() } }
            else if editingTemplate != nil && !focus { VStack { AnyView(templateEditBanner); Spacer() } }
            if showsToolIsland {
                GeometryReader { area in AnyView(toolIsland(in: area.size)) }
                    .modifier(WritingToolVisibility(contact: toolContact, enabled: hideToolsWhileWriting))
            }
            if !focus, floatingReference, let data = page.referenceImage, let image = UIImage(data: data) {
                AnyView(floatingReferencePanel(image))
            }
            if templateUpdateTotal != nil { AnyView(templateUpdateOverlay) }
        }
    }

    @ViewBuilder
    var workspaceCanvasContent: some View {
        if !focus && precisionMode {
            AnyView(precisionWorkspace)
        } else if !focus && writingMode {
            AnyView(writingWorkspace)
        } else if !focus && spreadMode {
            AnyView(spreadCanvas)
        } else if !focus && continuous {
            AnyView(continuousCanvas)
        } else {
            AnyView(editableCanvas(page, embedded: false))
        }
    }

    var workspaceToolControlsSheet: some View {
        NavigationStack {
            Form {
                // Sliders in a Form hide their labels, so each gets a visible name and value.
                ManuscriptSection("Stroke") {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("Size") {
                            Text("\(toolSize.formatted(.number.precision(.fractionLength(0...1)))) pt")
                                .monospacedDigit()
                        }
                        Slider(value: sizeFraction, in: 0...1, onEditingChanged: commitToolSize) {
                            Text("Size")
                        }
                        .accessibilityValue("\(toolSize.formatted(.number.precision(.fractionLength(0...2)))) points")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(smudgeInk ? "Strength" : "Opacity") {
                            Text("\(Int((toolOpacity * 100).rounded()))%").monospacedDigit()
                        }
                        Slider(value: toolOpacityBinding, in: 0.01...1) {
                            Text(smudgeInk ? "Strength" : "Opacity")
                        }
                    }
                }
                .listRowBackground(ReleaseAppearance.panel)
                Section {
                    Toggle("Show painting controls on canvas", isOn: $showSidebar)
                    if showSidebar {
                        Picker("Painting controls side", selection: $rightControls) {
                            Text("Left").tag(false)
                            Text("Right").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityHint("Choose the side that suits your drawing hand.")
                    }
                } header: {
                    Text("Painting controls").rubricHeading()
                } footer: {
                    Text("A size and opacity rail beside the page while painting.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                if let brush = toolBrush {
                    ManuscriptSection("Brush") {
                        HStack(spacing: 12) {
                            BrushSwatch(source: .native(brush), width: min(toolSize, 18), opacity: toolOpacity,
                                        placeholder: Image(systemName: "paintbrush.pointed"))
                                .frame(width: 96, height: 40)
                                .accessibilityHidden(true)
                            Text(brush.name).manuscriptText(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                        Button("Brush Library and Studio", systemImage: "paintbrush.pointed") {
                            showingToolControls = false
                            // Open the panel once the sheet has closed.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { openBrushLibrary(for: toolMode) }
                        }
                    }
                }
            }
            .manuscriptList()
            .navigationTitle("Tool controls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showingToolControls = false }.fontWeight(.semibold) }
        }
        .presentationDetents([.medium, .large])
    }

    func commitToolSize(_ editing: Bool) {
        guard !editing, !eraseInk, !smudgeInk, let id = active else { return }
        updateLayer(id) { $0.brushSize = sizeDraft }
    }

    var workspaceDrawingControls: some View {
        GeometryReader { geometry in
            let panelHeight: Double = eraseInk && eraserBrush != nil ? 560 : 510
            if Double(geometry.size.height) >= panelHeight && !dynamicTypeSize.isAccessibilitySize {
                let center = ToolInteraction.sidebarCenter(
                    height: Double(geometry.size.height), panelHeight: panelHeight, fraction: sidebarPosition
                )
                sideControls
                    .frame(maxWidth: .infinity, alignment: rightControls ? .trailing : .leading)
                    .padding(.horizontal, ReleaseAppearance.Spacing.small)
                    .position(x: geometry.size.width / 2, y: CGFloat(center))
            } else {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    notebookControls
                }
            }
        }
    }

    var workspaceWritingPrompt: some View {
        let hasLayer = WorkspaceToolMode.writingLayer(in: page.layers, preferred: nil) != nil
        let title = hasLayer ? "Select writing layer" : "Add writing layer"
        return VStack {
            Button(title, systemImage: "pencil.line") { activatePen() }
                .grimoirePrimaryButton()
                .controlSize(.large)
            Spacer(minLength: 0)
        }
        .padding(ReleaseAppearance.Spacing.control)
    }

    var workspaceColorPrompt: some View {
        VStack {
            HStack {
                Text("Tap the page to sample a color")
                    .manuscriptText(.subheadline)
                Button { pickingColor = false } label: {
                    Text("Cancel")
                        .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
            .foregroundStyle(ReleaseAppearance.ink)
            .background(ReleaseAppearance.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(ReleaseAppearance.border))
            Spacer(minLength: 0)
        }
        .padding(ReleaseAppearance.Spacing.control)
        .accessibilityAction(.escape) { pickingColor = false }
    }

    var hasWorkspacePanel: Bool {
        studio || layers || pages || colors || transforming || quickActions || actionsSection != nil
    }

    func workspacePanelOverlay(dockedLayers: Bool) -> some View {
        GeometryReader { geometry in
            if hasWorkspacePanel && !dockedLayers {
                ZStack(alignment: .topTrailing) {
                    // A tap outside a browser dismisses it. Lasso still receives canvas input.
                    if !transforming {
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { closePanels() }
                            .accessibilityHidden(true)
                    }
                    AnyView(presentedWorkspacePanel(in: geometry.size))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .background(PencilMenuReference(coordinates: quickMenuCoordinates).allowsHitTesting(false))
    }

    @ViewBuilder
    func presentedWorkspacePanel(in available: CGSize) -> some View {
        let width = max(1, available.width - 16)
        let height = max(1, available.height - 16)
        if quickActions {
            let size = CGSize(width: min(276, width), height: min(184, height))
            WorkspaceFloatingPanel(size: size, opacity: effectiveMenuOpacity, content: AnyView(squeezeMenu))
                .position(panelPlacement.center(available: available, panel: size))
        } else if let section = actionsSection {
            let maxHeight: CGFloat = section == .notebook ? 510 : (section == .view ? 500 : 320)
            let size = CGSize(width: min(344, width), height: min(maxHeight, height))
            WorkspaceFloatingPanel(size: size, opacity: effectiveMenuOpacity, content: AnyView(actionsPanel(section)))
                .position(PencilPanelPlacement.toolbarLeft.center(available: available, panel: size))
        } else {
            let maxWidth: CGFloat = studio ? 560 : (pages ? 510 : (layers ? 400 : 350))
            // The colour panel shows its wheel, starter palette and recent colours without
            // scrolling where the screen has room; scrolling it drags the wheel instead.
            let tallest: CGFloat = studio ? 620 : (colors ? 700 : 510)
            let size = CGSize(width: min(maxWidth, width), height: min(tallest, height))
            let opacity = studio || layers || pages ? 1 : effectiveMenuOpacity
            WorkspaceFloatingPanel(size: size, opacity: opacity, content: AnyView(workspacePanelContent))
                .position(panelPlacement.center(available: available, panel: size))
        }
    }

    @ViewBuilder
    var workspacePanelContent: some View {
        if studio {
            workspaceBrushLibrary
        } else if layers {
            layerPanel
        } else if colors {
            colorPanel
        } else if transforming {
            transformPanel
        } else {
            pagePanel
        }
    }

    var workspaceBrushLibrary: BrushLibraryView {
        let mode = brushLibraryMode ?? toolMode
        let vectorPenAction: (() -> Void)? = mode == .draw && !eraseInk && !smudgeInk ? {
            setToolMode(.draw)
            useVectorPen()
        } : nil
        let presets = mode == .write ? writingPresets.filter { $0.pinned && $0.brushID != nil } : []
        let onSavePreset: (() -> Void)? = toolMode == .write && mode == .write ? openWritingPresetEditor : nil
        let brushSelected = activeBrush != nil
        return BrushLibraryView(onUse: useLibraryBrush, onClose: { closePanels() }, onVectorInk: vectorPenAction,
                                activeKey: brushLibraryActiveKey, activeBrushName: brushLibraryActiveName,
                                writingPresets: presets, activeWritingPresetID: presets.first(where: matchesWritingPreset)?.id,
                                onApplyWritingPreset: applyWritingPreset, onSaveWritingPreset: onSavePreset,
                                previewSize: brushSelected ? sizeDraft : nil,
                                previewOpacity: brushSelected ? opacityDraft : nil)
    }

    func cleanupBackupExport() {
        if let folder = backupFolder { try? FileManager.default.removeItem(at: folder) }
        backupFolder = nil
    }

    func resetWorkspaceForPage() {
        pickingColor = false
        if panelPlacement.isContextual { closePanels() }
        activeWritingPresetID = nil
        selected = nil
        soloLayer = nil
        collapsedGroups = []
        clearLasso()
        if toolMode == .write {
            selectWritingLayer()
        } else {
            selected = drawLayers[page.id]
            syncToolControls()
        }
    }

    func updateWorkspaceSelection(_ next: UUID?) {
        if toolMode == .draw {
            drawLayers[page.id] = next
        } else if let writingLayer = activeWritingLayer {
            writingLayers[page.id] = writingLayer
        }
        clearLasso()
        if currentLayer?.kind == .vector || currentLayer?.kind == .vectorInk { pixelMode = false }
        if currentLayer?.brushDefinition == nil { smudgeInk = false }
        if toolMode == .draw && currentLayer?.kind == .vectorInk && currentLayer?.vectorBrushProfile == nil {
            selectedBrushKey = "vector:pen"
        }
        syncToolControls()
    }

    func resetWorkspaceForNotebook() {
        pendingRecognition = nil
        activeWritingPresetID = nil
        writingPresetInkOpacity = nil
        bookmarksOnly = false
        writingBrushCache = nil
        writingBrushArchive = nil
        closePanels()
        selected = nil
        soloLayer = nil
        collapsedGroups = []
        liveBrush = nil
        selectedBrushKey = nil
        eraseInk = false
        smudgeInk = false
        scrollPage = page.id
        restoreNotebookLayout()
        resumeTemplateEdit(announce: true)
    }

    func openImportChooser() {
        importFormat = nil
        choosingImport = true
    }

    func finishImportSelection() {
        if let importFormat { openFileImport(importFormat) }
    }

    func openFileImport(_ format: NotebookImportFormat) {
        importFormat = format
        importing = true
    }

    func handleWorkspaceImport(_ result: Result<URL, Error>) {
        defer { importFormat = nil }
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                guard model.save() else { return }
                let waiting = PortableBackup.notDownloaded(url)
                guard waiting == 0 else {
                    // Restoring now would pass over the files that are still in iCloud (KAN-59).
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                    model.status = "Nothing was restored yet: \(waiting) of this backup's files are still in iCloud. In Files, touch and hold the backup folder and choose Download Now, then import it again."
                    statusAlert = true
                    return
                }
                model.status = try PortableBackup.restore(
                    from: url, notebooks: model.root, archives: BrushArchiveStore.standard.folder,
                    brushes: NativeBrush.folder, preferences: UserDefaults.standard, conflict: backupConflict
                )
                DeskStore.shared.reload()
                Correspondences.current = CorrespondenceLibrary(notebooks: model.root).load()
                model.refresh()
                model.synchronizeAssets()
            } else {
                let data = try Data(contentsOf: url)
                let name = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension.lowercased()
                if ext == "epub" || (importFormat == .book && ext == "pdf") {
                    importBook(data, name: name, isPDF: ext == "pdf")
                    library = false
                    return
                }
                switch ext {
                case "svg": try importSVG(data, name: name)
                case "pdf":
                    if let page = model.importPDF(data, title: name) {
                        unreadablePDF = UnreadablePDFImport(data: data, name: name, asBook: false, page: page)
                        library = false
                        return
                    }
                default: model.importData(data)
                }
            }
            library = false
            statusAlert = true
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain && failure.code == NSUserCancelledError { return }
            model.status = error.localizedDescription
            statusAlert = true
        }
    }

}
