import SwiftUI
import Combine
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

/// Whether this launch has already looked for an unclean close (KAN-76).
@MainActor private var sessionCheckedThisLaunch = false

struct DomainWorkspace: View {
    struct RecognitionRequest: Equatable {
        let id = UUID()
        let notebookID: UUID
        let pageID: UUID
    }

    @StateObject var model=WorkspaceModel()
    // E19 and E20: organising, Calm mode, the locked layout and the companion pad.
    @ObservedObject var organiser = Organiser.shared
    @State var showingNow = false
    @State var askingStopNote = false
    @State var stopNoteDraft = ""
    @AppStorage("grimoire.stopnote.ask") var askWhereStopped = true
    @AppStorage("grimoire.calm") var calmMode = false
    @AppStorage("grimoire.layout.locked") var layoutLocked = false
    @AppStorage("grimoire.pad.shown") var padShown = false
    @AppStorage("grimoire.pad.x") var padX = 0.06
    @AppStorage("grimoire.pad.y") var padY = 0.55
    @State var padDrag = CGSize.zero
    @State var padHeld: PadHold?
    @State var padReturn: PadReturn?
    @AppStorage("grimoire.pad.write") var padSetWrite = ""
    @AppStorage("grimoire.pad.draw") var padSetDraw = ""
    @AppStorage("grimoire.pad.read") var padSetRead = ""
    @State var editingPadContext: PadContext = .write
    @State var islandHidden = false
    @State var islandCollapsed = false
    @AppStorage("grimoire.tools.favoritePens") var favoritePensOnly = false
    @State var islandFavorites: [WritingPreset] = []
    @AppStorage("grimoire.tools.hideWhileWriting") var hideToolsWhileWriting = false
    @State var toolContact = PassthroughSubject<Bool, Never>()
    @State var islandSize: CGSize = .zero
    @State var padPreviousTool: String?
    @State var padDial = DialStepper()
    /// The notebook this window was opened for (Open in new window), if any.
    let requestedNotebook: UUID?
    init(requestedNotebook: UUID? = nil) { self.requestedNotebook = requestedNotebook }
    @Environment(\.openWindow) var openWindow
    @Environment(\.supportsMultipleWindows) var supportsMultipleWindows
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @State var notebookTools=false
    @State var spreadMode=false
    @State var spreadInk = false
    @State var eraseSpreadInk = false
    @State var spreadTurnDirection: Double = 0
    @AppStorage("grimoire.spread.animate") var animateSpread = false
    @State var precisionMode = false
    @State var precisionTool: PrecisionTool = .quickShape
    @State var precisionSnap = false
    @State var precisionAnchor: LassoPoint?
    @State var settingPrecisionAnchor = false
    @State var precisionMeasurement = ""
    // Pen and Grid tools (E9).
    @State var penPath = BezierPath()
    @State var penSelection: Int?
    @State var penEditing: PenEditing?
    @State var penPicking = false
    @State var penPageID: UUID?
    @AppStorage("grimoire.precision.grid-kind") var gridKindName = PrecisionGrid.Kind.square.rawValue
    @AppStorage("grimoire.precision.grid-mm") var gridMillimetres = 5.0
    @AppStorage("grimoire.precision.grid-spokes") var gridSpokes = 12
    @State var showPinnedOverview = false
    @State var writingWindowOwner: WritingPlace.Key?
    @State var beforeWritingZoom: (key: WritingPlace.Key, position: ReadingPosition)?
    @State var writingMode=false
    @State var writingX=0.25
    @State var writingY=0.15
    @State var writingZoom=2.5
    @AppStorage("grimoire.writing.autoAdvance") var writingAutoAdvance = false
    @AppStorage("grimoire.ocr.automatic") var automaticOCR = false
    @AppStorage("grimoire.ocr.language") var recognitionLanguage = "English + Portuguese"
    @State var pendingRecognition: RecognitionRequest?
    @State var pendingObject: NotebookObjectLink?
    @State var objectFocus: CanvasObjectFocus?
    @State var backupFolder:URL?
    @State var backupSheet=false
    /// What the backup being saved leaves out because it can't be read.
    @State var backupLeftOut: [String] = []
    @State var paperPhoto:PhotosPickerItem?
    @State var notebookPaperPhoto: PhotosPickerItem?
    @State var importingPaperFile = false
    @State var coverPhoto: PhotosPickerItem?
    @State var paperName = ""
    @State var paperPresets: [ReusableAsset] = []
    /// New notebook, with the space it was started from. Carried by the sheet's item, so the
    /// form always opens with this space rather than one captured earlier.
    struct NotebookSetup: Identifiable {
        let id = UUID()
        let space: LibrarySpace?
    }
    @State var notebookSetup: NotebookSetup?
    @State var choosingPaper = false
    @State var paperMessage = ""
    @State var referencePhoto:PhotosPickerItem?
    @State var floatingReference = false
    @State var referenceCenter: CGPoint?
    @GestureState var referenceDrag: CGSize = .zero
    @AppStorage("grimoire.reference.width") var referenceWidth = 280.0
    @AppStorage("grimoire.reference.height") var referenceHeight = 260.0
    @State var referenceWindowPhoto: PhotosPickerItem?
    @State var clipPhoto: PhotosPickerItem?
    // The shell (KAN-129): Home or the Library over the notebook, nil for the notebook itself.
    @State var shellPlace: ShellPlace? = ShellPlace.atLaunch(
        startsAtHome: ShellPlace.startsAtHome(UserDefaults.standard.object(forKey: "grimoire.shell.startsAtHome")))
    /// Where Back goes: the place the notebook was opened from.
    @State var returnPlace: ShellPlace = .home
    @AppStorage("grimoire.shell.space") var shellSpaceName = ""
    @AppStorage(SpaceList.storageKey) var spaceListData = ""
    var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    @State var editingSpaces = false
    /// Whether the shell covers the notebook; what the Library flag meant before KAN-129.
    var library: Bool {
        get { shellPlace != nil }
        nonmutating set { shellPlace = newValue ? (shellPlace ?? .library) : nil }
    }
    /// Photo pickers the palette and the page menu open (KAN-129).
    @State var choosingClipPhoto = false
    @State var choosingReferencePhoto = false
    @State var openingCover: CoverOpening?
    @State var editingAttachment: AttachmentEditTarget?
    @State var restoreHistory=false
    @State var precisionLength=50.0
    @State var precisionAngle=0.0
    @State var stencilThreshold=150.0
    @State var stencilInvert=false
    @State var revisions:[Int]=[]
    @State var connected=false; @State var assetsOpen=false; @State var recognizing=false; @State var searching=false; @State var query=""; @State var eraseInk=false; @State var toolbarOffset=CGSize.zero; @GestureState var toolbarDrag=CGSize.zero; @State var studio=false; @State var inkColor=Color(red:0.12,green:0.09,blue:0.18); @State var selected:UUID?;@State var fit=0;@State var layers=false;@State var pages=false;@State var focus=false;@State var photo:PhotosPickerItem?;@State var importing=false;@State var exporting=false;@State var export=ExportFile(data:Data())
    var page:DomainPage{model.document.pages.first(where:{$0.id==model.document.selectedPageID}) ?? model.document.pages[0]}
    var active:UUID?{LayerTree.contains(page.layers,selected) ? selected : page.layers.last?.id}
    func rememberPassage() {
        let source = PageAddress(notebookID: model.document.id, pageID: page.id)
        let layout: NotebookLayout = writingMode ? .writing : (spreadMode ? .spread : (continuous ? .scrolling : .single))
        returnTrail.append(Passage(address: source, position: readingPosition.surface?.captureReadingPosition(for: page.id),
                                   layout: layout, writingX: writingX, writingY: writingY, writingZoom: writingZoom))
    }

    func followPage(_ target: PageAddress) -> Bool {
        guard model.snapshot(target.notebookID)?.pages.contains(where: { $0.id == target.pageID }) == true else {
            model.status = "This linked page is unavailable."
            return false
        }
        rememberPassage()
        guard model.open(target.notebookID) else { returnTrail.removeLast(); return false }
        selectPage(target.pageID)
        return true
    }

    func returnToPassage() {
        guard let passage = returnTrail.last else { return }
        let address = passage.address
        guard model.snapshot(address.notebookID)?.pages.contains(where: { $0.id == address.pageID }) == true else {
            returnTrail.removeLast()
            model.status = "The previous page is unavailable."
            statusAlert = true
            return
        }
        guard model.open(address.notebookID) else { statusAlert = true; return }
        returnTrail.removeLast()
        selectPage(address.pageID)
        closePanels()
        DispatchQueue.main.async {
            guard model.document.id == address.notebookID, page.id == address.pageID else { return }
            applyNotebookLayout(passage.layout, remember: false)
            writingX = passage.writingX
            writingY = passage.writingY
            writingZoom = passage.writingZoom
            if passage.layout == .scrolling { scrollPage = address.pageID }
            readingPosition.pending = passage.position
        }
    }

    func followObject(_ link: NotebookObjectLink) -> Bool {
        guard let target = model.snapshot(link.page.notebookID)?.pages.first(where: { $0.id == link.page.pageID }),
              target.objects().contains(where: { $0.id == link.objectID }) else {
            model.status = "The linked object is unavailable. The link is still saved."
            return false
        }
        rememberPassage()
        pendingObject = link
        return true
    }

    func revealLinkedObject() {
        guard let link = pendingObject else { return }
        pendingObject = nil
        guard model.open(link.page.notebookID) else { statusAlert = true; return }
        closePanels()
        writingMode = false
        precisionMode = false
        spreadMode = false
        continuous = false
        model.execute([.selectPage(link.page.pageID)])
        DispatchQueue.main.async {
            guard model.document.id == link.page.notebookID, page.id == link.page.pageID,
                  let object = page.objects().first(where: { $0.id == link.objectID }) else {
                model.status = "The linked object is unavailable. The link is still saved."
                statusAlert = true
                return
            }
            applyNotebookLayout(.single, remember: false)
            selected = object.layerID
            objectFocus = CanvasObjectFocus(pageID: page.id, layerID: object.layerID, bounds: object.bounds)
        }
    }
    func edit(_ action:(inout DomainPage)->Void){var p=page;action(&p);model.execute([.replacePage(p)])}
    func importSVG(_ data:Data,name:String)throws {
        let a=try NativeSVGArtwork.parse(data,pageWidth:page.width,pageHeight:page.height)
        var l=DomainLayer(name:name.isEmpty ? "SVG artwork":name,kind:.vector);l.payload=try JSONEncoder().encode(a)
        model.execute([.addLayer(page.id,l)]);selected=l.id;closePanels();model.status="Imported \(a.shapes.count) vector paths. Artwork fitted to page."
    }
    func add(_ kind: DomainLayerKind, brushSize: Double? = nil) {
        var layer = kind == .vectorInk ? DomainLayer.vectorInk() : DomainLayer(name: kind.rawValue.capitalized, kind: kind)
        if let brushSize { layer.brushSize = brushSize }
        if kind == .text {
            // A new text box below any already on the page, opened for writing.
            let boxes = page.layers.filter { $0.kind == .text }.count
            layer.name = "Text"
            layer.payload = Data()
            layer.textBox = TextBoxStyle.standard(on: page, top: min(page.height - 120, 72 + Double(boxes % 12) * 48))
            let pageID = page.id, layerID = layer.id
            DispatchQueue.main.async { editingTextBox = TextBoxEditTarget(pageID: pageID, layerID: layerID) }
        }
        smudgeInk = false
        eraseInk = false
        var updated = page
        if let parent = currentLayer, parent.kind == .group {
            LayerTree.edit(&updated.layers, parent.id) { $0.children.append(layer) }
            collapsedGroups.remove(parent.id)
        } else if let id = active {
            LayerTree.siblings(&updated.layers, id) { $0.insert(layer, at: $1 + 1) }
        } else {
            updated.layers.append(layer)
        }
        model.execute([.replacePage(updated)])
        selected = layer.id
        soloLayer = nil
    }
    @State var liveBrush:NativeBrush?
    @State var selectedBrushKey:String?
    @State var smudgeInk=false
    @AppStorage("grimoire.eraser.size") var eraserSize=24.0
    @AppStorage("grimoire.eraser.opacity") var eraserOpacity=1.0
    /// After erasing in writing, lifting the Pencil goes back to the pen (E21).
    @AppStorage("grimoire.eraser.backToPen") var eraserBackToPen = true
    @AppStorage("grimoire.eraser.whole") var eraserWhole = false
    /// Chosen with Keep the eraser: it stays until the pen is chosen.
    @State var eraserPinned = false
    /// The eraser is the scribe's knife (KAN-152), until the pen or the eraser is chosen.
    @State var knife = false
    /// The pen picked up from the swatch book (KAN-153), for the next page opened.
    @State var carriedSwatch: WritingPreset?
    @State var choosingSwatch = false
    var scraping: Bool { eraseInk && knife && currentLayer?.kind == .vectorInk }
    @AppStorage("grimoire.smudge.size") var smudgeSize=24.0
    @AppStorage("grimoire.smudge.opacity") var smudgeOpacity=0.65
    @AppStorage("grimoire.gestures.undo") var touchUndo=true
    @AppStorage("grimoire.gestures.holdPick") var holdToPickColor = true
    @AppStorage("grimoire.touch.palmGuard") var palmGuard = true
    @AppStorage("grimoire.touch.fingerPages") var fingerPages = true
    @AppStorage("grimoire.ribbon.visible") var showRibbon = true
    @AppStorage("grimoire.pages.edges") var showPageEdges = true
    @AppStorage("grimoire.cover.opening") var coverOpening = true
    @AppStorage("grimoire.ink.drying") var inkDrying = true
    /// Ink that shades and ages (KAN-138); off, every stroke is one flat color.
    @AppStorage(InkLook.switchKey) var livingInk = true
    @AppStorage(InkDryingPace.key) var ironGallPace = InkDryingPace.hours.rawValue
    @AppStorage("grimoire.dip.runsDry") var dipRunsDry = true
    @AppStorage("grimoire.ink.holdToStraighten") var holdToStraighten = true
    @AppStorage(CircleSelect.settingKey) var circleSelect = true
    @AppStorage("grimoire.sound.writing") var writingSounds = false
    @AppStorage("grimoire.haptics") var hapticsEnabled = true
    @AppStorage("grimoire.responsiveStrokeTracking") var limitStrokeLag=true
    @AppStorage("grimoire.hover.outline") var hoverOutline=true
    @AppStorage("grimoire.sidebar.position") var sidebarPosition=0.5
    @State var eraserBrush:NativeBrush?
    @State var writingEraserBrush: NativeBrush?
    @State var writingEraserKey: String?
    @State var eraserBrushKey:String?
    @State var smudgeBrush:NativeBrush?
    @State var smudgeBrushKey:String?
    @State var pickingColor = false
    @State var brushLibraryMode: WorkspaceToolMode?
    @State var quickActions=false
    @State var panelPlacement:PencilPanelPlacement = .toolbar
    @State var actionsSection: WorkspaceActionsSection?
    @State var choosingImport = false
    @State var backupConflict: BackupNotebookConflict = .skip
    @State var importFormat: NotebookImportFormat?
    /// The book open beside the page, and a passage to open it at.
    @State var readingBookID: UUID?
    /// While reading, the notebook slid in over the book (E16), the book's own notes notebook,
    /// and the chooser that asks which notebook to open.
    @State var notesOpen = false
    @Environment(\.layoutDirection) var workspaceDirection
    @State var notesExpanded = false
    @State var readingAreaSize = CGSize.zero
    @State var dockStudyControls = false
    @State var flipStudyControls = false
    @AppStorage("grimoire.reading.quoteGuide") var quoteGuideStep = 0
    @State var pinnedPassage: BookQuoteDrag?
    @State var passageFloats = false
    @State var passageFolded = false
    @State var passageLayout = PassagePanelLayout()
    @State var choosingLink = false
    @State var openingLinkedNote = false
    @State var linkedNotePages: [UUID] = []
    @AppStorage("grimoire.reading.tallReference") var tallReference = false
    @AppStorage("grimoire.reading.notesLeading") var notesLeading = false
    @State var choosingNotes = false
    @State var readingNotesID: UUID?
    @State var studyResumeRequest: UUID?
    @GestureState var notesDrag: CGFloat? = nil
    @State var pageSettingsScope = PageSettingsScope.page
    var editingPageDefaults: Bool { pageSettingsScope == .newPages }
    @State var afterPageSettings: PageSettingsDestination?
    @State var pendingPageFormat: NotebookPageFormat?
    @State var confirmNotebookFinish = false
    @State var pageTextureItem: PhotosPickerItem?
    @State var keepBookOnSwitch = false
    @State var notesAfterSwitch = false
    @State var splitSnapshot: (data: Data, split: ReadingSplit)?
    @AppStorage("grimoire.reading.splits.v1") var readingSplits = Data()
    @AppStorage("grimoire.reading.notesWidth") var notesFraction = 2.0 / 3.0
    @AppStorage("grimoire.reading.notesBelow") var notesBelow = false
    /// Beside a book, the notes turn to a quote's page when the book reaches the passage.
    @AppStorage("grimoire.reading.notesFollow") var notesFollowBook = true
    /// Where the page area sits in the window, to place drops on the page.
    @State var canvasOrigin: CGPoint = .zero
    @AppStorage("grimoire.reading.notesHeight") var notesHeightFraction = 0.5
    /// The open book's paper theme, kept by the reader, for the notes beside it (E16).
    @AppStorage("grimoire.reading.paper") var readingPaper = ""
    /// The index page whose query is being edited, or a new one (nil page).
    @State var editingIndex: IndexEdit?
    @State var listingIndex = false
    @State var bookJump: BookLink?
    /// A converted book waiting while the person chooses between it and a similar one already in the Library.
    @State var pendingBookImport: PendingBookImport?
    @State var unreadablePDF: UnreadablePDFImport?
    @State var choosingExport = false
    @State var replayingPage = false
    @State var agingPage = false
    @State var pendingExport: NotebookExportRequest?
    @State var pendingRevision: Int?
    @State var backupActionsExpanded=false
    @AppStorage(BackupReminder.storageKey) var lastBackup = 0.0
    @State var quickMenuCoordinates=PencilMenuCoordinates()
    @AppStorage("grimoire.squeeze.slots") var squeezeSlots=PencilQuickMenu.encode(PencilQuickMenu.defaults)
    /// Squeeze menus for writing and for reading; drawing keeps the original slots above (E7).
    @AppStorage("grimoire.squeeze.slots.write") var squeezeSlotsWrite = PencilQuickMenu.encode(PencilContext.write.defaults)
    @AppStorage("grimoire.squeeze.slots.read") var squeezeSlotsRead = PencilQuickMenu.encode(PencilContext.read.defaults)
    /// What rolling the Pencil does while squeeze is held: Brush size, Undo history or Off.
    @AppStorage("grimoire.squeeze.dial") var squeezeDial = "Brush size"
    @AppStorage("grimoire.squeeze.flick") var squeezeFlick = true
    @AppStorage("grimoire.doubletap.write") var doubleTapWrite = "Eraser"
    @AppStorage("grimoire.doubletap.draw") var doubleTapDraw = "Eraser"
    @State var pencilDialText: String?
    @State var pencilDialSized = false
    @State var editingPencilContext = PencilContext.write
    /// Command mode: the next Pencil stroke is read as a shortcut symbol or sigil.
    @State var drawingCommand = false
    @AppStorage("grimoire.pencil.flat-guides") var flatPencilGuides = true
    @AppStorage("grimoire.pencil.air-gestures") var airGestures = true
    @AppStorage("grimoire.pencil.hover-previews") var hoverPreviews = true
    @State var hoverPreview: HoverPreviewCard?
    /// The last book read for a quote preview, kept so hovering again is instant.
    @State var hoverBook: ReflowBook?
    @State var editingSigils = false
    @AppStorage("grimoire.color.history") var colorHistory=""
    /// The drawing tools float over the page (E7) instead of sitting in the top bar.
    @AppStorage("grimoire.tools.floating") var floatingTools = true
    @AppStorage("grimoire.parallel.angle") var parallelAngle = PenFeel.blackletterAngle
    @AppStorage("grimoire.parallel.roll") var parallelFollowsRoll = false
    /// The tool island's centre, as a fraction of the page area.
    @AppStorage("grimoire.tools.island.x") var islandX = 0.5
    @AppStorage("grimoire.tools.island.y") var islandY = 0.93
    @GestureState var islandDrag: CGSize = .zero
    /// The Page card on the right (E7).
    @AppStorage("grimoire.page-card") var pageCardOpen = false
    @State var pageCardTemplates: [PageTemplate] = []
    @State var pageCardOtherPages: [KnowledgePage] = []
    @State var pageCardLoading = false
    var activeEraserBrush: NativeBrush? {
        if toolMode == .write { return currentLayer?.isWritingBrushLayer == true ? writingEraserBrush : nil }
        return eraserBrush
    }

    var toolSize:Double {
        if eraseInk { return toolMode == .write ? (activeEraserBrush?.settings.size ?? 12) : eraserSize }
        return smudgeInk ? smudgeSize : sizeDraft
    }
    var toolOpacity:Double {
        if eraseInk { return toolMode == .write ? (activeEraserBrush?.settings.opacity ?? 1) : eraserOpacity }
        return smudgeInk ? smudgeOpacity : opacityDraft
    }
    var toolOpacityBinding:Binding<Double> { Binding(get:{toolOpacity},set:{v in if eraseInk {eraserOpacity=v} else if smudgeInk {smudgeOpacity=v} else {opacityDraft=v}}) }
    var toolBrush:NativeBrush? { eraseInk ? (activeEraserBrush ?? activeBrush) : (smudgeInk ? (smudgeBrush ?? activeBrush) : activeBrush) }
    func toggleEraser(){smudgeInk=false;eraseInk.toggle();studio=false}
    func rememberColor(){
        guard let hex=currentHex() else{return}
        let next=ToolInteraction.recent(hex,in:colorHistory);if next != colorHistory {colorHistory=next}
    }
    func selectSmudge(_ brush:NativeBrush){smudgeBrush=brush;smudgeSize=brush.settings.size}
    func useLibraryBrush(_ brush: NativeBrush, key: String?) {
        if let mode = brushLibraryMode, !brush.isImportedEraser, !brush.isImportedSmudger {
            setToolMode(mode)
        }
        activeWritingPresetID = nil
        if brush.isImportedEraser || brush.isImportedSmudger {
            let canApply: (DomainLayer) -> Bool = {
                $0.kind == .raster && $0.brushDefinition != nil && $0.assetID == nil &&
                (toolMode == .draw || $0.isWritingBrushLayer) && LayerTree.isVisible(page.layers, $0.id)
            }
            let target = currentLayer.flatMap { canApply($0) ? $0 : nil }
                ?? LayerTree.rows(page.layers).map(\.layer).first(where: canApply)
            guard let target else {
                model.status = toolMode == .write
                    ? "Choose a writing brush before using this eraser or smudger."
                    : "Select a textured drawing layer to use this brush."
                statusAlert = true
                return
            }
            selected = target.id
            if brush.isImportedEraser {
                eraseInk = true
                smudgeInk = false
                if toolMode == .write {
                    writingEraserBrush = brush
                    writingEraserKey = key
                } else {
                    eraserBrush = brush
                    eraserBrushKey = key
                    eraserSize = brush.settings.size
                    eraserOpacity = brush.settings.opacity
                }
            } else {
                eraseInk = false
                smudgeInk = true
                smudgeBrushKey = key
                selectSmudge(brush)
                smudgeOpacity = brush.settings.advanced?.wetMix ?? brush.settings.opacity
            }
        } else if toolMode == .write {
            useWritingBrush(brush, key: key)
        } else if eraseInk {
            eraserBrushKey = key
            eraserBrush = brush
            eraserSize = brush.settings.size
        } else if smudgeInk {
            smudgeBrushKey = key
            selectSmudge(brush)
        } else {
            selectedBrushKey = key
            useBrush(brush)
        }
    }
    func pickColor(at point: CGPoint, from source: DomainPage) {
        guard pickingColor else { return }
        pickingColor = false
        guard let image = ProofExport.thumbnail(source, maxDimension: 1024)?.cgImage else { return }
        let x=min(image.width-1,max(0,Int(point.x*CGFloat(image.width))))
        let y=min(image.height-1,max(0,Int(point.y*CGFloat(image.height))))
        guard let pixel=image.cropping(to:CGRect(x:x,y:y,width:1,height:1)) else{return}
        var rgba=[UInt8](repeating:0,count:4)
        let ok=rgba.withUnsafeMutableBytes{bytes -> Bool in
            guard let space=CGColorSpace(name:CGColorSpace.sRGB),let ctx=CGContext(data:bytes.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else{return false}
            ctx.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1));return true
        }
        if ok {inkColor=Color(red:Double(rgba[0])/255,green:Double(rgba[1])/255,blue:Double(rgba[2])/255);rememberColor()}
    }
    @State var colors=false
    @State var exportType:UTType = .json
    @State var exportName = ExportNaming.fallback
    @AppStorage("grimoire.squeeze.mode.v2") var squeezeAction="Quick actions"
    @AppStorage("grimoire.book.folders") var folderData=""
    /// Work, Reading or Grimoire label per notebook (E7), kept beside the notebooks like folders.
    @AppStorage("grimoire.gallery.spaces") var spaceData = "{}"
    @State var folderName=""
    var folders:[String:String]{(try? JSONDecoder().decode([String:String].self,from:Data(folderData.utf8))) ?? [:]}
    func assignFolder(_ id:UUID){var f=folders;f[id.uuidString]=InterfaceLibrary.folderPath(folderName);if let d=try? JSONEncoder().encode(f){folderData=String(decoding:d,as:UTF8.self)}}
    @State var transforming=false
    @State var lassoMode=false
    @State var editingTextBox: TextBoxEditTarget?
    @State var showingContents = false
    /// When the eraser last changed a layer, so highlighter erasing from the same stroke joins its undo step.
    final class EraseJoin { var pageID: UUID?; var time: TimeInterval = 0 }
    @State var eraseJoin = EraseJoin()
    /// Gives a page more room at its foot. After writing on an endless page this joins the
    /// stroke's undo step; from a menu it is a step of its own.
    func extendPage(_ pid: UUID, automatic: Bool = false) {
        guard let current = model.document.pages.first(where: { $0.id == pid }) else { return }
        var sizes: [UUID: (width: Double, height: Double)] = [:]
        for row in LayerTree.rows(current.layers) where row.layer.kind == .image {
            if let data = row.layer.payload, let image = UIImage(data: data) {
                sizes[row.layer.id] = (Double(image.size.width * image.scale), Double(image.size.height * image.scale))
            }
        }
        do {
            let grown = try current.extended(by: EndlessPage.step(for: current), imageSizes: sizes)
            let joins = automatic && eraseJoin.pageID == pid && ProcessInfo.processInfo.systemUptime - eraseJoin.time < 1.2
            if joins { model.amend([.replacePage(grown)]) } else { model.execute([.replacePage(grown)]) }
            if !automatic { showToast("Added space below", symbol: "arrow.down.to.line", undo: { model.undo() }) }
        } catch {
            guard !automatic || endlessWarned != pid else { return }
            endlessWarned = pid
            model.status = error.localizedDescription
            showToast(automatic ? "This page can't grow any longer" : "Couldn't add space", symbol: "exclamationmark.triangle")
        }
    }
    @State var endlessWarned: UUID?

    func eraseHighlights(on pid: UUID, path: [LassoPoint], radius: Double) {
        guard var updated = model.document.pages.first(where: { $0.id == pid }),
              Highlighter.erase(on: &updated, path: path, radius: radius) else { return }
        let joins = eraseJoin.pageID == pid && ProcessInfo.processInfo.systemUptime - eraseJoin.time < 0.75
        eraseJoin.pageID = nil
        if joins { model.amend([.replacePage(updated)]) } else { model.execute([.replacePage(updated)]) }
    }
    struct PasteRecord { let changeCount: Int; let pageID: UUID; let count: Int }
    @State var lastPaste: PasteRecord?
    @State var pixelMode=false
    @State var pixelSource:UIImage?
    @State var adjustmentLayer: DomainLayer?
    @State var adjustmentOriginal: DomainLayer?
    @State var choosingPageTemplate = false
    @State var savingTemplatePage: DomainPage?
    @State var editingTemplate: PageTemplate?
    @State var editingTemplatePageID: UUID?
    @State var editingTemplateScaffold: [DomainLayer] = []
    /// The template edit in progress, kept across quitting and notebook switches (E10).
    @AppStorage("grimoire.template.editing") var templateEditData = ""
    @State var templateUpdateDone = 0
    @State var templateUpdateTotal: Int?
    /// A replaced template whose pages in this notebook can be brought up to date.
    @State var replacedTemplate: PageTemplate?
    @State var offeringTemplateUpdate: PageTemplate?
    @State var editingProperties: DomainPage?
    @State var fillReference: DomainLayer?
    @State var maskEditor:DomainLayer?
    @State var lassoRegion:LassoRegion?
    @State var lassoOriginal:DomainLayer?
    @State var lassoTransform=LassoTransform()
    @State var vectorWidthScale=1.0
    @State var editingVectorHandles=false
    var vectorHandleIndices:[Int]{guard let r=lassoRegion,let l=lassoOriginal else{return []};if l.kind == .vectorInk,let a=try? VectorInkArtwork.decode(l.payload){return a.selected(in:r).filter{a.strokes[$0].samples.count>1 && a.strokes[$0].samples.count<40000}};if l.kind == .vector,let d=l.payload,let a=try? NativeSVGArtwork.decode(d){return a.selected(in:r)};return []}
    @State var vectorStyleColor=Color.black
    @State var lassoCount=0
    @State var lassoMessage="Draw a closed loop with Apple Pencil."
    func clearLasso(){vectorWidthScale=1;pixelSource=nil;lassoRegion=nil;lassoOriginal=nil;lassoTransform=LassoTransform();lassoCount=0;lassoMessage="Draw a closed loop with Apple Pencil."}
    /// Circle and hold to select (KAN-22): the loop leaves the page in its own undo step, and
    /// the lasso opens with what it encloses. Done or another tool returns to the pen as before.
    func circleSelect(page pid: UUID, layer lid: UUID, stroke: UUID, region: LassoRegion) {
        guard pid == page.id, lid == currentLayer?.id, !transforming, !eraseInk, !smudgeInk,
              var updated = model.document.pages.first(where: { $0.id == pid }),
              let layer = LayerTree.find(updated.layers, lid), layer.kind == .vectorInk, layer.assetID == nil,
              var artwork = try? VectorInkArtwork.decode(layer.payload), artwork.strokes.contains(where: { $0.id == stroke }) else { return }
        let last = artwork.strokes.last?.id == stroke
        artwork.strokes.removeAll { $0.id == stroke }
        guard let data = try? JSONEncoder().encode(artwork), LayerTree.edit(&updated.layers, lid, { $0.payload = data }) else { return }
        // The loop was the last thing written: undoing the selection's removal would only bring
        // back a loop that was never meant as ink, so the loop's step is amended instead.
        if last { model.amend([.replacePage(updated)]) } else { model.execute([.replacePage(updated)]) }
        toggleSelection(lasso: true)
        captureLasso(region)
    }
    func captureLasso(_ region:LassoRegion?){
        clearLasso();guard let region=region,let layer=currentLayer,LayerTree.isVisible(page.layers,layer.id) else{lassoMessage="Select a visible layer and draw a closed loop.";return}
        guard layer.assetID == nil else {
            lassoMessage = "Make this linked asset independent to edit its content."
            return
        }
        if pixelMode {
            guard [.raster, .ink, .image].contains(layer.kind) else {
                lassoMessage = "Select a drawing, handwriting or image layer for pixel selection."
                return
            }
            guard let image=PixelArtwork.image(layer,page:page) else{lassoMessage="Could not render this layer for pixel selection.";return}
            pixelSource=image;lassoOriginal=layer;lassoRegion=region;lassoMessage="Pixel selection: drag, scale or rotate. Apply preserves an editable hidden original.";return
        }
        do{let artwork=try LassoArtwork(layer:layer,region:region);lassoRegion=region;lassoOriginal=layer;lassoCount=artwork.count;lassoMessage="Drag the outline with Apple Pencil, or adjust scale and rotation. Apply to move the artwork."}catch{lassoMessage=error.localizedDescription}
    }
    func applyVectorStyle(recolor:Bool){
        guard let region=lassoRegion,let original=lassoOriginal,let l=currentLayer,l==original,l.kind == .vectorInk else{return}
        do {var a=try VectorInkArtwork.decode(l.payload);var rgba:[Double]?=nil
            if recolor {var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,o:CGFloat=1;guard UIColor(vectorStyleColor).getRed(&r,green:&g,blue:&b,alpha:&o) else{return};rgba=[r,g,b,o].map{Double($0)}}
            try a.restyle(indices:a.selected(in:region),widthScale:recolor ? nil:vectorWidthScale,rgba:rgba)
            let data=try JSONEncoder().encode(a);updateLayer(l.id){$0.payload=data};clearLasso();lassoMessage="Vector style updated. Select again to make another edit."
        }catch{lassoMessage=error.localizedDescription}
    }
    func applyLasso(){
        guard let region=lassoRegion,let original=lassoOriginal,let layer=currentLayer,layer==original else{clearLasso();lassoMessage="Artwork changed. Select it again.";return}
        if pixelMode {
            if lassoTransform == LassoTransform(){clearLasso();return}
            guard let source=pixelSource,let png=PixelArtwork.moved(source,page:page,region:region,transform:lassoTransform,preview:false) else{lassoMessage="Pixel transform failed.";return}
            do{var p=page;let id=try p.applyPixelSelection(layerID:layer.id,png:png);model.execute([.replacePage(p)]);selected=id;clearLasso()}catch{lassoMessage=error.localizedDescription};return
        }
        do{let artwork=try LassoArtwork(layer:layer,region:region);let data=try artwork.transformed(lassoTransform,region:region);updateLayer(layer.id){$0.payload=data};clearLasso();lassoMessage="Applied. Draw another loop or tap Done."}catch{lassoMessage=error.localizedDescription}
    }
    @AppStorage("grimoire.recent.colors") var recentColors=""

    @AppStorage("grimoire.predictivePreview") var predictivePreview=true
    @AppStorage("grimoire.wideGamut") var wideGamut=false
    @AppStorage("grimoire.liveMasks") var liveMasks = false
    @AppStorage("grimoire.pressureGamma") var globalPressure=1.0
    @AppStorage("grimoire.ink.steadiness") var inkSteadiness = 0.6
    @AppStorage("grimoire.notebook.sidebar") var showSidebar = false
    @AppStorage("grimoire.appearance") var appearance="System"
    @AppStorage("grimoire.menu.opacity") var menuOpacity=ToolInteraction.defaultMenuOpacity
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @State var settingsOpen=false
    @AppStorage("grimoire.page.rail") var showPageRail=false
    /// Interface preference only: shows a Guides shortcut in the toolbar. Guide visibility stays a page edit.
    @AppStorage("grimoire.guides.pinned") var guidesPinned=false
    @AppStorage("grimoire.welcome.seen") var welcomeSeen = false
    @AppStorage(WhatsNew.storageKey) var whatsNewSeen = ""
    @State var showingWhatsNew = false
    @State var showingTour = false
    @State var showingCalendar = false
    @State var showingCorrespondences = false
    /// The table a search result opens in the correspondence tables (KAN-112).
    @State var correspondenceTable: UUID?
    /// Themes and suggested themes (KAN-114), opened at `themesFocus` when set.
    @State var showingThemes = false
    @State var themesFocus: String?
    @State var pageCardHandwritten: [String] = []
    /// Run once the search sheet has closed, to open a book or a table without two sheets at once.
    @State var afterSearch: (() -> Void)?
    @State var showingFigures = false
    @State var showingActions = false
    @State var showingReview = false
    /// Last ink and tool, restored at launch (GRI-601). See ToolResume.
    @AppStorage("grimoire.resume.ink") var resumeInk = ""
    @AppStorage("grimoire.resume.tool") var resumeTool = ToolResume.Tool.pen.rawValue
    @AppStorage("grimoire.writing.places.v1") var writingPlaces = Data()
    @AppStorage("grimoire.resume.passages") var storedPassages = Data()
    @State var passageRestored = false
    @State var toolStateRestored = false
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var maskPhoto:PhotosPickerItem?
    @State var layerDetails=false
    @State var flatteningLayer:UUID?
    @State var overview=false
    /// Sorting pages (Page overview › Select, or a page's menu): the chosen pages, and where to send them.
    @State var sortingPages = false
    @State var sortingSelection: Set<UUID> = []
    @State var sendingPages: [UUID] = []
    @State var choosingNotebook = false
    @State var choosingNotebookInOverview = false
    @State var newNotebookTitle = ""
    /// Scan paper pages (ADR 015), and what it added, shown once the screen has closed.
    @State var scanning: ScanRequest?
    @State var scanned: ScanOutcome?
    @State var statusAlert=false
    @AppStorage("grimoire.notebook.continuous") var legacyContinuous = false
    @AppStorage("grimoire.notebook.layouts") var notebookLayouts = "{}"
    @AppStorage("grimoire.notebook.toolModes") var notebookToolModes = "{}"
    @State var toolMode = WorkspaceToolMode.draw
    @State var drawLayers: [UUID: UUID] = [:]
    @State var writingLayers: [UUID: UUID] = [:]
    @State var writingBrushCache: (definition: Data, brush: NativeBrush?)?
    @State var writingBrushArchive: (definition: Data, key: String)?
    @State var showWritingBrushSettings = false
    @AppStorage("grimoire.writing.presets") var writingPresetsData = Data()
    @State var showWritingPresetEditor = false
    @State var activeWritingPresetID: UUID?
    @State var writingPresetInkOpacity: (layer: UUID, opacity: Double)?
    @State var showPenPresets = false
    @State var showPenGuides = false
    @State var parallelDraft = ParallelSettings()
    @State var bookmarksOnly = false
    @AppStorage("grimoire.layers.dock") var dockLayersInLandscape = true
    @State var showingSetups = false
    @State var showingOutline = false
    @State var connectionsCategory = "Links"
    @State var pageOnlyMenu = false
    @State var showFocusHint = false
    @AppStorage("grimoire.pageOnlyHintSeen") var focusHintSeen = false
    struct Passage {
        let address: PageAddress
        let position: ReadingPosition?
        let layout: NotebookLayout
        let writingX: Double
        let writingY: Double
        let writingZoom: Double
    }
    @State var recentWritingBrushes: [(brush: NativeBrush, key: String?)] = []
    @State var libraryPositions: [UUID: ReadingPosition] = [:]
    @State var returnTrail: [Passage] = []
    @State var readingPosition = ReadingPositionBridge()
    @State var editingRuling = false
    @State var editingPageSettings = false
    @State var layoutBeforeWritingZoom = NotebookLayout.single
    @State var continuous = false
    @State var scrollPage:UUID?
    enum NotebookLayout: String { case single, scrolling, spread, writing }
    // MARK: Index pages

    struct IndexEdit: Identifiable {
        let id = UUID()
        let pageID: UUID?
    }

    @AppStorage("grimoire.controls.right") var rightControls=false
    @State var sizeDraft:Double=24
    @State var opacityDraft:Double=1
    @State var showingToolControls = false
    @State var showingQuickPen = false
    @State var quickPenOwner: UUID?

    // MARK: Highlighter

    @State var highlighting = false
    @State var toast: GrimoireToast? = nil
    @State var beforeHighlight: HighlightReturn? = nil
    @AppStorage("grimoire.highlighter.color") var highlighterHex = Highlighter.colors[0]

    struct HighlightReturn {
        var layer: UUID?
        var color: Color
        var size: Double
    }

    /// The workspace with what floats over it. Kept apart from `body` so neither chain is too
    /// long for the compiler to check.
    var layeredBody: some View {
        AnyView(workspaceBody)
            .overlay { if let openingCover { CoverOpeningView(cover: openingCover) { self.openingCover = nil } } }
            .overlay { if shellPlace != nil { shell } }
            .overlay(alignment: .top) { SmoothnessPill() }
            // E19 and E20: the way back from a capture, the focus timer and the companion pad.
            .overlay(alignment: .top) { AnyView(captureReturnPill).padding(.top, 64) }
            .overlay(alignment: .bottomLeading) { AnyView(focusTimerLayer) }
            .overlay { AnyView(companionPadLayer) }
            .background(AnyView(organiserLayer))
            .background(AnyView(swatchBookLayer))
            // Calm mode: nothing slides or fades.
            .transaction { change in if calmMode { change.animation = nil } }
            .grimoireHoverHost()
            .tint(ReleaseAppearance.accent)
            .preferredColorScheme(ReleaseAppearance.scheme(appearance))
    }

    var body: some View {
        AnyView(layeredBody)
            .sheet(isPresented: $settingsOpen) { releaseSettings.grimoireHoverHost() }
            .photosPicker(isPresented: $choosingClipPhoto, selection: $clipPhoto, matching: .images)
            .photosPicker(isPresented: $choosingReferencePhoto, selection: $referenceWindowPhoto, matching: .images)
            .sheet(isPresented: $showingToolControls) { workspaceToolControlsSheet }
            .onChange(of: page.id) { _, _ in pendingRecognition = nil; refreshIndexPage(); refreshSwatches(); matchGuidesToPen(); carrySwatch() }
            .sheet(item: $editingIndex) { target in
                PageIndexQuerySheet(document: model.document, templates: templateLibrary.load(),
                                    query: target.pageID.flatMap { id in model.document.pages.first { $0.id == id }?.indexQuery },
                                    indexPageID: target.pageID) { query in saveIndex(query, pageID: target.pageID) }
            }
            .sheet(isPresented: $listingIndex) {
                if let query = page.indexQuery {
                    PageIndexListSheet(query: query, rows: PageIndex.rows(model.document, query, excluding: page.id),
                                       open: { selectPage($0) }, edit: { editingIndex = IndexEdit(pageID: page.id) })
                }
            }
            .onChange(of: model.document.id) { _, _ in
                // A book stays open beside its own notes, or beside a notebook chosen for notes
                // while reading (E16).
                if keepBookOnSwitch {
                    keepBookOnSwitch = false
                    if notesAfterSwitch { notesAfterSwitch = false; notesOpen = true }
                } else if readingBookID != model.document.bookID {
                    readingBookID = nil
                    bookJump = nil
                }
            }
            .onChange(of: readingBookID) { _, id in
                pinnedPassage = nil
                linkedNotePages = []
                notesExpanded = false
                if let id {
                    if model.document.bookID == id { readingNotesID = model.document.id }
                } else {
                    notesOpen = false
                    readingAreaSize = .zero
                    readingNotesID = nil
                }
            }
            .onChange(of: library) { _, open in
                // Leaving the Library without choosing a notebook forgets the choice.
                if !open { DispatchQueue.main.async { keepBookOnSwitch = false; notesAfterSwitch = false } }
            }
            .onChange(of: model.storageWarning) { _, warning in
                // Low or no space before a save, import or backup (KAN-26).
                guard let warning else { return }
                showToast(warning, symbol: "externaldrive.badge.exclamationmark")
                model.storageWarning = nil
            }
            .onAppear {
                seedTestBookIfAsked()
                ScanSession.shared.seedTestPagesIfAsked(notebooks: model.root)
                // An unclean close last time: say so, and whether a later save was recovered (KAN-76).
                // Checked once per launch, so a second window does not read the first one's mark.
                let previousOpen = !sessionCheckedThisLaunch && UserDefaults.standard.bool(forKey: SessionGuard.openKey)
                sessionCheckedThisLaunch = true
                UserDefaults.standard.set(true, forKey: SessionGuard.openKey)
                if let notice = SessionGuard.notice(previousSessionOpen: previousOpen, recoveredRevision: model.recoveredAtLaunch) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { showToast(notice, symbol: "lifepreserver") }
                }
                restoreNotebookLayout()
                restoreInkAndTool()
                restorePassageAtLaunch()
                resumeTemplateEdit(announce: true)
                Correspondences.current = CorrespondenceLibrary(notebooks: model.root).load()
                if whatsNewSeen != WhatsNew.edition {
                    // A first launch has the welcome card instead.
                    if welcomeSeen { showingWhatsNew = true }
                    whatsNewSeen = WhatsNew.edition
                }
                if let requestedNotebook, requestedNotebook != model.document.id, model.books.contains(requestedNotebook) {
                    openFromLibrary(requestedNotebook)
                }
                // A window opened for one notebook goes straight to it, not Home.
                if requestedNotebook != nil { shellPlace = nil }
                // A Shortcut or widget that launched the app (E14); Siri learns the notebook names.
                handlePendingRoute()
                GrimoireShortcuts.updateAppShortcutParameters()
                checkAutomaticBackup()
            }
            .onOpenURL { url in openRouteURL(url) }
            .onReceive(AppRouter.shared.$pending) { route in if route != nil { handlePendingRoute() } }
            .onChange(of: scenePhase) { _, phase in if phase == .active { handlePendingRoute(); checkAutomaticBackup() } }
            .onChange(of: inkColor) { _, _ in storeInk() }
            .onChange(of: eraseInk) { _, on in
                if !on { eraserPinned = false; knife = false }
                storeTool()
            }
            .onChange(of: smudgeInk) { _, _ in storeTool() }
            .task(id: automaticOCR && !recognizing && scenePhase == .active ? pendingRecognition : nil) {
                guard automaticOCR, !recognizing, scenePhase == .active,
                      let request = pendingRecognition else { return }
                do {
                    try await indexHandwritingAfterPause(model, notebookID: request.notebookID,
                                                         pageID: request.pageID, language: recognitionLanguage)
                } catch is CancellationError {
                    return
                } catch {
                    model.status = "Automatic recognition failed. \(error.localizedDescription)"
                }
            }
    }
    @AppStorage("grimoire.colors.palettes") var paletteJSON="[]"
    @AppStorage("grimoire.colors.activePalette") var paletteID=""
    @State var paletteName=""
    @State var importingSwatches = false
    enum ColorSection: String, CaseIterable, Identifiable {
        case wheel = "Wheel", values = "Values", palettes = "Palettes"
        var id: Self { self }
    }

    @State var colorSection: ColorSection = .wheel
    @State var colorAtOpen: String? = nil
    @State var switching = false
    @State var commandPaletteOpen = false
    @State var pendingCommand: (() -> Void)? = nil
    @AppStorage("grimoire.daily.notebook") var dailyNotebookID = ""

    @State var searchSeed = ""
    @State var searchAfterSwitcher = false

    @State var hexDraft = ""
    @AppStorage("grimoire.hover.help") var hoverHelpEnabled=true
    enum SettingsCategory: String, CaseIterable, Identifiable {
        case appearance = "Appearance", drawing = "Drawing", pencil = "Apple Pencil"
        case organising = "Organizing and calm"
        case notebook = "Notebook", storage = "Storage", about = "About", help = "Help"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .appearance: "circle.lefthalf.filled"
            case .drawing: "paintbrush"
            case .pencil: "applepencil"
            case .organising: "checklist"
            case .notebook: "book.closed"
            case .storage: "internaldrive"
            case .about: "info.circle"
            case .help: "questionmark.circle"
            }
        }
    }

    @State var settingsCategory: SettingsCategory = .appearance
    /// Words typed in Settings › Help (E17).
    @State var helpQuery = ""

    @State var libraryBytes: Int64?
    @State var selectingLayers=false
    @State var selectedLayers:Set<UUID>=[]
    @State var collapsedGroups:Set<UUID>=[]
    @State var soloLayer:UUID?
    @State var layerActionMessage:String?
}
