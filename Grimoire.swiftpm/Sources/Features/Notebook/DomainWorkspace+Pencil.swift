import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Apple Pencil squeeze and shortcuts, split from DomainWorkspace.swift.
extension DomainWorkspace {
    func squeeze(at windowPoint:CGPoint?){
        guard !focus,!library,!settingsOpen,!transforming else{return}
        switch squeezeAction {
        case "Quick actions":
            let next = !quickActions
            closePanels()
            if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));quickActions=true}
        case "Eraser":closePanels();toggleEraser()
        case "Brushes":
            let next = !studio
            closePanels()
            eraseInk = false
            smudgeInk = false
            if next { panelPlacement = .hover(quickMenuCoordinates.local(windowPoint)); studio = true }
        case "Undo":model.undo()
        default:let next = !colors;closePanels();if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));colors=true}
        }
    }
    func runShortcut(_ action:PencilShortcut){
        let nextPlacement=panelPlacement.afterSelecting(action)
        if action == .smudge { setToolMode(.draw) }
        closePanels()
        panelPlacement=nextPlacement
        switch action {
        case .brush:
            if toolMode == .write && activeWritingLayer == nil { activatePen() }
            else { eraseInk = false; smudgeInk = false }
        case .brushes:eraseInk=false;smudgeInk=false;studio=true
        case .eraser:useEraser()
        case .knife:useKnife()
        case .smudge:
            if currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil {eraseInk=false;smudgeInk=true}
            else {model.status="Select an advanced brush layer to smudge";statusAlert=true}
        case .colors:colors=true
        case .eyedropper:pickingColor = !precisionMode
        case .layers:layers=true
        case .pages:pages=true
        case .undo:model.undo()
        case .redo:model.redo()
        case .fit:fit += 1
        case .focus:focus.toggle()
        case .newLayer:add(toolMode == .write ? .vectorInk : .raster)
        case .templatePage:choosingPageTemplate=true
        case .pageCard:pageCardOpen.toggle()
        case .book:
            if model.document.bookID != nil { toggleBook() }
            else { model.status="This notebook has no book. Import one from the Library with Read a book.";statusAlert=true }
        case .command:drawingCommand=true
        case .capture:startCapture()
        case .now:showingNow=true
        case .timer:Organiser.shared.timerShown=true
        case .none:break
        }
    }
    func shortcutEnabled(_ action:PencilShortcut)->Bool {
        switch action {
        case .none:return false
        case .undo:return model.history.canUndo
        case .redo:return model.history.canRedo
        case .book:return model.document.bookID != nil
        case .knife:return currentLayer?.kind == .vectorInk
        default:return true
        }
    }
    var squeezeMenu:some View {
        VStack(alignment:.leading,spacing:7){
            HStack{Label("Quick actions · \(pencilContext.rawValue)",systemImage:"sparkles").manuscriptText(.caption).fontWeight(.semibold);Spacer(minLength:0);Button{closePanels();settingsOpen=true}label:{Image(systemName:"slider.horizontal.3").frame(width:32,height:32)}.buttonStyle(.plain).grimoireTip("Customize squeeze shortcuts")}
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:3),spacing:6){
                    ForEach(Array(squeezeShortcuts(pencilContext).enumerated()),id:\.offset){ item in
                        Button{runShortcut(item.element)}label:{
                            VStack(spacing:4){Image(systemName:item.element.symbol).font(.grimoireSymbol(size: 19));Text(item.element.rawValue).manuscriptText(.caption).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)}
                                .frame(maxWidth:.infinity).frame(height:56)
                                .background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))
                        }.buttonStyle(.plain).disabled(!shortcutEnabled(item.element)).opacity(shortcutEnabled(item.element) ? 1 : 0.42).grimoireTip(item.element.rawValue, detail: HoverHelp.detail(item.element.rawValue))
                    }
                }
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(ReleaseAppearance.Spacing.control)
    }
    func slotBinding(_ index:Int)->Binding<PencilShortcut> {
        let context = editingPencilContext
        return Binding(get:{squeezeShortcuts(context)[index]},
                       set:{setSqueezeSlots(context, PencilQuickMenu.replacing(squeezeRaw(context),slot:index,with:$0,defaults:context.defaults))})
    }

    // MARK: Pencil Pro shortcuts (E7)

    /// Reading while the book is open beside the page, otherwise the kind of tool in hand.
    var pencilContext: PencilContext { readingBookID != nil ? .read : (toolMode == .write ? .write : .draw) }
    func squeezeRaw(_ context: PencilContext) -> String {
        switch context { case .write: return squeezeSlotsWrite; case .draw: return squeezeSlots; case .read: return squeezeSlotsRead }
    }
    func setSqueezeSlots(_ context: PencilContext, _ raw: String) {
        switch context { case .write: squeezeSlotsWrite = raw; case .draw: squeezeSlots = raw; case .read: squeezeSlotsRead = raw }
    }
    func squeezeShortcuts(_ context: PencilContext) -> [PencilShortcut] {
        PencilQuickMenu.decode(squeezeRaw(context), defaults: context.defaults)
    }

    /// Double-tap does what was chosen for writing or for drawing.
    func pencilDoubleTap() {
        guard !focus, !library, !settingsOpen else { return }
        switch toolMode == .write ? doubleTapWrite : doubleTapDraw {
        case "Eyedropper": runShortcut(.eyedropper)
        case "Colors": let next = !colors; closePanels(); colors = next
        case "Undo": model.undo()
        case "Quick actions": let next = !quickActions; closePanels(); if next { panelPlacement = .hover(nil); quickActions = true }
        case "Page card": pageCardOpen.toggle()
        case "Draw a command": drawingCommand.toggle()
        case "Capture": startCapture()
        case "Scribe's knife": if scraping { eraseInk = false } else { useKnife() }
        case "Nothing": break
        default: toggleEraser()
        }
    }
    static let doubleTapChoices = ["Eraser", "Scribe's knife", "Eyedropper", "Colors", "Undo", "Quick actions", "Page card", "Draw a command", "Capture", "Nothing"]

    /// Squeeze held: rolling steps the brush size or the undo history; a sideways sweep turns the page.
    func pencilHold(_ gesture: PencilHoldGesture, on pageID: UUID) {
        switch gesture {
        case .dial(let ticks):
            switch squeezeDial {
            case "Undo history":
                for _ in 0..<abs(ticks) {
                    if ticks > 0 { guard model.history.canRedo else { break }; model.redo() }
                    else { guard model.history.canUndo else { break }; model.undo() }
                }
                pencilDialText = ticks > 0 ? "Redo" : "Undo"
            case "Off":
                break
            default:
                let fraction = min(1, max(0, sizeFraction.wrappedValue + Double(ticks) * 0.04))
                sizeFraction.wrappedValue = fraction
                pencilDialSized = true
                pencilDialText = "Size \(Int((fraction * 100).rounded()))%"
            }
        case .flick(let offset):
            guard squeezeFlick else { return }
            turnPage(from: pageID, by: offset)
            pencilDialText = offset > 0 ? "Next page" : "Previous page"
        case .ended:
            if pencilDialSized { commitToolSize(false); pencilDialSized = false }
            let shown = pencilDialText
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if pencilDialText == shown { pencilDialText = nil } }
        }
    }

    /// What the dial is doing, shown near the top of the page while squeeze is held.
    @ViewBuilder var pencilDialReadout: some View {
        if let text = pencilDialText {
            Label(text, systemImage: squeezeDial == "Undo history" && !text.contains("page") ? "clock.arrow.circlepath" : "dial.medium")
                .manuscriptText(.callout).monospacedDigit().fontWeight(.semibold)
                .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .padding(.top, ReleaseAppearance.Spacing.panel)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}
