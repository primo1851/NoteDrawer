import SwiftUI
import UIKit

/// The chosen letters beside the paper: each finished, then built up one stroke at a time. The
/// screen stays on, and nothing needs a touch while the owner writes.
@MainActor struct LightboxReferenceView: View {
    private let hand: PracticeHand
    /// Whether each letter has its name over it, as the basic strokes do.
    private let named: Bool
    private let close: () -> Void
    private let reference: LightboxReference

    @State private var page = 0
    @State private var lamp = LightboxLamp()
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .callout) private var captionHeight = 28.0

    init(letters: [BroadLetter], hand: PracticeHand, named: Bool, close: @escaping () -> Void) {
        self.hand = hand
        self.named = named
        self.close = close
        reference = LightboxReference(letters)
    }

    private var xHeight: Double { hand.applying(to: CalligraphyRuling()).xHeight }

    var body: some View {
        VStack(spacing: ReleaseAppearance.Spacing.control) {
            header
            GeometryReader { proxy in
                let size = CGSize(width: proxy.size.width, height: max(0, proxy.size.height - ReleaseAppearance.touchTarget))
                let pages = reference.pages(width: Double(size.width), height: Double(size.height),
                                            captionHeight: named ? captionHeight : 0)
                // Turning the iPad can leave fewer pages than the one being read.
                let shown = min(page, pages.count - 1)
                VStack(spacing: 0) {
                    letters(pages[shown])
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
                            let across = drag.translation.width
                            guard abs(across) > 60, abs(across) > 2 * abs(drag.translation.height) else { return }
                            turn(to: across < 0 ? shown + 1 : shown - 1, of: pages.count)
                        })
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("lightbox.reference")
                        .accessibilityScrollAction { edge in
                            if edge == .leading { turn(to: shown - 1, of: pages.count) }
                            if edge == .trailing { turn(to: shown + 1, of: pages.count) }
                        }
                    footer(shown, of: pages.count)
                }
            }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.section).padding(.vertical, ReleaseAppearance.Spacing.panel)
        .background(SheetColor.glass.ignoresSafeArea())
        .statusBarHidden(true)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { lamp.turnOn(fullBrightness: false) } else { lamp.turnOff() }
        }
        .onDisappear { lamp.turnOff() }
    }

    private var header: some View {
        HStack(spacing: ReleaseAppearance.Spacing.inset) {
            Text("\(hand.rawValue) · pen at \(Int(PenFeel.blackletterAngle))° · small letters \(xHeight.formatted()) pen widths tall")
                .manuscriptText(.callout).foregroundStyle(SheetColor.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(action: close) {
                Text("Close").manuscriptText(.headline)
                    .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(SheetColor.baseline)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("lightbox.reference.close")
        }
    }

    private func letters(_ page: LightboxReference.Page) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(page.cells.enumerated()), id: \.offset) { _, cell in
                LetterSteps(cell: cell, nib: page.nib, xHeight: xHeight)
                    .overlay(alignment: .topLeading) {
                        if named {
                            Text(cell.letter.name).manuscriptText(.callout).foregroundStyle(SheetColor.baseline)
                                .lineLimit(1).minimumScaleFactor(0.5)
                                .frame(height: captionHeight)
                        }
                    }
                    .frame(width: cell.width, height: cell.height)
                    .accessibilityElement()
                    .accessibilityLabel(cell.letter.spokenStrokes)
                    .offset(x: cell.left, y: cell.top)
            }
        }
    }

    /// Takes the same room with one page as with more, since the number of pages depends on it.
    @ViewBuilder private func footer(_ shown: Int, of count: Int) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.inset) {
            if count > 1 {
                arrow("Previous page", symbol: "chevron.left", to: shown - 1, of: count)
                Text("Page \(shown + 1) of \(count)").manuscriptText(.callout).foregroundStyle(SheetColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
                arrow("Next page", symbol: "chevron.right", to: shown + 1, of: count)
            }
        }
        .frame(maxWidth: .infinity).frame(height: ReleaseAppearance.touchTarget)
    }

    private func arrow(_ name: String, symbol: String, to index: Int, of count: Int) -> some View {
        Button { turn(to: index, of: count) } label: {
            Image(systemName: symbol).frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(index >= 0 && index < count ? SheetColor.baseline : SheetColor.lightInk)
        .disabled(index < 0 || index >= count)
        .accessibilityLabel(name)
    }

    private func turn(to index: Int, of count: Int) {
        guard index >= 0, index < count else { return }
        page = index
        UIAccessibility.post(notification: .pageScrolled, argument: "Page \(index + 1) of \(count)")
    }
}

/// One letter of the reference on its lines: finished, then stroke by stroke.
@MainActor private struct LetterSteps: View {
    let cell: LightboxReference.Cell
    let nib: Double
    let xHeight: Double

    var body: some View {
        let ink = LetterInk.of(cell.letter)
        Canvas { context, size in
            func line(_ from: CGPoint, _ to: CGPoint, _ color: Color) {
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                context.stroke(path, with: .color(color), lineWidth: 1)
            }
            for (height, color) in [(xHeight, SheetColor.guide), (0, SheetColor.baseline)] {
                let y = cell.baseline - height * nib
                line(CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y), color)
            }
            line(CGPoint(x: cell.divider, y: cell.baseline - 7 * nib), CGPoint(x: cell.divider, y: cell.baseline + 2 * nib), SheetColor.guide)
            for figure in cell.figures {
                let number = cell.numbers[figure.strokes - 1]
                ink.draw(in: &context, x: figure.x, baseline: figure.baseline, nib: nib, shown: figure.strokes,
                         isStep: figure.isStep, look: .dark, strokeOrder: false, numberLimit: .infinity,
                         number: CGPoint(x: number.x, y: -number.y))
            }
        }
    }
}
