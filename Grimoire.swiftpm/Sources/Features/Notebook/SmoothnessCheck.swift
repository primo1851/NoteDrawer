import SwiftUI
import UIKit
import QuartzCore

/// Speed (E15): how evenly the screen updates while you really write, draw and read.
/// A display link notes when each frame comes; a late frame means the app was busy and the
/// picture stood still. Nothing is saved: results stay until Grimoire quits.
@MainActor final class FrameMonitor: ObservableObject {
    static let shared = FrameMonitor()
    static let durations = [30, 60]
    static let activities = ["Writing", "Drawing", "Reading a book", "Reading and writing", "Turning pages", "Scrolling the Library", "Something else"]
    /// Two minutes at 120 Hz, so a long check cannot grow without end.
    private static let maxFrames = 120 * 120

    struct Result: Identifiable {
        let id = UUID()
        let activity: String
        let stats: FrameStats
        let text: String
    }

    @Published private(set) var recording = false
    @Published private(set) var waiting = false
    @Published private(set) var remaining = 0
    @Published private(set) var results: [Result] = []
    /// The newest result, shown on the pill until it is dismissed.
    @Published var unseen: Result? = nil

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var intervals: [Double] = []
    private var budgets: [Double] = []
    private var ends = Date.distantPast
    private var header = ""
    private var activity = ""
    private var startThermal = ""
    private var peak: UInt64 = 0
    private var frameCount = 0
    private var resign: NSObjectProtocol?
    /// Time spent on the main thread when the Pencil lifts: finishing the stroke, and the
    /// part of that spent saving it. Kept only while a check runs.
    private var lifts: [Double] = []
    private var saves: [Double] = []

    private var moves: [Double] = []
    private var lookups: [Double] = []

    func noteMove(since start: CFTimeInterval) {
        guard recording, moves.count < Self.maxFrames else { return }
        moves.append((CACurrentMediaTime() - start) * 1000)
    }

    func measureLookup(_ lookup: () -> [UUID]) -> [UUID] {
        guard recording, lookups.count < 2000 else { return lookup() }
        let start = CACurrentMediaTime()
        let result = lookup()
        lookups.append((CACurrentMediaTime() - start) * 1000)
        return result
    }

    /// Called by the ink view each time a stroke ends.
    func notePenLift(total: Double, saving: Double) {
        guard recording, lifts.count < 2_000 else { return }
        lifts.append(total)
        saves.append(saving)
    }

    /// Starts after a short pause, so closing Settings is not measured.
    func start(header: String, activity: String, seconds: Int) {
        guard !recording, !waiting else { return }
        waiting = true
        unseen = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard self.waiting else { return }
            self.begin(header: header, activity: activity, seconds: seconds)
        }
    }

    private func begin(header: String, activity: String, seconds: Int) {
        waiting = false
        recording = true
        self.header = header
        self.activity = activity
        intervals = []
        budgets = []
        lifts = []
        saves = []
        moves = []
        lookups = []
        last = 0
        frameCount = 0
        ends = Date().addingTimeInterval(TimeInterval(seconds))
        remaining = seconds
        startThermal = DeviceBenchmark.thermal
        peak = DeviceBenchmark.footprint
        let link = CADisplayLink(target: FrameTarget(self), selector: #selector(FrameTarget.frame(_:)))
        // Ask for the screen's fastest rate, as drawing with the Pencil does.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
        // Leaving the app pauses frames; a pause is not a hitch, so the check ends there.
        resign = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.stop()
            }
        }
    }

    fileprivate func frame(_ link: CADisplayLink) {
        guard recording else { return }
        if last > 0 { intervals.append((link.timestamp - last) * 1_000) }
        let budget = (link.targetTimestamp - link.timestamp) * 1_000
        if budget > 0 { budgets.append(budget) }
        last = link.timestamp
        frameCount += 1
        if frameCount % 30 == 0 {
            peak = max(peak, DeviceBenchmark.footprint)
            remaining = max(0, Int(ends.timeIntervalSinceNow.rounded(.up)))
        }
        if Date() >= ends || intervals.count >= Self.maxFrames { stop() }
    }

    /// Ends the check and makes its result; stopping before it began cancels it.
    func stop() {
        if waiting { waiting = false; return }
        guard recording else { return }
        recording = false
        link?.invalidate()
        link = nil
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        // The screen's own frame time: the most common budget it asked for.
        let budget = budgets.isEmpty ? 1_000.0 / 60 : BenchmarkMeasure.percentile(budgets, 0.5)
        let stats = FrameStats(intervals: intervals, budget: budget)
        var lines = [header,
                     "Smoothness check · \(activity) · \(Self.timeFormatter.string(from: Date()))",
                     "Thermal \(startThermal) to \(DeviceBenchmark.thermal), Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"), peak memory \(DeviceBenchmark.megabytes(peak))"]
            + stats.report + Self.liftReport(lifts, saves)
        for (name, samples) in [("Pencil move batches", moves), ("Linked note lookups", lookups)] where !samples.isEmpty {
            let median = BenchmarkMeasure.percentile(samples, 0.5)
            let p95 = BenchmarkMeasure.percentile(samples, 0.95)
            let timing = String(format: "median %.2f ms, p95 %.2f ms", median, p95)
            lines.append("\(name) · \(samples.count) · \(timing)")
        }
        let result = Result(activity: activity, stats: stats, text: lines.joined(separator: "\n"))
        results.insert(result, at: 0)
        if results.count > 12 { results.removeLast() }
        unseen = result
        intervals = []
        budgets = []
        lifts = []
        saves = []
        moves = []
        lookups = []
    }

    /// One line on pen lifts, when there were any: under a frame (8 ms at 120 Hz) the next
    /// stroke can start without a stall.
    static func liftReport(_ lifts: [Double], _ saves: [Double]) -> [String] {
        guard !lifts.isEmpty else { return [] }
        let median = BenchmarkMeasure.percentile(lifts, 0.5)
        let p95 = BenchmarkMeasure.percentile(lifts, 0.95)
        let slowest = lifts.max() ?? 0
        let saving = saves.isEmpty ? 0 : BenchmarkMeasure.percentile(saves, 0.5)
        let numbers = String(format: "median %.1f ms, p95 %.1f ms, slowest %.1f ms, saving median %.1f ms", median, p95, slowest, saving)
        return ["Pen lifts \(lifts.count): \(numbers)"]
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    /// A plain verdict for the pill: under 5 ms late a second feels smooth.
    static func verdict(_ stats: FrameStats) -> String {
        if stats.frames == 0 { return "No frames" }
        if stats.hitchRatio < 5 { return "Smooth" }
        if stats.hitchRatio < 10 { return "A few hitches" }
        return "Noticeable hitches"
    }
}

/// The display link keeps its target alive; this holds the monitor weakly.
private final class FrameTarget: NSObject {
    weak var monitor: FrameMonitor?
    init(_ monitor: FrameMonitor) { self.monitor = monitor }
    @objc func frame(_ link: CADisplayLink) {
        guard let monitor else { return }
        MainActor.assumeIsolated {
            monitor.frame(link)
        }
    }
}

/// Settings › About › Performance › Smoothness check.
struct SmoothnessCheckView: View {
    let header: String
    let onStart: () -> Void
    @ObservedObject private var monitor = FrameMonitor.shared
    @State private var activity = FrameMonitor.activities[0]
    @State private var seconds = FrameMonitor.durations[0]
    @State private var copied: UUID? = nil

    var body: some View {
        Form {
            Section {
                Picker("What you'll do", selection: $activity) {
                    ForEach(FrameMonitor.activities, id: \.self) { Text($0) }
                }
                Picker("Length", selection: $seconds) {
                    ForEach(FrameMonitor.durations, id: \.self) { Text("\($0) seconds") }
                }
                if monitor.recording || monitor.waiting {
                    Button("Stop the check", systemImage: "stop.circle", role: .destructive) { monitor.stop() }
                } else {
                    Button("Start", systemImage: "waveform.path.ecg") {
                        monitor.start(header: header, activity: activity, seconds: seconds)
                        onStart()
                    }
                }
            } footer: {
                if activity == "Reading and writing" {
                    Text("Write with a vector pen and open notes linked to passages. Results include processing time for Pencil moves, lifts and note lookups. Display delay is separate. The p95 value covers 95% of samples.").manuscriptNote()
                } else {
                    Text("Settings closes while Grimoire checks frame timing. Keep going until the pill at the top says it’s done, or tap it to stop early.").manuscriptNote()
                }
            }
            .listRowBackground(ReleaseAppearance.panel)
            if !monitor.results.isEmpty {
                ManuscriptSection("Results") {
                    ForEach(monitor.results) { result in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(result.activity) · \(FrameMonitor.verdict(result.stats))").manuscriptText(.subheadline).fontWeight(.semibold)
                            Text(result.text).font(.grimoireReport).textSelection(.enabled)
                            Button(copied == result.id ? "Copied" : "Copy", systemImage: "doc.on.doc") {
                                UIPasteboard.general.string = result.text
                                copied = result.id
                            }.manuscriptText(.caption)
                        }
                    }
                    if monitor.results.count > 1 {
                        Button("Copy all results", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = monitor.results.map(\.text).joined(separator: "\n\n")
                            copied = nil
                        }
                    }
                }
            }
        }
        .manuscriptList()
        .navigationTitle("Smoothness check")
    }
}

/// The pill at the top of the workspace while a check runs, and its result afterwards.
struct SmoothnessPill: View {
    @ObservedObject private var monitor = FrameMonitor.shared
    @State private var showing: FrameMonitor.Result? = nil

    var body: some View {
        Group {
            if monitor.recording || monitor.waiting {
                Button { monitor.stop() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform.path.ecg").symbolEffect(.pulse)
                        Text(monitor.waiting ? "Smoothness check starting…" : "Measuring smoothness · \(monitor.remaining) s")
                            .monospacedDigit()
                        Image(systemName: "stop.circle.fill").foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                }
                .accessibilityHint("Stops the check")
            } else if let result = monitor.unseen {
                HStack(spacing: 10) {
                    Button { showing = result } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "waveform.path.ecg")
                            Text("\(FrameMonitor.verdict(result.stats)) · p95 \(BenchmarkMeasure.format(result.stats.p95)) · \(result.stats.hitches) hitches")
                                .monospacedDigit()
                        }
                    }
                    Button { monitor.unseen = nil } label: { Image(systemName: "xmark").foregroundStyle(ReleaseAppearance.inkMuted) }
                        .accessibilityLabel("Dismiss")
                }
            }
        }
        .manuscriptText(.footnote).fontWeight(.semibold)
        .buttonStyle(.plain)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.vertical, ReleaseAppearance.Spacing.control)
        .foregroundStyle(ReleaseAppearance.ink)
        .background(ReleaseAppearance.panel, in: Capsule())
        .overlay(Capsule().strokeBorder(ReleaseAppearance.border))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .padding(.top, ReleaseAppearance.Spacing.control)
        .opacity(monitor.recording || monitor.waiting || monitor.unseen != nil ? 1 : 0)
        .allowsHitTesting(monitor.recording || monitor.waiting || monitor.unseen != nil)
        .sheet(item: $showing) { result in
            NavigationStack {
                ScrollView {
                    Text(result.text).font(.grimoireReport).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(ReleaseAppearance.Spacing.inset)
                }
                .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent)
                .navigationTitle("Smoothness · \(result.activity)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = result.text }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { showing = nil; monitor.unseen = nil }.fontWeight(.semibold)
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}
