import SwiftUI
import UIKit

struct NotebookCanvas: UIViewRepresentable {
    let page: DomainPage
    let selected: UUID?
    let fit: Int
    let eraseInk: Bool
    let smudgeInk: Bool
    let liveSize: Double
    let liveOpacity: Double
    let liveColor: UIColor
    let liveBrush: NativeBrush?
    let shapedEraser: Bool
    var knife = false
    let hoverEnabled: Bool
    let tapShortcuts: Bool
    let pickingColor: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onPickColor: (CGPoint) -> Void
    let transforming: Bool
    let wideGamut: Bool
    let liveMasks: Bool
    let embedded: Bool
    let writingWindow: WritingViewport?
    let onWritingAdvance: ((WritingViewport) -> Void)?
    let lassoEnabled: Bool
    let lassoRegion: LassoRegion?
    let lassoTransform: LassoTransform
    let onLasso: (LassoRegion?) -> Void
    let onLassoMove: (LassoTransform) -> Void
    let onTap: () -> Void
    let onSqueeze: (CGPoint?) -> Void
    let onTransform: (UUID, LayerTransform) -> Void
    let objectFocus: CanvasObjectFocus?
    var exitPageOnly: (() -> Void)? = nil
    var pageMenu: (() -> Void)? = nil
    var readingPosition: ReadingPositionBridge? = nil
    var holdToPick = true
    var onHoldPickedColor: ((UIColor) -> Void)? = nil
    var palmGuard = true
    var fingerMovesPage = false
    var neighbors: (previous: DomainPage?, next: DomainPage?) = (nil, nil)
    /// The page on the other side of this leaf, when it shows through (KAN-150).
    var back: DomainPage? = nil
    /// A finger tap on the page, from 0 to 1 across and down. Nil leaves taps alone.
    var onPageTap: ((CGPoint) -> Void)? = nil
    /// Continuous scrolling: where a stroke written past the foot of the page goes (KAN-21).
    var pageBreak: (gap: Double, scale: Double, carry: ([VectorInkStroke]) -> Void)? = nil
    var onTurnPage: ((Int) -> Void)? = nil
    /// nil hides the ribbon (spreads, continuous pages and partner pages).
    var ribbon: RibbonView.Placement? = nil
    var onRibbon: ((RibbonView.Action) -> Void)? = nil
    /// Sticky notes and clips; shown on single pages only.
    var attachments: [PageAttachment]? = nil
    var onAttachment: ((AttachmentAction) -> Void)? = nil
    /// Pages before and after this one, drawn as the notebook's edge; nil hides it.
    var pageStack: (before: Int, after: Int)? = nil
    /// Every page, for riffling along the edge; empty turns it off.
    var riffle: [DomainPage] = []
    var onRiffle: ((Int) -> Void)? = nil
    var onEraseHighlights: ((UUID, [LassoPoint], Double) -> Void)? = nil
    var onCircleSelect: ((UUID, UUID, UUID, LassoRegion) -> Void)? = nil
    var onPencilLift: ((UUID, Double) -> Void)? = nil
    var onPencilHold: ((PencilHoldGesture) -> Void)? = nil
    /// Command mode: the next Pencil stroke is a symbol, given as fractions of the page.
    var commandCapture = false
    /// Holding the Pencil flat over the page shows the guides.
    var flatPencilGuides = false
    var airGestures = false
    var onAirGesture: ((AirGesture, CGPoint) -> Void)? = nil
    var onHoverPreview: ((SigilPoint?, CGPoint?) -> Void)? = nil
    var onCommandStroke: (([SigilPoint]) -> Void)? = nil
    var onCommandCancel: (() -> Void)? = nil
    /// The colour around the page; beside a book, the book's paper (E16).
    var desk: UIColor? = nil
    var split: ReadingSplit? = nil
    var savePairZoom: ((Double) -> Void)? = nil
    var onWritingContact: ((Bool) -> Void)? = nil
    let changed: (UUID, UUID, Data) -> Void

    func makeUIView(context: Context) -> DynamicSurface { DynamicSurface() }
    func updateUIView(_ view: DynamicSurface, context: Context) {
        view.pageMenu = pageMenu
        let around = desk ?? ReleaseAppearance.desk
        if view.backgroundColor != around { view.backgroundColor = around }
        // Beside a book (where the desk takes the book's paper) the page starts at the top.
        view.pairZoom = split?.zoom
        view.savePairZoom = savePairZoom
        view.notesBookID = split?.book
        view.alignsPageToTop = desk != nil
        view.onWritingContact = onWritingContact
        view.readingPosition = readingPosition
        readingPosition?.surface = view
        view.exitPageOnly = exitPageOnly
        view.setEmbedded(embedded)
        view.wideGamut = wideGamut
        view.liveMasks = liveMasks
        view.shapedEraser = shapedEraser
        view.knife = knife
        view.onEraseHighlights = onEraseHighlights
        view.onCircleSelect = onCircleSelect
        view.onPencilLift = onPencilLift
        view.pageBreak = pageBreak
        view.onPencilHold = onPencilHold
        view.flatPencilGuides = flatPencilGuides
        view.airGestures = airGestures && onAirGesture != nil
        view.onAirGesture = onAirGesture
        view.onHoverPreview = onHoverPreview
        view.configureCommand(commandCapture && onCommandStroke != nil, tint: UIColor(ReleaseAppearance.accent),
                              onStroke: { onCommandStroke?($0) }, onCancel: { onCommandCancel?() })
        view.update(
            page, selected, fit, eraseInk, smudgeInk, liveSize, liveOpacity,
            liveColor, liveBrush, transforming, onTap, onSqueeze, onTransform, changed
        )
        view.holdToPick = holdToPick
        view.currentInk = liveColor
        view.onHoldPickedColor = onHoldPickedColor
        view.palmGuard = palmGuard
        view.fingerMovesPage = fingerMovesPage
        view.neighborPages = neighbors
        view.setBack(back, on: page.inkPaper)
        view.onPageTap = onPageTap
        view.onTurnPage = onTurnPage
        view.onRibbon = onRibbon
        view.setRibbon(ribbon)
        view.onAttachment = onAttachment
        view.setAttachments(attachments)
        view.setPageStack(pageStack)
        view.riffleList = riffle
        view.onRiffle = onRiffle
        if fingerMovesPage { view.prefetchNeighbors() }
        view.configureInteractions(
            hover: hoverEnabled, shortcuts: tapShortcuts, picking: pickingColor,
            size: liveSize, transforming: transforming, undo: onUndo, redo: onRedo, pick: onPickColor
        )
        view.setWritingWindow(writingWindow)
        view.configureWritingAdvance(onWritingAdvance, page: page, selected: selected)
        view.configureLasso(
            enabled: lassoEnabled, layer: selected, region: lassoRegion,
            transform: lassoTransform, onSelect: onLasso, onMove: onLassoMove
        )
        view.revealObject(objectFocus)
        view.restoreReadingPosition()
    }
}
