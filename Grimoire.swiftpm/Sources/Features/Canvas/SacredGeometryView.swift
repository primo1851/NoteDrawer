import SwiftUI
import CoreText

/// Letters and numbers of a figure as curves (E11), from the outlines of a serif font, so they
/// draw, print and select as ink like the rest of the figure.
enum GlyphOutlines {
    static func paths(_ label: SacredLabel, fontName: String = "Georgia") -> [BezierPath] {
        guard label.size.isFinite, label.size > 0.5, !label.text.isEmpty else { return [] }
        let font = CTFontCreateWithName(fontName as CFString, CGFloat(label.size), nil)
        let text = NSAttributedString(string: label.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        var out: [BezierPath] = []
        let runs = (CTLineGetGlyphRuns(line) as? [CTRun]) ?? []
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for i in 0..<count {
                // Glyphs are drawn y-up; the page is y-down, centred on the label.
                var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1,
                                                  tx: CGFloat(label.center.x) - bounds.midX + positions[i].x,
                                                  ty: CGFloat(label.center.y) + bounds.midY - positions[i].y)
                guard let path = CTFontCreatePathForGlyph(font, glyphs[i], &transform) else { continue }
                out += curves(path)
            }
        }
        return out
    }

    /// A Core Graphics path as editable curves, one per closed outline.
    static func curves(_ path: CGPath) -> [BezierPath] {
        var out: [BezierPath] = []
        var current = BezierPath()
        func point(_ p: CGPoint) -> LassoPoint { LassoPoint(x: Double(p.x), y: Double(p.y)) }
        func finish(closed: Bool) {
            if closed, current.anchors.count >= 2,
               let first = current.anchors.first, let last = current.anchors.last,
               hypot(first.point.x - last.point.x, first.point.y - last.point.y) < 0.001 {
                current.anchors[0].inHandle = last.inHandle
                current.anchors.removeLast()
            }
            current.closed = closed && current.anchors.count >= 3
            if current.anchors.count >= 2 { out.append(current) }
            current = BezierPath()
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                finish(closed: false)
                current.anchors.append(BezierAnchor(point: point(element.points[0])))
            case .addLineToPoint:
                current.anchors.append(BezierAnchor(point: point(element.points[0])))
            case .addQuadCurveToPoint:
                guard let start = current.anchors.last?.point else { break }
                let q = point(element.points[0]), end = point(element.points[1])
                current.anchors[current.anchors.count - 1].outHandle =
                    LassoPoint(x: start.x + (q.x - start.x) * 2 / 3, y: start.y + (q.y - start.y) * 2 / 3)
                current.anchors.append(BezierAnchor(point: end, inHandle: LassoPoint(x: end.x + (q.x - end.x) * 2 / 3,
                                                                                     y: end.y + (q.y - end.y) * 2 / 3)))
            case .addCurveToPoint:
                guard !current.anchors.isEmpty else { break }
                current.anchors[current.anchors.count - 1].outHandle = point(element.points[0])
                current.anchors.append(BezierAnchor(point: point(element.points[2]), inHandle: point(element.points[1])))
            case .closeSubpath:
                finish(closed: true)
            @unknown default:
                break
            }
        }
        finish(closed: false)
        return out
    }
}

extension BezierPath {
    /// The curve as a SwiftUI path, for previews.
    var swiftUIPath: Path {
        var path = Path()
        guard let first = anchors.first else { return path }
        path.move(to: CGPoint(x: first.point.x, y: first.point.y))
        for s in 0..<segmentCount {
            let (_, c1, c2, end) = controls(s)
            path.addCurve(to: CGPoint(x: end.x, y: end.y), control1: CGPoint(x: c1.x, y: c1.y), control2: CGPoint(x: c2.x, y: c2.y))
        }
        if closed { path.closeSubpath() }
        return path
    }
}

/// Sacred geometry for the Pen and Grid tools (E11): choose a figure, see it, add it to the page.
struct SacredGeometrySheet: View {
    @Environment(\.dismiss) private var dismiss
    let insert: (SacredOptions, Double) -> Void
    @AppStorage("grimoire.figures.kind") private var figureName = SacredFigure.polygon.rawValue
    @AppStorage("grimoire.figures.sides") private var sides = 6
    @AppStorage("grimoire.figures.step") private var step = 2
    @AppStorage("grimoire.figures.planet") private var planetOrder = PlanetarySquare.saturn.rawValue
    @AppStorage("grimoire.figures.circled") private var circled = false
    @AppStorage("grimoire.figures.guide") private var showGuide = true
    @AppStorage("grimoire.figures.size") private var millimetres = 80.0
    @State private var word = ""

    private var figure: SacredFigure { SacredFigure(rawValue: figureName) ?? .polygon }
    private var points: Int { figure == .star ? max(5, sides) : sides }
    private var steps: [Int] { SacredOptions.steps(for: points) }
    private var options: SacredOptions {
        SacredOptions(figure: figure, sides: points, step: steps.contains(step) ? step : (steps.first ?? 2),
                      planet: PlanetarySquare(rawValue: planetOrder) ?? .saturn, word: word,
                      showGuide: showGuide, circled: circled)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                        .frame(height: 260)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section {
                    Picker("Figure", selection: $figureName) {
                        ForEach(SacredFigure.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    controls
                    VStack(alignment: .leading) {
                        Text("Size \(Int(millimetres.rounded())) mm across")
                        Slider(value: $millimetres, in: 20...180, step: 1)
                            .accessibilityLabel("Size in millimetres")
                    }
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("Sacred geometry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add to page") { insert(options, millimetres); dismiss() }
                        .disabled(figure.tracesWord && !showGuide && options.word.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    @ViewBuilder private var controls: some View {
        switch figure {
        case .polygon:
            Stepper("\(sides) sides", value: $sides, in: SacredOptions.sideRange)
            Toggle("In a circle", isOn: $circled)
        case .star:
            Stepper("\(points) points", value: Binding(get: { points }, set: { sides = $0 }), in: 5...SacredOptions.sideRange.upperBound)
            Picker("Lines join every", selection: Binding(get: { options.step }, set: { step = $0 })) {
                ForEach(steps, id: \.self) { k in Text(ordinal(k) + " point  {\(points)/\(k)}").tag(k) }
            }
            Toggle("In a circle", isOn: $circled)
        case .vesica, .seed, .flower:
            EmptyView()
        case .square:
            Picker("Planet", selection: $planetOrder) {
                ForEach(PlanetarySquare.allCases) { planet in
                    Text("\(planet.name)  \(planet.order) × \(planet.order)").tag(planet.rawValue)
                }
            }
            TextField("Word for a sigil", text: $word)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Toggle("Show the square and its numbers", isOn: $showGuide)
        case .wheel:
            TextField("Word for a sigil", text: $word)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Toggle("Show the wheel and its letters", isOn: $showGuide)
        }
    }

    private func ordinal(_ k: Int) -> String {
        switch k {
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(k)th"
        }
    }

    private var footer: String {
        switch figure {
        case .polygon: return "A regular polygon, its first corner at the top."
        case .star: return "A star polygon: a line through every chosen corner. Shared factors make several shapes, as {6/2} is two triangles."
        case .vesica: return "Two circles, each through the other's center."
        case .seed: return "Seven circles of one size in a ring, inside a circle twice as wide."
        case .flower: return "Nineteen circles on a hexagonal lattice, inside a circle three times as wide."
        case .square:
            let planet = options.planet
            return "The square of \(planet.name): every row, column and diagonal adds up to \(planet.magicSum). Each letter is a number, A 1 to Z 26, reduced by adding its digits until it fits the square. The sigil starts with a circle and ends with a bar."
        case .wheel: return "Trace a word letter by letter across the wheel. The sigil starts with a circle and ends with a bar."
        }
    }

    private var preview: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let radius = side / 2 - 10
            let drawing = SacredGeometry.drawing(options, center: LassoPoint(x: size.width / 2, y: size.height / 2), radius: radius)
            let ink = GraphicsContext.Shading.color(.primary)
            for path in drawing.paths {
                context.stroke(path.swiftUIPath, with: ink, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
            for label in drawing.labels {
                context.draw(Text(label.text).font(.custom("Georgia", size: label.size)).foregroundColor(.primary),
                             at: CGPoint(x: label.center.x, y: label.center.y))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Preview of the \(figure.rawValue.lowercased())")
    }
}
