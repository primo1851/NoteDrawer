import Combine
import SwiftUI
import UIKit

/// How a sheet looked when its canvas went elsewhere. Only ever a picture: nothing edits it.
struct DeskStill: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView {
        let holder = UIView()
        holder.isUserInteractionEnabled = false
        return holder
    }
    func updateUIView(_ holder: UIView, context: Context) {
        guard view.superview !== holder else { return }
        holder.subviews.forEach { $0.removeFromSuperview() }
        view.frame = holder.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        holder.addSubview(view)
    }
}

/// What the desk needs from the workspace to write on a sheet where it lies.
@MainActor struct DeskWriting {
    /// The sheet with the live canvas.
    let live: PageAddress?
    /// That canvas, for the paper of that sheet and nothing else.
    let canvas: AnyView?
    /// The bar for that sheet, given what its Arrange button does.
    let tools: ((_ arrange: @escaping () -> Void) -> AnyView)?
    let stills: [PageAddress: UIView]
    let erasing: Bool
    let color: UIColor
    let contact: PassthroughSubject<Bool, Never>
    let connect: () -> Void
    let clearStill: (PageAddress) -> Void
    /// Gives the pages back to the fingers. Says why when the page could not be saved.
    let arrange: () -> String?
    let leave: () -> Void
}

extension DomainWorkspace {
    /// The sheet with the live canvas, while its page is the open one and is edited in this window.
    var deskSheet: PageAddress? {
        guard shellPlace == .desks, let deskLive, !model.following, deskLive.notebookID == model.document.id,
              deskLive.pageID == page.id else { return nil }
        return deskLive
    }

    var deskWriting: DeskWriting {
        let sheet = deskSheet
        return DeskWriting(
            live: sheet,
            canvas: sheet.map { AnyView(editableCanvas(page, embedded: true, sheet: $0)) },
            tools: sheet == nil ? nil : { AnyView(deskTools(arrange: $0)) },
            stills: deskStills, erasing: eraseInk, color: UIColor(inkColor), contact: toolContact,
            connect: {
                endHighlighter()
                connectDeskInk()
            },
            clearStill: { if deskStills[$0] != nil { deskStills[$0] = nil } },
            arrange: { arrangeDesk() },
            leave: {
                deskInk.close()
                leaveDeskWriting()
                deskStills = [:]
            })
    }

    private func connectDeskInk() {
        deskInk.connect(DeskInk.Workspace(
            sheet: { deskSheet },
            activate: { address, takingOver in writeOnDesk(address, takingOver: takingOver) },
            revision: { model.document.revision },
            payload: { LayerTree.find(page.layers, $0)?.payload ?? Data() },
            title: { model.title($0) },
            contact: { [toolContact, model] down in
                toolContact.send(down)
                model.penDown = down
                PencilPreviewActivity.contact(down)
                if !down {
                    WritingSound.shared.lifted()
                    eraserLifted()
                }
            },
            penDown: { model.penDown },
            status: { model.status }))
    }

    /// Moves the one live canvas to `address`. When it cannot, the sheet being written on keeps it.
    private func writeOnDesk(_ address: PageAddress, takingOver: Bool) -> DeskRefusal? {
        guard shellPlace == .desks else {
            return DeskRefusal(reason: "The desk closed before this ink was on its page.")
        }
        if deskSheet == address { return nil }
        let last = deskSheet
        let still = last.flatMap { deskInk.still(of: $0) }
        // Everything that can be known is checked before the canvas leaves the sheet it is on.
        let found: DomainPage?
        if let open = model.openDocument(address.notebookID) {
            found = open.pages.first { $0.id == address.pageID }
        } else {
            found = try? model.package(address.notebookID).previewPage(address.pageID)
        }
        guard let target = found else {
            return DeskRefusal(reason: "This page is unavailable. Its desk reference is still saved.")
        }
        if let reason = DeskPageSupport.refusal(for: target) { return DeskRefusal(reason: reason, help: .openPage) }
        let elsewhere = DeskRefusal(reason: "This notebook is being edited in another window.", help: .editHere)
        if !takingOver, NotebookOwnership.shared.isEditedElsewhere(address.notebookID, by: model) { return elsewhere }
        guard model.save() else { return DeskRefusal(reason: model.status) }
        if !model.tabs.ids.contains(address.notebookID), model.tabs.ids.count >= NotebookTabs.limit {
            return DeskRefusal(reason: "Six notebooks are open. Close one to write in this one.", help: .closeNotebook)
        }
        let before = model.document.id
        guard model.open(address.notebookID) else { return DeskRefusal(reason: model.status) }
        if model.following { model.editHere() }
        guard let opened = model.document.pages.first(where: { $0.id == address.pageID }),
              DeskPageSupport.layer(on: opened) != nil else {
            model.open(before)
            return DeskRefusal(reason: "This page changed while it was opening.")
        }
        let color = inkColor, erasing = eraseInk
        closePanels()
        clearLasso()
        transforming = false
        pickingColor = false
        soloLayer = nil
        if page.id != address.pageID { selectPage(address.pageID) }
        if let last, last != address { deskStills[last] = still }
        deskStills[address] = nil
        deskLive = address
        takeDeskPen(color: color, erasing: erasing)
        DeskStore.shared.update(layout: false) { $0.current.focused = address }
        return nil
    }

    /// The pen in hand goes from sheet to sheet. Opening a notebook brings back that notebook's own
    /// tools, so the one in hand is taken up again afterwards.
    func takeDeskPen(color: Color, erasing: Bool) {
        toolMode = .write
        selected = DeskPageSupport.layer(on: page)
        syncToolControls()
        inkColor = color
        eraseInk = erasing
        smudgeInk = false
    }

    private func arrangeDesk() -> String? {
        guard !model.penDown else { return nil }
        guard let last = deskSheet else {
            leaveDeskWriting()
            return nil
        }
        guard model.save() else { return model.status }
        let still = deskInk.still(of: last)
        leaveDeskWriting()
        deskStills[last] = still
        return nil
    }

    /// The open notebook goes back to its own canvas, tools and layout.
    func leaveDeskWriting() {
        guard deskLive != nil else { return }
        deskLive = nil
        restoreNotebookLayout()
        if let place = libraryPositions[model.document.id], place.pageID == page.id,
           !writingMode, !continuous, !spreadMode {
            readingPosition.pending = place
        }
    }

    /// The double tap on the desk: the choices that need no panel, and the eraser for the rest.
    func deskDoubleTap() {
        switch doubleTapWrite {
        case "Undo": model.undo()
        case "Nothing": break
        default: eraseInk.toggle()
        }
    }

    /// The pen, the eraser and the inks for the sheet being written on, in one small bar.
    func deskTools(arrange: @escaping () -> Void) -> some View {
        ViewThatFits(in: .horizontal) {
            deskToolRow(inks: true, arrange: arrange)
            deskToolRow(inks: false, arrange: arrange)
            ScrollView(.horizontal, showsIndicators: false) { deskToolRow(inks: false, arrange: arrange) }
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(WritingToolVisibility(contact: toolContact, enabled: hideToolsWhileWriting))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
    }

    private func deskToolRow(inks: Bool, arrange: @escaping () -> Void) -> some View {
        HStack(spacing: DrawingPaletteLayout.gap) {
            tool("pencil.line", "Pen", active: !eraseInk) { eraseInk = false }
            tool("eraser", "Eraser", active: eraseInk) { eraseInk = true }
            ColorPicker("Ink color", selection: $inkColor, supportsOpacity: false)
                .labelsHidden()
                .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
            if inks { ForEach(islandInks, id: \.self) { recentInk($0) } }
            tool("arrow.uturn.backward", "Undo") { model.undo() }.disabled(!model.history.canUndo)
            tool("arrow.uturn.forward", "Redo") { model.redo() }.disabled(!model.history.canRedo)
            tool("hand.draw", "Arrange sheets", action: arrange)
        }
        .padding(DrawingPaletteLayout.padding)
        .modifier(WorkspacePanelStyle(radius: ReleaseAppearance.Radius.sheet))
    }
}
