import Foundation

func testG5Adapttorotationandwindowsize() {
    let none = CGRect.zero
    let landscape = arrangement(for: CGSize(width: 1180, height: 820), keyboard: none, largeText: false)
    let portrait = arrangement(for: CGSize(width: 820, height: 1180), keyboard: none, largeText: false)
    let narrow = arrangement(for: CGSize(width: 320, height: 820), keyboard: none, largeText: false)
    precondition(landscape == .beside && portrait == .stacked && narrow == .single)

    // The other widths of the fixture, and text at the accessibility sizes.
    func fits(_ width: CGFloat, _ height: CGFloat, large: Bool = false) -> WorkspaceArrangement {
        arrangement(for: CGSize(width: width, height: height), keyboard: none, largeText: large)
    }
    precondition(fits(744, 1133) == .stacked && fits(507, 820) == .stacked && fits(800, 480) == .single)
    precondition(fits(840, 700) == .beside && fits(839, 700) == .stacked && fits(840, 1000) == .stacked)
    precondition(fits(1180, 820, large: true) == .beside && fits(860, 700, large: true) != .beside)
    precondition(fits(0, 0) == .single && fits(.nan, 820) == .single && fits(.infinity, 820) == .single)

    // A keyboard takes height. It does not turn the screen, and beside a page it takes the
    // same from both, so nothing is won by hiding one of them.
    func typing(_ width: CGFloat, _ height: CGFloat, _ keyboard: CGFloat) -> WorkspaceArrangement {
        arrangement(for: CGSize(width: width, height: height),
                    keyboard: CGRect(x: 0, y: height - keyboard, width: width, height: keyboard), largeText: false)
    }
    precondition(typing(1180, 820, 420) == .beside && typing(820, 1180, 400) == .stacked)
    precondition(typing(1024, 1366, 500) == .stacked, "Portrait with a keyboard is still portrait")
    precondition(typing(744, 820, 330) == .single)
    // A floating keyboard covers part of the page and can be moved. It takes no height.
    let floating = CGRect(x: 200, y: 700, width: 320, height: 260)
    precondition(arrangement(for: CGSize(width: 744, height: 1000), keyboard: floating, largeText: false) == .stacked)
    print("PASS: a reference goes beside, above or behind the page by the room there is, with and without a keyboard")
}

func testG5PanesKeepTheSharedMeasures() {
    let wide = WorkspaceFit(area: CGSize(width: 1180, height: 764))
    precondition(wide.arrangement == .beside && abs(wide.editor.width - 727) < 0.5 && abs(wide.reference.width - 409) < 0.5)
    precondition(wide.reference.minX == 16 && wide.editor.maxX == 1164 && abs(wide.editor.minX - wide.reference.maxX - 12) < 0.001)
    let tall = WorkspaceFit(area: CGSize(width: 820, height: 1124))
    precondition(tall.arrangement == .stacked && abs(tall.reference.height - 1124 * 0.32) < 0.001)
    precondition(tall.editor.minY == tall.reference.maxY + 12 && tall.editor.maxY == 1108 && tall.editor.width == 788)
    let narrow = WorkspaceFit(area: CGSize(width: 320, height: 764))
    precondition(narrow.strip.height >= 44 && narrow.strip.width == 320 && narrow.editor.minY == narrow.strip.maxY)
    precondition(narrow.editor.maxY == 764 && narrow.reference == narrow.editor, "One surface at a time, in the same place")
    precondition(wide.strip.isEmpty && tall.strip.isEmpty)

    // Every pane stays on screen and clear of the keyboard, the editor never under its smallest size
    // where another pane is on show.
    for width in stride(from: CGFloat(300), through: 1400, by: 37.3) {
        for height in stride(from: CGFloat(200), through: 1400, by: 41.7) {
            for keyboard in [CGFloat(0), 70, 420] where keyboard < height {
                let area = CGSize(width: width, height: height)
                let keys = WorkspaceFit.keyboard(over: area, leaving: CGSize(width: width, height: height - keyboard))
                let usable = CGRect(x: 0, y: 0, width: width, height: height - keyboard).insetBy(dx: -0.001, dy: -0.001)
                for held in [nil, WorkspaceArrangement.beside, .stacked, .single] {
                    let fit = WorkspaceFit(area: area, keyboard: keys, holding: held)
                    precondition(usable.contains(fit.editor) && usable.contains(fit.reference) && usable.contains(fit.strip))
                    precondition(held == nil || fit.arrangement == held)
                    precondition(fit.arrangement == .single || !fit.editor.intersects(fit.reference))
                    if held == nil, fit.arrangement != .single { precondition(fit.editor.width >= 360) }
                    if held == nil, fit.arrangement == .stacked { precondition(fit.editor.height >= 320) }
                }
            }
        }
    }
    // The area measured without the keyboard can be a frame behind a turn. It is not used then.
    precondition(WorkspaceFit.keyboard(over: CGSize(width: 820, height: 1124), leaving: CGSize(width: 1180, height: 764)).isEmpty)
    precondition(WorkspaceFit.keyboard(over: CGSize(width: 1180, height: 700), leaving: CGSize(width: 1180, height: 764)).isEmpty)
    print("PASS: reference and editor keep the shared margins, share and smallest sizes, clear of the keyboard")
}

func testG5OneTransitionAfterContactEnds() {
    var fitter = WorkspaceFitter()
    let landscape = CGSize(width: 1180, height: 764), portrait = CGSize(width: 820, height: 1124)
    fitter.offer(landscape)
    precondition(fitter.arrangement == .beside)
    // Turned under the Pencil: it waits for the lift, and changes once to where it ended.
    fitter.contact(true)
    fitter.offer(CGSize(width: 500, height: 500))
    fitter.offer(portrait)
    precondition(fitter.arrangement == .beside)
    fitter.contact(false)
    precondition(fitter.arrangement == .stacked)
    // Turned and turned back under the Pencil: nothing changes.
    fitter.contact(true)
    fitter.offer(landscape)
    fitter.offer(portrait)
    fitter.contact(false)
    precondition(fitter.arrangement == .stacked)
    // A size that wavers by a fraction around a limit settles on the first answer.
    fitter.offer(CGSize(width: 840.2, height: 764))
    precondition(fitter.arrangement == .beside)
    for width in [839.8, 840.1, 839.4, 840.4] {
        fitter.offer(CGSize(width: width, height: 764))
        precondition(fitter.arrangement == .beside)
    }
    fitter.offer(CGSize(width: 838, height: 764))
    precondition(fitter.arrangement == .stacked)
    // Slow resizing is not a waver: it adds up.
    for step in 1...10 { fitter.offer(CGSize(width: 838 + Double(step) * 0.4, height: 764)) }
    precondition(fitter.arrangement == .beside)
    // Text size counts even when nothing moved.
    fitter.offer(CGSize(width: 842, height: 764), largeText: true)
    precondition(fitter.arrangement != .beside)
    print("PASS: one arrangement at a time, changed after the Pencil lifts and steady at fractional sizes")
}

func testG5TypingDoesNotTurnTheBook() {
    let pair = ReadingSplit(book: UUID(), notebook: UUID(), width: 0.6, height: 0.55, below: true)
    precondition(ReadingGeometry(width: 820, height: 1124, split: pair).axis == .vertical)
    let typing = ReadingGeometry(width: 820, height: 724, split: pair, keyboard: 400)
    precondition(typing.axis == .vertical && typing.panelExtent <= 724 - 240 && typing.panelExtent >= 260)
    // With hardly any room left the notes, where the typing is, keep what there is.
    let cramped = ReadingGeometry(width: 640, height: 420, split: pair, keyboard: 400)
    precondition(cramped.axis == .vertical && cramped.panelExtent >= 260 && cramped.panelExtent <= 420)
    precondition(ReadingGeometry(width: 1180, height: 364, split: pair, keyboard: 400).axis == .horizontal)

    var type = BookTypography()
    func columns(_ width: Double, _ height: Double) -> Int { ReaderSpread(width: width, height: height, typography: type).columns }
    precondition(columns(900, 700) == 2 && columns(899.67, 700) == 2 && columns(898, 700) == 1)
    precondition(ReaderSpread(width: 899.67, height: 700, typography: type).pageWidth == 899.67 / 2)
    type.columns = 2
    precondition(columns(800.3, 800) == columns(800, 800.3))
    print("PASS: a keyboard leaves the book above its notes, and fractions of a point leave its columns")
}

func testG5DrawingAreaStaysClear() {
    let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
    let half = CGRect(x: -50, y: 0, width: 100, height: 100)
    precondition(WorkspaceFit.clearShare(of: canvas, under: []) == 1)
    precondition(abs(WorkspaceFit.clearShare(of: canvas, under: [half, half, CGRect(x: 0, y: 0, width: 50, height: 20)]) - 0.5) < 1e-9)
    precondition(WorkspaceFit.clearShare(of: canvas, under: [half, CGRect(x: 40, y: 40, width: 20, height: 20)]) == 0.48)
    precondition(WorkspaceFit.clearShare(of: canvas, under: [CGRect(x: 200, y: 0, width: 9, height: 9), .null]) == 1)
    precondition(WorkspaceFit.clearShare(of: .zero, under: [half]) == 0)
    // Panels closed: the control row and the longest palette, wherever it is docked.
    for size in [CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180)] {
        for vertical in [true, false] {
            let screen = CGRect(origin: .zero, size: size)
            let row = CGRect(x: 0, y: 0, width: size.width, height: WorkspaceFit.controlRow)
            let palette = DrawingPaletteLayout(size: CGSize(width: size.width, height: size.height - row.height), preferVertical: vertical,
                                               adjustable: true, guidesPinned: true, calm: false).footprint
            let clear = WorkspaceFit.clearShare(of: screen, under: [row, CGRect(origin: CGPoint(x: 8, y: row.maxY + 8), size: palette)])
            precondition(clear >= 0.85 && (1 - clear) * 967_600 <= 145_140, "\(clear)")
            print("  clear at \(Int(size.width)) x \(Int(size.height)), palette \(vertical ? "upright" : "flat"): \((clear * 1000).rounded() / 10)%")
        }
    }
    print("PASS: more than 85% of the canvas is clear in both orientations with the panels closed")
}
