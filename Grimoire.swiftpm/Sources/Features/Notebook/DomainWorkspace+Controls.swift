import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Transform panel, side controls and library, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var transformPanel:some View {
        ScrollView{VStack(alignment:.leading,spacing:12){
            HStack{Text("Transform").manuscriptText(.headline);Spacer();Button("Done"){closePanels()}}
            Picker("Selection",selection:$lassoMode){Text("Layer").tag(false);Text("Lasso").tag(true)}.pickerStyle(.segmented).onChange(of:lassoMode){_,_ in clearLasso()}
            if let l=currentLayer{Text(l.name).manuscriptText(.subheadline)}
            if lassoMode {
                Button("Paste", systemImage: "doc.on.clipboard") { pasteClip() }.buttonStyle(.bordered)
                Toggle("Pixel selection",isOn:$pixelMode).disabled(currentLayer?.kind == .vectorInk || currentLayer?.kind == .vector).onChange(of:pixelMode){_,_ in clearLasso()}
                if pixelMode {Text("Full-resolution pixel copy; original drawing retained as a hidden layer.").manuscriptText(.caption)}
                Text(lassoMessage).manuscriptText(.caption)
                if lassoRegion != nil {
                    if !pixelMode {Text("Selected elements: \(lassoCount)").manuscriptText(.caption);selectionActions}
                    Text("Scale: \(Int(lassoTransform.scale*100))%")
                    Slider(value:$lassoTransform.scale,in:0.1...3).accessibilityLabel(Text("Scale"))
                    Text("Rotation: \(Int(lassoTransform.rotation))°")
                    Slider(value:$lassoTransform.rotation,in:-180...180).accessibilityLabel(Text("Rotation"))
                    HStack{Button("Apply"){applyLasso()}.grimoirePrimaryButton();Button("Clear"){clearLasso()}.buttonStyle(.bordered)}
                    Button("Reset movement"){lassoTransform=LassoTransform()}
                    if !pixelMode && (currentLayer?.kind == .vectorInk || currentLayer?.kind == .vector) {
                        Button("Edit vector handles"){editingVectorHandles=true}.disabled(lassoTransform != LassoTransform() || vectorHandleIndices.isEmpty)
                    }
                    if !pixelMode && currentLayer?.kind == .vectorInk {
                        Divider();Text("Vector stroke style").manuscriptText(.subheadline).fontWeight(.semibold)
                        Text("Width: \(Int(vectorWidthScale*100))%").manuscriptText(.caption)
                        Slider(value:$vectorWidthScale,in:0.1...3).accessibilityLabel(Text("Width"))
                        Button("Apply width"){applyVectorStyle(recolor:false)}.disabled(lassoTransform != LassoTransform())
                        ColorPicker("Stroke color",selection:$vectorStyleColor,supportsOpacity:true)
                        Button("Apply color"){applyVectorStyle(recolor:true)}.disabled(lassoTransform != LassoTransform())
                    }
                }
            } else if let l=currentLayer {
                Text("Drag on the canvas to move the selected layer.").manuscriptText(.caption)
                Text("Scale");Slider(value:transformBinding(l,\.scale),in:0.1...3).accessibilityLabel(Text("Scale"))
                Text("Rotation");Slider(value:transformBinding(l,\.rotation),in:-180...180).accessibilityLabel(Text("Rotation"))
                Button("Reset transform"){updateLayer(l.id){$0.transform=nil}}
            }
        }.padding(ReleaseAppearance.Spacing.inset)}
    }
    func transformBinding(_ l:DomainLayer,_ key:WritableKeyPath<LayerTransform,Double>)->Binding<Double>{Binding(get:{(currentLayer?.transform ?? LayerTransform())[keyPath:key]},set:{v in updateLayer(l.id){var t=$0.transform ?? LayerTransform();t[keyPath:key]=v;$0.transform=t}})}
    var brushLibraryActiveKey: String? {
        if eraseInk { return toolMode == .write ? writingEraserKey : eraserBrushKey }
        if smudgeInk { return smudgeBrushKey }
        if toolMode == .draw { return selectedBrushKey }
        guard let record = writingBrushArchive, currentLayer?.brushDefinition == record.definition else { return nil }
        return record.key
    }

    var brushLibraryActiveName: String? {
        if eraseInk { return activeEraserBrush?.name ?? "Round eraser" }
        if smudgeInk { return smudgeBrush?.name ?? activeBrush?.name }
        if currentLayer?.kind == .vectorInk { return currentLayer?.vectorBrushProfile?.name ?? "Vector pen" }
        return activeBrush?.name
    }

    var activeBrush: NativeBrush? {
        guard let layer = currentLayer, layer.kind == .raster, let data = layer.brushDefinition else { return nil }
        if toolMode == .write {
            guard layer.isWritingBrushLayer else { return nil }
            if let cached = writingBrushCache, cached.definition == data { return cached.brush }
            return try? NativeBrush.decode(data)
        }
        return liveBrush ?? (try? NativeBrush.decode(data))
    }
    var controlRange: BrushControlRange { eraseInk ? (eraserBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil)) : (toolBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil)) }
    var sizeFraction: Binding<Double> { Binding(get:{controlRange.fraction(toolSize)},set:{v in let value=controlRange.value(v);if eraseInk{eraserSize=value}else if smudgeInk{smudgeSize=value}else{sizeDraft=value}}) }
    var sideControls:some View { VStack(spacing:6){
        Image(systemName:"line.3.horizontal").font(.grimoireSymbol(.caption2)).frame(width:44,height:44).foregroundStyle(ReleaseAppearance.inkMuted).grimoireTip("Move sidebar").gesture(DragGesture().onChanged{_ in}.onEnded{v in sidebarPosition=ToolInteraction.movedSidebar(sidebarPosition,delta:Double(v.translation.height))})
        Text(scraping ? "Knife" : eraseInk ? "Eraser" : (smudgeInk ? "Smudge":"Size")).manuscriptText(.caption)
        if eraseInk && eraserBrush != nil {tool("circle", "Use round eraser") { eraserBrush = nil; eraserBrushKey = nil }}
        Slider(value:sizeFraction,in:0...1,onEditingChanged: commitToolSize).frame(width:126,height:44).rotationEffect(.degrees(-90)).frame(width:44,height:126).grimoireTip("Brush size")
        Text("\(Int((controlRange.fraction(toolSize)*100).rounded()))%").manuscriptText(.caption).monospacedDigit().accessibilityValue("\(toolSize.formatted(.number.precision(.fractionLength(0...2)))) points")
        Text(smudgeInk ? "Strength":"Opacity").manuscriptText(.caption)
        Slider(value:toolOpacityBinding,in:0.01...1).frame(width:100,height:44).rotationEffect(.degrees(-90)).frame(width:44,height:100).grimoireTip("Brush opacity")
        Text("\(Int(toolOpacity*100))%").manuscriptText(.caption).monospacedDigit()
        Divider().frame(width:30)
        tool("arrow.uturn.backward","Undo"){model.undo()}.disabled(!model.history.canUndo)
        tool("arrow.uturn.forward","Redo"){model.redo()}.disabled(!model.history.canRedo)
        Menu{Button("Paint"){closePanels();add(.raster)};Button("Vector ink"){closePanels();add(.vectorInk)};Button("PencilKit handwriting"){closePanels();add(.ink)};Button("Image"){closePanels();add(.image);panelPlacement = rightControls ? .toolbar : .toolbarLeft;layers=true;layerDetails=true};Button("Text"){closePanels();add(.text)};Button("Geometry"){closePanels();add(.geometry);panelPlacement = rightControls ? .toolbar : .toolbarLeft;layers=true;layerDetails=true};Button("Vector"){closePanels();add(.vector)}}label:{Image(systemName:"plus").frame(width:36,height:36)}.grimoireTip("Insert")
    }.padding(.vertical,ReleaseAppearance.Spacing.control).frame(width:50).background(ReleaseAppearance.panel.opacity(effectiveMenuOpacity),in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.card)).overlay(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border).allowsHitTesting(false)).shadow(color:.black.opacity(0.10),radius:4,y:2) }
    func syncToolControls() {
        if toolMode == .write, let layer = currentLayer, layer.isWritingBrushLayer,
           let definition = layer.brushDefinition, writingBrushCache?.definition != definition {
            writingBrushCache = (definition, try? NativeBrush.decode(definition))
        }
        syncSize()
        let inkOpacity = writingPresetInkOpacity.flatMap { $0.layer == active ? $0.opacity : nil }
        opacityDraft = inkOpacity ?? currentLayer?.vectorBrushProfile?.opacity ?? activeBrush?.settings.opacity ?? 1
    }
    func syncSize(){sizeDraft=currentLayer?.brushSize ?? activeBrush?.settings.size ?? 24; let range=activeBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil);sizeDraft=range.value(range.fraction(sizeDraft))}
    @ViewBuilder func linkedAssetStatus(_ l: DomainLayer) -> some View {
        if let id = l.assetID {
            if model.missingAssets.contains(id) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Linked asset missing", systemImage: "exclamationmark.triangle").manuscriptText(.caption).fontWeight(.semibold)
                    Text("This layer links to an asset that is not in this iPad's asset library, so it no longer receives updates. Its artwork is kept.")
                        .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    Button("Restore asset from this layer", systemImage: "arrow.uturn.backward") { model.restoreMissingAsset(from: l) }
                        .manuscriptText(.caption)
                }
            } else {
                Label("Linked asset", systemImage: "link").manuscriptText(.caption)
            }
        }
    }
    func geometryControls(_ l:DomainLayer)->some View {
        let item=l.payload.flatMap{try? JSONDecoder().decode(GeometryItem.self,from:$0)} ?? GeometryItem()
        func update(_ change:(inout GeometryItem)->Void){updateLayer(l.id){var value=$0.payload.flatMap{try? JSONDecoder().decode(GeometryItem.self,from:$0)} ?? GeometryItem();change(&value);$0.payload=try? JSONEncoder().encode(value)}}
        return VStack(alignment:.leading){Picker("Shape",selection:Binding(get:{item.shape},set:{v in update{$0.shape=v}})){ForEach(["Circle","Rectangle","Triangle","Line"],id:\.self){Text($0)}};Text("Width: \(Int(item.width)) pt (\(PhysicalLength.label(points:item.width)))");Slider(value:Binding(get:{item.width},set:{v in update{$0.width=v}}),in:10...max(10,page.width)).accessibilityLabel(Text("Width"));Text("Height: \(Int(item.height)) pt (\(PhysicalLength.label(points:item.height)))");Slider(value:Binding(get:{item.height},set:{v in update{$0.height=v}}),in:0...max(10,page.height)).accessibilityLabel(Text("Height"));Text("Horizontal position");Slider(value:Binding(get:{item.x},set:{v in update{$0.x=v}}),in:0...page.width).accessibilityLabel(Text("Horizontal position"));Text("Vertical position");Slider(value:Binding(get:{item.y},set:{v in update{$0.y=v}}),in:0...page.height).accessibilityLabel(Text("Vertical position"))}
    }
    func openFromLibrary(_ id: UUID) {
        guard model.open(id) else { statusAlert = true; return }
        if coverOpening && !calmMode && !UIAccessibility.isReduceMotionEnabled {
            let image = model.document.coverImage.flatMap(UIImage.init(data:))
            openingCover = CoverOpening(title: model.document.title, style: ReleaseGallery.coverStyle(id), image: image)
        }
        library = false
        let position = libraryPositions[id]
        readingPosition.pending = position?.pageID == page.id ? position : nil
        readingPosition.surface?.restoreReadingPosition()
    }

    func openNotebookFromGallery(_ id: UUID) {
        if let shellPlace { returnPlace = shellPlace }
        studyResumeRequest = nil
        let preserveReader = keepBookOnSwitch
        openFromLibrary(id)
        guard !library, model.document.id == id, !preserveReader else { return }
        readingBookID = nil
        notesOpen = false
    }

    /// Today's page from Home. Home stays up unless the journal opened, so it never gives way to
    /// some other notebook.
    func openTodayFromHome() {
        let preserveReader = keepBookOnSwitch
        guard openTodayPage() else { statusAlert = true; return }
        if let shellPlace { returnPlace = shellPlace }
        studyResumeRequest = nil
        closeShell()
        guard !preserveReader else { return }
        readingBookID = nil
        notesOpen = false
    }

    /// Validate the source off the main thread before restoring the study layout.
    func resumeStudy(_ id: UUID) {
        openFromLibrary(id)
        guard !library, model.document.id == id, let book = model.document.bookID else { return }
        readingBookID = nil
        notesOpen = false
        let books = BookLibrary(notebooks: model.root)
        let request = UUID()
        studyResumeRequest = request
        Task {
            let available = await Task.detached(priority: .userInitiated) { books.load(book) != nil }.value
            guard studyResumeRequest == request else { return }
            studyResumeRequest = nil
            guard model.document.id == id, !library, model.document.bookID == book, readingBookID == nil else { return }
            guard available else {
                showToast("Your notes are available. Restore the original book from a backup to resume reading.", symbol: "book.closed")
                return
            }
            bookJump = nil
            readingBookID = book
            readingNotesID = id
            notesExpanded = false
            notesOpen = true
        }
    }

    var releaseGallery:some View {ReleaseGallery(model:model,folders:folders,onFolder:{id,name in folderName=name;assignFolder(id)},onOpen:openNotebookFromGallery,onNew:{openNotebookSetup()},onImport:openImportChooser,onSettings:{settingsOpen=true},onRecover:{id in if model.recoverCopy(id){library=false}else{statusAlert=true}},onClose:{library=false},onDuplicate:duplicateFromLibrary,onBackup:{makeBackup()},onNewWindow:supportsMultipleWindows ? { id in openNotebookWindow(id) } : nil,onNewIn:{ space in openNotebookSetup(in: space) },onQuickStart:{ space in quickStart(space) },onBookHit:{ notebook, link in openBookHit(notebook, link) },onStudy: keepBookOnSwitch ? nil : resumeStudy,onTheme:{ name in themesFocus = name; showingThemes = true },embeddedSpace: .some(spaceList.space(shellSpaceName)))}

    /// Home and the Library with the sidebar (KAN-129).
    var shell: some View {
        GrimoireShell(model: model, place: $shellPlace, spaceName: $shellSpaceName, library: AnyView(releaseGallery),
                      run: runPaletteCommand, openNotebook: openNotebookFromGallery,
                      openDeskPage: { address in
                          guard model.books.contains(address.notebookID) || address.notebookID == model.document.id,
                                model.snapshot(address.notebookID)?.pages.contains(where: { $0.id == address.pageID }) == true else {
                              model.status = "This page is unavailable. Its desk reference is still saved."
                              statusAlert = true
                              return
                          }
                          openNotebookFromGallery(address.notebookID)
                          guard shellPlace == nil, model.document.id == address.notebookID else { return }
                          if page.id != address.pageID {
                              readingPosition.pending = nil
                              selectPage(address.pageID)
                              if continuous { scrollPage = address.pageID }
                          }
                      },
                      newNotebook: { space in openNotebookSetup(in: space) },
                      resumeStudy: { id in
                          // A book kept open across notebooks stays open: just switch notebooks.
                          if keepBookOnSwitch { openNotebookFromGallery(id); return }
                          if let shellPlace { returnPlace = shellPlace }
                          resumeStudy(id)
                      },
                      openToday: openTodayFromHome,
                      openSearch: { runPaletteCommand("notebook.search") },
                      onTheme: { name in themesFocus = name; showingThemes = true })
            .modifier(SortingOffer(model: model, welcomed: welcomeSeen, waiting: showingWhatsNew))
    }
    func duplicateFromLibrary(_ id: UUID) {
        guard let copy = model.duplicateNotebook(id) else { statusAlert = true; return }
        if let folder = folders[id.uuidString], !folder.isEmpty { folderName = folder; assignFolder(copy) }
    }
}
