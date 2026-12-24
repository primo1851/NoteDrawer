import UIKit

/// The simulator's verification mode (KAN-99). The simulator has no Apple Pencil, so with the
/// `-GrimoireVerification` launch argument a "Run pen check" button writes `PenScript.verification`
/// through the ink view's real Pencil path, photographs the screen after each lift, and measures
/// the ink. It never appears in a normal launch.
@MainActor
final class PenVerification {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("-GrimoireVerification") }
    static let folder = URL(fileURLWithPath: "/tmp/grimoire-ui", isDirectory: true)
    static let buttonID = "verification.run"
    static let reportID = "verification.report"
    static let rewriteID = "verification.rewrite"

    /// A PDF a test wants in the library, since it cannot use the file picker: the file in `folder`
    /// named by `-GrimoireImportPDF`, once per launch.
    static func testPDF() -> Data? {
        let arguments = ProcessInfo.processInfo.arguments
        guard enabled, !gavePDF, let flag = arguments.firstIndex(of: "-GrimoireImportPDF"), flag + 1 < arguments.count else { return nil }
        gavePDF = true
        return try? Data(contentsOf: folder.appendingPathComponent((arguments[flag + 1] as NSString).lastPathComponent))
    }
    private static var gavePDF = false

    private static weak var surface: DynamicSurface?
    private static var running: PenVerification?

    /// Called by each notebook surface as it appears; the latest one is checked.
    static func attach(_ surface: DynamicSurface) {
        guard enabled, let window = surface.window else { return }
        self.surface = surface
        guard window.viewWithTag(buttonTag) == nil else { return }
        let button = UIButton(type: .system, primaryAction: UIAction(title: "Run pen check") { _ in start() })
        button.tag = buttonTag
        button.accessibilityIdentifier = buttonID
        button.backgroundColor = .systemBackground
        button.layer.cornerRadius = 8
        let rewrite = UIButton(type: .system, primaryAction: UIAction(title: "Rewrite this page") { _ in startRewrite() })
        rewrite.tag = buttonTag + 2
        rewrite.accessibilityIdentifier = rewriteID
        rewrite.backgroundColor = .systemBackground
        rewrite.layer.cornerRadius = 8
        let report = UILabel()
        report.tag = reportTag
        report.accessibilityIdentifier = reportID
        report.text = "Not run"
        report.font = .preferredFont(forTextStyle: .caption1)
        report.numberOfLines = 0
        report.backgroundColor = .systemBackground
        for view in [button, rewrite, report] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            window.addSubview(view)
        }
        NSLayoutConstraint.activate([
            button.trailingAnchor.constraint(equalTo: window.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            button.bottomAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor, constant: -90),
            report.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            report.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -4),
            report.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            rewrite.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -8),
            rewrite.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
    }
    private static let buttonTag = 0x6B616E39
    private static let reportTag = 0x6B616E3A

    private static func start() {
        guard running == nil, let surface, let window = surface.window else { return }
        let label = window.viewWithTag(reportTag) as? UILabel
        guard let ink = surface.writingInk else {
            label?.text = "FAIL: no ink layer on this page"
            return
        }
        label?.text = "Running"
        let check = PenVerification(ink: ink, window: window, script: .verification(width: 0, height: 0))
        running = check
        check.run { text in
            label?.text = text
            label?.accessibilityValue = text
            running = nil
        }
    }

    /// Writes the page's own strokes again, at the writer's pace, through the Pencil path, and
    /// compares the result with the saved page: what was written live should look as it was
    /// saved. The page is put back as it was afterwards.
    private static func startRewrite() {
        guard running == nil, rewriting == nil, let surface, let window = surface.window else { return }
        let label = window.viewWithTag(reportTag) as? UILabel
        guard let ink = surface.writingInk, !ink.playingScript else {
            label?.text = "FAIL: no ink layer on this page"
            return
        }
        let original = ink.artwork
        let strokes = original.strokes.filter { !$0.samples.isEmpty }
        guard !strokes.isEmpty else { label?.text = "FAIL: the page has no strokes to rewrite"; return }
        label?.text = "Rewriting \(strokes.count) strokes"
        let check = PenVerification(ink: ink, window: window, script: .from(original))
        rewriting = check
        let before = check.capture("saved")
        ink.replaceArtwork(VectorInkArtwork(), save: false)
        check.baseline = check.capture("blank")
        ink.play(check.script, prepare: { stroke in
            guard let index = check.script.strokes.firstIndex(of: stroke), index < strokes.count else { return }
            let source = strokes[index]
            let rgba = source.rgba
            ink.color = UIColor(red: rgba[0], green: rgba[1], blue: rgba[2], alpha: 1)
            ink.opacity = rgba[3]
            ink.erasing = false
            ink.diameter = stroke.width
            ink.brushProfile = source.brushProfile
        }, lifted: { _ in }, finished: {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let after = check.capture("rewritten")
                let page = PenScript.Region(minX: 0, minY: 0, maxX: Double(ink.bounds.width), maxY: Double(ink.bounds.height))
                let area = check.box(page)
                let saved = check.added(before, area), live = check.added(after, area)
                let ratio = saved > 0 ? Double(live) / Double(saved) : 0
                let passed = saved > 0 && (0.85...1.15).contains(ratio)
                let text = (passed ? "PASS" : "FAIL") + "\nrewrite: \(strokes.count) strokes, saved \(saved) px, rewritten \(live) px (\(Int((ratio * 100).rounded()))%)"
                check.restore()
                ink.replaceArtwork(original, save: true)
                check.saveComparison(text, saved: before, rewritten: after, area: area)
                label?.text = text
                label?.accessibilityValue = text
                rewriting = nil
            }
        })
    }
    private static var rewriting: PenVerification?

    // MARK: One run

    struct Frame { var name: String; var image: CGImage; var coverage: InkCoverage }

    private let ink: VectorInkView
    private let window: UIWindow
    private let script: PenScript
    private var baseline: Frame?
    /// The frame just after each stroke lifted, by stroke index.
    private var lifts: [Int: Frame] = [:]
    /// A frame a little after each stroke began, by stroke index: the previous stroke must not dim.
    private var starts: [Int: Frame] = [:]
    private var saved: (diameter: Double, color: UIColor, erasing: Bool, profile: VectorBrushProfile?)

    private init(ink: VectorInkView, window: UIWindow, script: PenScript) {
        self.ink = ink; self.window = window; self.script = script
        saved = (ink.diameter, ink.color, ink.erasing, ink.brushProfile)
    }

    private func run(_ done: @escaping (String) -> Void) {
        baseline = capture("baseline")
        ink.play(script, prepare: { [weak self] stroke in
            guard let self else { return }
            self.prepare(stroke)
            let index = self.script.strokes.firstIndex(of: stroke) ?? -1
            // Two frames in: the stroke before this one must still be fully dark.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.034) {
                if index >= 0 { self.starts[index] = self.capture("start-\(index)") }
            }
        }, lifted: { [weak self] index in
            // The first frame on screen after the lift.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.017) {
                self?.lifts[index] = self?.capture("lift-\(index)")
            }
        }, finished: { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard let self else { return }
                self.restore()
                done(self.report())
            }
        })
    }

    private func prepare(_ stroke: PenScript.Stroke) {
        ink.color = .black
        ink.opacity = 1
        ink.erasing = stroke.tool == .eraser
        ink.diameter = stroke.width
        ink.brushProfile = stroke.tool == .eraser ? nil : stroke.pen.map {
            PenFeel.profile($0, width: stroke.width, followsAzimuth: stroke.tilt)
        }
    }

    private func restore() {
        ink.diameter = saved.diameter; ink.color = saved.color
        ink.erasing = saved.erasing; ink.brushProfile = saved.profile
    }

    /// What is on screen now, as the person sees it (animations included).
    private func capture(_ name: String) -> Frame? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        guard let cg = image.cgImage else { return nil }
        let width = cg.width, height = cg.height
        var gray = [UInt8](repeating: 255, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        return Frame(name: name, image: cg, coverage: InkCoverage(width: width, height: height, gray: gray))
    }

    /// A page region in the captured image's pixels.
    private func box(_ region: PenScript.Region) -> InkCoverage.Box {
        let rect = CGRect(x: region.minX, y: region.minY, width: region.maxX - region.minX, height: region.maxY - region.minY)
        let shown = ink.convert(rect, to: window)
        return InkCoverage.Box(x: Int(shown.minX * 2), y: Int(shown.minY * 2),
                               width: Int(shown.width * 2), height: Int(shown.height * 2))
    }

    /// Dark pixels a frame adds over the page before the script.
    private func added(_ frame: Frame?, _ box: InkCoverage.Box, below level: UInt8 = InkCoverage.inkLevel) -> Int {
        guard let frame else { return 0 }
        return max(0, frame.coverage.darkCount(in: box, below: level) - (baseline?.coverage.darkCount(in: box, below: level) ?? 0))
    }

    private func report() -> String {
        let final = capture("final")
        var lines: [String] = []
        func note(_ passed: Bool, _ text: String) { lines.append((passed ? "PASS " : "FAIL ") + text) }
        let strokes = script.strokes
        for (i, stroke) in strokes.enumerated() {
            guard let kind = stroke.check, let region = script.region(for: [stroke]) else { continue }
            let area = box(region)
            let settled = added(final, area)
            let name = "\(i) \(stroke.pen?.name ?? stroke.tool.rawValue)\(stroke.tilt ? " Tilt" : "")"
            switch kind {
            case .solid:
                let atLift = added(lifts[i], area)
                note(settled > 20, "\(name): ink on the page (\(settled) px)")
                // KAN-11: no pale flash as the stroke settles.
                note(atLift * 100 >= settled * 85, "\(name): dark at lift (\(atLift) of \(settled) px)")
                // The next stroke's start must not dim this one.
                if let next = starts[i + 1] {
                    let during = added(next, area)
                    note(during * 100 >= settled * 85, "\(name): stays dark as the next stroke starts (\(during) px)")
                }
            case .hairline:
                let darkest = final?.coverage.darkest(in: area) ?? 255
                note(settled > 40 && darkest < 90, "\(name) hairline: dark, not gray (\(settled) px, darkest \(darkest))")
            case .eraseTarget:
                if let atLift = lifts[i] { note(added(atLift, area) > 20, "\(name): written before erasing") }
            case .eraser:
                let targets = strokes.filter { $0.check == .eraseTarget }
                if let region = script.region(for: targets) {
                    let left = added(final, box(region), below: 200)
                    note(left <= 6, "eraser: nothing left of the erased strokes (\(left) px)")
                }
            }
        }
        let passed = !lines.contains { $0.hasPrefix("FAIL") }
        let text = (passed ? "PASS" : "FAIL") + "\n" + lines.joined(separator: "\n")
        save(text, final: final)
        return text
    }

    /// The report and a filmstrip of every lift, for CI to print.
    private func saveComparison(_ text: String, saved: Frame?, rewritten: Frame?, area: InkCoverage.Box) {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: Self.folder.appendingPathComponent("pen-rewrite.md"))
        let frames = [saved, rewritten].compactMap { $0 }
        let tile = CGSize(width: area.width / 2, height: area.height / 2)
        let size = CGSize(width: tile.width * CGFloat(frames.count), height: tile.height)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for (n, frame) in frames.enumerated() {
                guard let crop = frame.image.cropping(to: CGRect(x: area.x, y: area.y, width: area.width, height: area.height)) else { continue }
                UIImage(cgImage: crop).draw(in: CGRect(origin: CGPoint(x: CGFloat(n) * tile.width, y: 0), size: tile))
            }
        }
        try? image.pngData()?.write(to: Self.folder.appendingPathComponent("pen-rewrite.png"))
    }

    private func save(_ text: String, final: Frame?) {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: Self.folder.appendingPathComponent("pen-check.md"))
        guard let region = script.region(for: script.strokes) else { return }
        let area = box(region)
        let frames = script.strokes.indices.compactMap { lifts[$0] } + [final].compactMap { $0 }
        let columns = 4
        let tile = CGSize(width: area.width / 2, height: area.height / 2)
        let rows = (frames.count + columns - 1) / columns
        let size = CGSize(width: tile.width * CGFloat(columns), height: tile.height * CGFloat(rows))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let strip = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size))
            for (n, frame) in frames.enumerated() {
                guard let crop = frame.image.cropping(to: CGRect(x: area.x, y: area.y, width: area.width, height: area.height)) else { continue }
                let origin = CGPoint(x: CGFloat(n % columns) * tile.width, y: CGFloat(n / columns) * tile.height)
                UIImage(cgImage: crop).draw(in: CGRect(origin: origin, size: tile))
                UIColor.systemRed.setStroke(); UIBezierPath(rect: CGRect(origin: origin, size: tile)).stroke()
                (frame.name as NSString).draw(at: CGPoint(x: origin.x + 4, y: origin.y + 2),
                                              withAttributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.systemRed])
            }
        }
        try? strip.pngData()?.write(to: Self.folder.appendingPathComponent("pen-check-filmstrip.png"))
    }
}
