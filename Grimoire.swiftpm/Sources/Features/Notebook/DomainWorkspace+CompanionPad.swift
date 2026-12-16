import SwiftUI
import UIKit

/// What a hold changed, to put back when it is let go.
struct PadReturn {
    var eraseInk: Bool
    var smudgeInk: Bool
    var highlighting: Bool
    var inkColor: Color
    var size: Double
    var selected: UUID?
}

/// E20 in the workspace: the companion pad's place on screen, what its buttons and dial do,
/// and its settings.
extension DomainWorkspace {
    /// The tool in use, by name, for the pad's Last tool.
    var padToolKey: String { eraseInk ? "erase" : smudgeInk ? "smudge" : highlighting ? "highlight" : "pen" }

    func usePadTool(_ key: String) {
        switch key {
        case "erase": endHighlighter(); smudgeInk = false; eraseInk = true
        case "smudge": endHighlighter(); eraseInk = false; smudgeInk = true
        case "highlight": eraseInk = false; smudgeInk = false; if !highlighting { startHighlighter() }
        default: eraseInk = false; smudgeInk = false; endHighlighter()
        }
    }

    var padContext: PadContext { readingBookID != nil ? .read : (toolMode == .write ? .write : .draw) }

    func padRaw(_ context: PadContext) -> String {
        switch context {
        case .write: return padSetWrite
        case .draw: return padSetDraw
        case .read: return padSetRead
        }
    }

    func padSet(_ context: PadContext) -> PadSet { PadSet.decode(padRaw(context), context: context) }

    func storePadSet(_ set: PadSet, for context: PadContext) {
        switch context {
        case .write: padSetWrite = set.encoded()
        case .draw: padSetDraw = set.encoded()
        case .read: padSetRead = set.encoded()
        }
    }

    // MARK: On screen

    @ViewBuilder var companionPadLayer: some View {
        if padShown && !library && !focus && !precisionMode {
            GeometryReader { area in
                companionPad(in: area.size)
                    .position(x: padX * area.size.width + padDrag.width, y: padY * area.size.height + padDrag.height)
                    .onAppear { padShownChanged() }
                    .onDisappear { padShownChanged() }
                    .onChange(of: padToolKey) { old, _ in if padHeld == nil { padPreviousTool = old } }
            }
        }
    }

    private func companionPad(in size: CGSize) -> some View {
        let set = padSet(padContext)
        let count = CGFloat(PadSet.slots)
        let height = count * CompanionPadStack.buttonSide + count * CompanionPadStack.spacing + CompanionPadStack.dialSide
        return VStack(spacing: 4) {
            padHandle(in: size)
            CompanionPadControls(set: set, held: padHeld, tint: UIColor(ReleaseAppearance.accent)) { event in
                handlePad(event)
            }
            .frame(width: CompanionPadStack.dialSide, height: height)
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet, style: .continuous).strokeBorder(ReleaseAppearance.border.opacity(0.8)))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Companion pad")
    }

    private func padHandle(in size: CGSize) -> some View {
        Image(systemName: layoutLocked ? "lock.fill" : "line.3.horizontal")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: CompanionPadStack.dialSide, height: 26)
            .contentShape(Rectangle())
            .gesture(padDragGesture(in: size), including: layoutLocked ? .none : .all)
        .contextMenu {
            Button(layoutLocked ? "Unlock the layout" : "Lock the layout", systemImage: layoutLocked ? "lock.open" : "lock") {
                layoutLocked.toggle()
            }
            Button("Choose the buttons", systemImage: "slider.horizontal.3") {
                editingPadContext = padContext
                settingsCategory = .organising
                settingsOpen = true
            }
            Button("Hide the pad", systemImage: "eye.slash") { padShown = false }
        }
        .accessibilityLabel(layoutLocked ? "Companion pad is locked in place" : "Move the companion pad")
        .grimoireTip("Companion pad", detail: "Drag to move. Touch and hold for its buttons, the lock, or to hide it.")
    }

    private func padDragGesture(in bounds: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { padDrag = $0.translation }
            .onEnded { value in
                let x = min(0.96, max(0.04, padX + value.translation.width / max(1, bounds.width)))
                let y = min(0.9, max(0.1, padY + value.translation.height / max(1, bounds.height)))
                var settle = Transaction()
                settle.disablesAnimations = true
                withTransaction(settle) { padX = x; padY = y; padDrag = .zero }
                Haptics.tap()
            }
    }

    private func padShownChanged() {
        // A hold never outlives the pad.
        if padHeld != nil { releasePadHold() }
    }

    // MARK: Buttons and dial

    func handlePad(_ event: PadEvent) {
        let latch = padSet(padContext).latch
        switch event {
        case .down(let button):
            if case .hold(let hold) = button, !latch { startPadHold(hold) }
        case .up(let button, let inside):
            switch button {
            case .hold(let hold):
                if latch {
                    guard inside else { return }
                    if padHeld == hold { releasePadHold() } else { if padHeld != nil { releasePadHold() }; startPadHold(hold) }
                } else if padHeld == hold {
                    releasePadHold()
                }
            case .tap(let tap):
                if inside { runPadTap(tap) }
            case .empty:
                break
            }
        case .dial(let steps):
            turnPadDial(steps)
        case .dialEnded:
            finishPadDial()
        case .dialCentre:
            var set = padSet(padContext)
            let all = PadDial.allCases
            let next = all[((all.firstIndex(of: set.dial) ?? 0) + 1) % all.count]
            set.dial = next
            storePadSet(set, for: padContext)
            pencilDialText = "Dial: " + next.rawValue
            finishPadDial()
        }
    }

    func startPadHold(_ hold: PadHold) {
        padReturn = PadReturn(eraseInk: eraseInk, smudgeInk: smudgeInk, highlighting: highlighting, inkColor: inkColor,
                              size: toolSize, selected: selected)
        Haptics.tap()
        padHeld = hold
        switch hold {
        case .erase:
            endHighlighter()
            smudgeInk = false
            eraseInk = true
        case .lasso:
            endHighlighter()
            if !(transforming && lassoMode) { toggleSelection(lasso: true) }
        case .eyedropper:
            pickingColor = !precisionMode
        case .highlighter:
            if !highlighting { startHighlighter() }
        case .secondInk:
            if let hex = islandInks.first { inkColor = swatchColor(hex: hex) }
        case .straightLine:
            VectorInkView.drawStraight = true
        case .movePage:
            VectorInkView.pencilMovesPage = true
        case .thinner, .thicker:
            sizeFraction.wrappedValue = controlRange.fraction(toolSize * hold.sizeFactor)
        case .newLayer:
            var layer = DomainLayer.vectorInk()
            if let current = currentLayer, current.kind == .vectorInk {
                layer.vectorBrushProfile = current.vectorBrushProfile
                layer.brushSize = current.brushSize
            }
            model.execute([.addLayer(page.id, layer)])
            selected = layer.id
        }
    }

    func releasePadHold() {
        guard let hold = padHeld else { return }
        let back = padReturn
        padHeld = nil
        padReturn = nil
        switch hold {
        case .erase:
            eraseInk = back?.eraseInk ?? false
            smudgeInk = back?.smudgeInk ?? false
        case .lasso:
            // The selection stays, to be moved; the pen ends it as usual.
            break
        case .eyedropper:
            pickingColor = false
        case .highlighter:
            if back?.highlighting != true { endHighlighter() }
        case .secondInk:
            if let color = back?.inkColor { inkColor = color }
        case .straightLine:
            VectorInkView.drawStraight = false
        case .movePage:
            VectorInkView.pencilMovesPage = false
        case .thinner, .thicker:
            if let size = back?.size { sizeFraction.wrappedValue = controlRange.fraction(size) }
        case .newLayer:
            // What was written stays on its own layer; the next stroke goes back where it was.
            if let id = back?.selected { selected = id }
        }
    }

    func runPadTap(_ tap: PadTap) {
        switch tap {
        case .undo: model.undo()
        case .redo: model.redo()
        case .swapInks:
            if let hex = islandInks.first {
                rememberColor()
                inkColor = swatchColor(hex: hex)
            }
        case .nextPage: navigate(1)
        case .previousPage: navigate(-1)
        case .capture: startCapture()
        case .now: closePanels(); showingNow = true
        case .timer: organiser.timerShown.toggle()
        case .toggleIsland: islandHidden.toggle()
        case .lastTool:
            let now = padToolKey
            usePadTool(padPreviousTool ?? (now == "pen" ? "erase" : "pen"))
            padPreviousTool = now
        }
    }

    func turnPadDial(_ steps: Int) {
        guard steps != 0 else { return }
        switch padSet(padContext).dial {
        case .size:
            let fraction = min(1, max(0, sizeFraction.wrappedValue + Double(steps) * 0.04))
            sizeFraction.wrappedValue = fraction
            pencilDialText = "Size \(Int((fraction * 100).rounded()))%"
        case .opacity:
            let value = min(1, max(0.05, toolOpacityBinding.wrappedValue + Double(steps) * 0.05))
            toolOpacityBinding.wrappedValue = value
            pencilDialText = "Opacity \(Int((value * 100).rounded()))%"
        case .undoHistory:
            for _ in 0..<abs(steps) {
                if steps > 0 { guard model.history.canRedo else { break }; model.redo() }
                else { guard model.history.canUndo else { break }; model.undo() }
            }
            pencilDialText = steps > 0 ? "Redo" : "Undo"
        case .pages:
            navigate(steps > 0 ? 1 : -1)
            pencilDialText = "Page \(pageIndex + 1) of \(model.document.pages.count)"
        case .zoom:
            NotificationCenter.default.post(name: DynamicSurface.padZoom, object: pow(1.1, Double(steps)))
            pencilDialText = steps > 0 ? "Zoom in" : "Zoom out"
        case .parallelAngle:
            parallelAngle = min(90, max(0, parallelAngle + Double(steps) * 5))
            refreshParallelNib()
            pencilDialText = "Nib angle \(Int(parallelAngle))°"
        }
    }

    func finishPadDial() {
        if padSet(padContext).dial == .size { commitToolSize(false) }
        let shown = pencilDialText
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if pencilDialText == shown { pencilDialText = nil } }
    }

    // MARK: Settings

    var companionPadSettings: some View {
        let set = padSet(editingPadContext)
        return Section {
            Toggle("Show the companion pad", isOn: $padShown)
            Picker("Buttons for", selection: $editingPadContext) {
                ForEach(PadContext.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            ForEach(0..<PadSet.slots, id: \.self) { slot in
                Picker("Button \(slot + 1)", selection: Binding(
                    get: { set.buttons.indices.contains(slot) ? set.buttons[slot] : .empty },
                    set: { storePadSet(padSet(editingPadContext).replacing(slot: slot, with: $0), for: editingPadContext) }
                )) {
                    ForEach(PadButton.choices) { choice in
                        Label(choice.isHold ? "Hold: " + choice.title : choice.title, systemImage: choice.symbol).tag(choice)
                    }
                }
            }
            Picker("Dial", selection: Binding(
                get: { set.dial },
                set: { value in var next = padSet(editingPadContext); next.dial = value; storePadSet(next, for: editingPadContext) }
            )) {
                ForEach(PadDial.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
            }
            Toggle("Tap hold buttons on and off", isOn: Binding(
                get: { set.latch },
                set: { value in var next = padSet(editingPadContext); next.latch = value; storePadSet(next, for: editingPadContext) }
            ))
            Button("Back to the standard buttons") { storePadSet(PadSet.standard(editingPadContext), for: editingPadContext) }
        } header: {
            Text("Companion pad")
        } footer: {
            Text("A pad for your other hand. Hold a button and the Pencil erases, lassos, picks a colour, highlights or uses your second ink until you let go. Turn the dial for size, opacity, undo, pages or the Parallel pen's angle; tap its middle to change what it turns. Writing, drawing and reading each keep their own buttons.")
        }
        .listRowBackground(ReleaseAppearance.panel)
    }
}
