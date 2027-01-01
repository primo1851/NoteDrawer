import SwiftUI

/// The colors of a Lightbox sheet. It is a model seen through paper, not part of the interface, so
/// it stays the same in dark mode.
enum SheetColor {
    static let glass = Color.white // content color
    static let ink = Color(white: 0.07) // content color
    static let lightInk = Color(white: 0.72) // content color
    static let mark = Color(red: 0.72, green: 0.10, blue: 0.09) // content color
    static let baseline = Color(red: 0.30, green: 0.47, blue: 0.62) // content color
    static let guide = Color(red: 0.66, green: 0.75, blue: 0.83) // content color
}

extension BroadLetter {
    /// What VoiceOver calls the letter.
    var spokenName: String { name.count == 1 && name.first?.isUppercase == true ? "Capital \(name)" : name }
    var spokenStrokes: String { "\(spokenName), \(strokes.count) \(strokes.count == 1 ? "stroke" : "strokes")" }
}

/// A letter as paths, in nib widths with y down from the baseline.
struct LetterInk {
    struct Stroke {
        let ink: Path
        /// The whole way the nib goes, and the parts of it wide enough for a white line.
        let way: Path
        let wideWay: Path
        let arrow: (tip: CGPoint, radians: Double)?
        let arrowOnInk: Bool
        let number: CGPoint
    }

    let strokes: [Stroke]
    let bounds: LetterBounds

    init(_ letter: BroadLetter) {
        let numbers = letter.numberSpots
        strokes = zip(letter.strokes, numbers).map { stroke, number -> Stroke in
            var ink = Path()
            stroke.polygons { polygon in
                ink.addLines(polygon.map { CGPoint(x: $0.x, y: $0.y) })
                ink.closeSubpath()
            }
            func line(_ runs: [[LassoPoint]]) -> Path {
                var path = Path()
                for run in runs { path.addLines(run.map(Self.point)) }
                return path
            }
            let wide = stroke.wideRuns
            return Stroke(ink: ink, way: line([stroke.points]), wideWay: line(wide),
                          arrow: stroke.arrow.map { (tip: Self.point($0.tip), radians: -$0.degrees * .pi / 180) },
                          arrowOnInk: wide.last?.last == stroke.points.last, number: Self.point(number))
        }
        bounds = letter.bounds
    }

    private static func point(_ p: LassoPoint) -> CGPoint { CGPoint(x: p.x, y: -p.y) }

    /// Draws the first `shown` strokes with the letter's origin at `x` on `baseline`. As a step, the
    /// newest stroke is dark over the ones before it. Numbers grow with the pen up to `numberLimit`; `number` is
    /// a better place for a step's than the usual one.
    func draw(in context: inout GraphicsContext, x: Double, baseline: Double, nib: Double, shown: Int, isStep: Bool = false,
              look: LightboxSettings.Look, strokeOrder: Bool, numberLimit: Double = 17, number: CGPoint? = nil) {
        let place = CGAffineTransform(a: nib, b: 0, c: 0, d: nib, tx: x, ty: baseline)
        let count = min(shown, strokes.count)
        guard count > 0 else { return }
        func ink(_ range: Range<Int>) -> Path {
            var path = Path()
            for stroke in strokes[range] { path.addPath(stroke.ink, transform: place) }
            return path
        }
        if isStep {
            context.fill(ink(0..<(count - 1)), with: .color(SheetColor.lightInk))
            context.fill(ink((count - 1)..<count), with: .color(SheetColor.ink))
        } else {
            switch look {
            case .dark: context.fill(ink(0..<count), with: .color(SheetColor.ink))
            case .light: context.fill(ink(0..<count), with: .color(SheetColor.lightInk))
            case .outline:
                // The white fill hides the inner half of the line and the seams between strokes.
                let path = ink(0..<count)
                context.stroke(path, with: .color(SheetColor.ink), style: StrokeStyle(lineWidth: 2.4, lineJoin: .miter, miterLimit: 3))
                context.fill(path, with: .color(SheetColor.glass))
            }
        }
        guard strokeOrder || isStep else { return }
        for index in (isStep ? count - 1 : 0)..<count {
            drawMark(index, in: &context, place: place, nib: nib, onDark: isStep || look == .dark, numberLimit: numberLimit,
                     spot: isStep ? number : nil)
        }
    }

    /// A stroke's number, and a line with an arrow showing which way the pen goes.
    private func drawMark(_ index: Int, in context: inout GraphicsContext, place: CGAffineTransform, nib: Double, onDark: Bool,
                          numberLimit: Double, spot: CGPoint?) {
        let stroke = strokes[index]
        let line = StrokeStyle(lineWidth: max(0.9, nib * 0.11), lineCap: .round, lineJoin: .round)
        context.stroke((onDark ? stroke.wideWay : stroke.way).applying(place),
                       with: .color(onDark ? SheetColor.glass : SheetColor.mark), style: line)
        if let arrow = stroke.arrow {
            let tip = arrow.tip.applying(place), reach = max(3.5, nib * 0.42)
            var head = Path()
            for side in [2.55, -2.55] {
                head.move(to: tip)
                head.addLine(to: CGPoint(x: tip.x + reach * cos(arrow.radians + side), y: tip.y + reach * sin(arrow.radians + side)))
            }
            context.stroke(head, with: .color(onDark && stroke.arrowOnInk ? SheetColor.glass : SheetColor.mark), style: line)
        }
        let number = Text(String(index + 1)).font(.grimoireSymbol(size: min(numberLimit, max(8.5, nib * 1.05)), weight: .semibold))
            .foregroundColor(SheetColor.mark)
        context.draw(number, at: (spot ?? stroke.number).applying(place), anchor: .center)
    }

    /// Letters already turned into paths: they are the same in every sheet.
    @MainActor private static var known: [String: LetterInk] = [:]

    @MainActor static func of(_ letter: BroadLetter) -> LetterInk {
        if let ink = known[letter.name] { return ink }
        let ink = LetterInk(letter)
        known[letter.name] = ink
        return ink
    }

    @MainActor static func of(_ letters: [BroadLetter]) -> [String: LetterInk] {
        var result: [String: LetterInk] = [:]
        for letter in letters where result[letter.name] == nil { result[letter.name] = of(letter) }
        return result
    }
}

/// One Lightbox sheet, filling the view: real size on the glass, or smaller as a preview.
@MainActor struct LightboxSheetView: View {
    let sheet: LightboxSheet
    let settings: LightboxSettings

    var body: some View {
        let inks = LetterInk.of(sheet.letters.map(\.letter))
        let guides = sheet.ruling.paths(in: CGSize(width: sheet.width, height: sheet.height))
        Canvas { context, size in
            guard sheet.width > 0 else { return }
            let scale = size.width / CGFloat(sheet.width)
            context.scaleBy(x: scale, y: scale)
            for item in sheet.letters {
                inks[item.letter.name]?.draw(in: &context, x: item.x, baseline: item.baseline, nib: sheet.nib, shown: item.strokes,
                                             isStep: item.isStep, look: settings.look, strokeOrder: settings.strokeOrder)
            }
            context.stroke(Path(guides.light), with: .color(SheetColor.guide), lineWidth: 0.7)
            context.stroke(Path(guides.baseline), with: .color(SheetColor.baseline), lineWidth: 1)
            if settings.writtenHand == .textura { drawAngle(in: &context) }
        }
        .background(SheetColor.glass)
    }

    /// The nib's print at the pen angle, above the first line: rest the pen on it to find the angle.
    private func drawAngle(in context: inout GraphicsContext) {
        let nib = sheet.nib
        guard sheet.ruling.margin >= 5 * nib else { return }
        let center = CGPoint(x: sheet.ruling.margin + 1.6 * nib, y: sheet.ruling.margin - 2.4 * nib)
        let radians = -PenFeel.blackletterAngle * .pi / 180
        func along(_ reach: Double) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: center.x - cos(radians) * reach, y: center.y - sin(radians) * reach))
            path.addLine(to: CGPoint(x: center.x + cos(radians) * reach, y: center.y + sin(radians) * reach))
            return path
        }
        context.stroke(along(2 * nib), with: .color(SheetColor.mark), lineWidth: 0.7)
        context.stroke(along(nib / 2), with: .color(SheetColor.ink), lineWidth: NibStroke.nibThickness * nib)
        context.draw(Text("\(Int(PenFeel.blackletterAngle))°").font(.grimoireSymbol(size: 9, weight: .semibold)).foregroundColor(SheetColor.mark),
                     at: CGPoint(x: center.x + 2.2 * nib, y: center.y + 0.4 * nib), anchor: .leading)
    }
}

/// One letter on its own: large with its strokes numbered, or small in the letter picker.
@MainActor struct LetterFigure: View {
    let letter: BroadLetter
    var numbered = false

    var body: some View {
        let ink = LetterInk.of(letter)
        Canvas { context, size in
            // In the picker every letter keeps the same size and stands on the same line.
            let room = numbered ? 1.5 : 0.3
            let top = numbered ? max(5, ink.bounds.maxY) + room : 8.8
            let bottom = numbered ? min(0, ink.bounds.minY) - room : -2.4
            let width = ink.bounds.maxX - ink.bounds.minX + 2 * room
            let nib = min(size.height / (top - bottom), size.width / width)
            let baseline = (size.height + (top + bottom) * nib) / 2
            if numbered {
                for (height, color) in [(0.0, SheetColor.baseline), (5, SheetColor.guide)] {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: baseline - height * nib))
                    line.addLine(to: CGPoint(x: size.width, y: baseline - height * nib))
                    context.stroke(line, with: .color(color), lineWidth: 1)
                }
            }
            ink.draw(in: &context, x: size.width / 2 - (ink.bounds.minX + ink.bounds.maxX) / 2 * nib, baseline: baseline,
                     nib: nib, shown: ink.strokes.count, look: numbered ? .light : .dark, strokeOrder: numbered)
        }
        .background(SheetColor.glass)
    }
}
