import SwiftUI
import UIKit

/// On-device baseline for GRI-1101: saves, opens and renders repeatable notebooks
/// in a temporary folder, never in the library, and reports median, p95 and worst times.
@MainActor final class DeviceBenchmark: ObservableObject {
    static let sizes = [10, 50, 200]
    static let runs = 10

    @Published private(set) var running = false
    @Published private(set) var progress = ""
    @Published private(set) var fraction = 0.0
    @Published private(set) var report = ""
    private var task: Task<Void, Never>?

    func start(header: String) {
        guard !running else { return }
        running = true
        report = ""
        fraction = 0
        task = Task { [weak self] in
            guard let self else { return }
            let text: String
            do {
                text = try await self.measure(header: header)
            } catch is CancellationError {
                text = "Benchmark stopped before it finished."
            } catch {
                text = "Benchmark failed: \(error.localizedDescription)"
            }
            self.report = text
            self.progress = ""
            self.running = false
            self.task = nil
        }
    }

    func stop() { task?.cancel() }

    private func step(_ label: String, _ done: Int, of total: Int) async throws {
        progress = label
        fraction = Double(done) / Double(total)
        // Let the screen update and keep each run apart from the last.
        try await Task.sleep(nanoseconds: 50_000_000)
        try Task.checkCancellation()
    }

    private func measure(header: String) async throws -> String {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("GrimoireBenchmark", isDirectory: true)
        try? fm.removeItem(at: base)
        defer { try? fm.removeItem(at: base) }
        let startThermal = Self.thermal
        let startMemory = Self.footprint
        var peakMemory = startMemory
        let steps = Self.sizes.count * (1 + Self.runs * 4) + 1 + Self.runs * 4
        var done = 0
        var lines = [header,
                     "Started: thermal \(startThermal), Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"), memory \(Self.megabytes(startMemory))",
                     "Fixtures: every \(BenchmarkFixture.denseInterval)th page dense (\(BenchmarkFixture.dense.rows) strokes × \(BenchmarkFixture.dense.samples) samples), others \(BenchmarkFixture.typical.rows) × \(BenchmarkFixture.typical.samples). \(Self.runs) runs each."]

        for size in Self.sizes {
            try await step("Building the \(size)-page notebook", done, of: steps)
            var started = Date()
            var document = try BenchmarkFixture.notebook(pages: size)
            let build = Date().timeIntervalSince(started) * 1_000
            done += 1
            let counts = BenchmarkFixture.size(pages: size)

            var fresh: [Double] = [], incremental: [Double] = [], open: [Double] = [], render: [Double] = []
            let root = base.appendingPathComponent("\(size)", isDirectory: true)
            for run in 0..<Self.runs {
                try await step("\(size) pages: saving a new notebook, run \(run + 1)", done, of: steps)
                let folder = root.appendingPathComponent("fresh-\(run)", isDirectory: true)
                started = Date()
                try DomainPackage(root: folder).save(document)
                fresh.append(Date().timeIntervalSince(started) * 1_000)
                try? fm.removeItem(at: folder)
                PackageCache.shared.forget(folder)
                done += 1
            }
            let package = DomainPackage(root: root.appendingPathComponent("working", isDirectory: true))
            try package.save(document)
            for run in 0..<Self.runs {
                try await step("\(size) pages: saving one changed page, run \(run + 1)", done, of: steps)
                try BenchmarkFixture.edit(&document, page: (run * 7) % size, run: run)
                started = Date()
                try package.save(document)
                incremental.append(Date().timeIntervalSince(started) * 1_000)
                done += 1
            }
            for run in 0..<Self.runs {
                try await step("\(size) pages: opening, run \(run + 1)", done, of: steps)
                // Opening measures reading from storage, so nothing may come from memory.
                PackageCache.shared.forget(package.root)
                started = Date()
                let opened = try package.load()
                open.append(Date().timeIntervalSince(started) * 1_000)
                guard opened.pages.count == size else { throw DomainError.invalid }
                peakMemory = max(peakMemory, Self.footprint)
                done += 1
            }
            for run in 0..<Self.runs {
                try await step("\(size) pages: drawing a page, run \(run + 1)", done, of: steps)
                // Alternate typical and dense pages, as page turns through the notebook would.
                let index = run.isMultiple(of: 2) ? (run * 3) % size : min(size - 1, BenchmarkFixture.denseInterval - 1)
                started = Date()
                guard ProofExport.thumbnail(document.pages[index], maxDimension: 1024) != nil else { throw DomainError.invalid }
                render.append(Date().timeIntervalSince(started) * 1_000)
                peakMemory = max(peakMemory, Self.footprint)
                done += 1
            }
            let bytes = DiagnosticSummary.bytes(under: package.root)
            // Test notebooks must not stay in memory after their run.
            PackageCache.shared.forget(package.root)
            lines.append("")
            lines.append("\(size) pages · \(counts.strokes) strokes · \(counts.samples) samples · \(DiagnosticSummary.size(bytes)) on disk · built in \(BenchmarkMeasure.format(build))")
            for measure in [BenchmarkMeasure(name: "Save new notebook", milliseconds: fresh),
                            BenchmarkMeasure(name: "Save one changed page", milliseconds: incremental),
                            BenchmarkMeasure(name: "Open notebook", milliseconds: open),
                            BenchmarkMeasure(name: "Draw page at 1024 px", milliseconds: render)] {
                lines.append("  " + measure.line)
                lines.append("    raw: " + measure.milliseconds.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) }.joined(separator: ", "))
            }
            try? fm.removeItem(at: root)
        }
        lines += try await measureReader(done: &done, of: steps, peak: &peakMemory)
        lines.append("")
        lines.append("Finished: thermal \(Self.thermal), peak memory \(Self.megabytes(peakMemory)), memory now \(Self.megabytes(Self.footprint))")
        fraction = 1
        return lines.joined(separator: "\n")
    }

    /// The reader (E15): a long novel with notes, set and laid out as the reader opens a place,
    /// searched, and summarised for its contents and progress line.
    private func measureReader(done: inout Int, of steps: Int, peak: inout UInt64) async throws -> [String] {
        try await step("Building the benchmark book", done, of: steps)
        var started = Date()
        let book = BookBenchmarkFixture.book()
        let build = Date().timeIntervalSince(started) * 1_000
        done += 1
        let typography = BookTypography()
        let width: CGFloat = 640
        var set: [Double] = [], lay: [Double] = [], search: [Double] = [], summary: [Double] = []
        var hits = 0
        for run in 0..<Self.runs {
            // Open a different place each run, so no chapter is measured twice in a row.
            let center = 1 + (run * 7) % (book.chapters.count - 2)
            try await step("Book: setting three chapters, run \(run + 1)", done, of: steps)
            started = Date()
            let layout = BookTextLayout.make(book: book, chapters: (center - 1)...(center + 1), center: center, typography: typography,
                                             annotations: [], image: { _ in nil }, width: width)
            set.append(Date().timeIntervalSince(started) * 1_000)
            guard layout.contains(chapter: center), layout.string.length > 0 else { throw DomainError.invalid }
            done += 1

            try await step("Book: laying out lines, run \(run + 1)", done, of: steps)
            started = Date()
            let storage = NSTextStorage(attributedString: layout.string)
            let manager = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: width - 2 * typography.margin, height: .greatestFiniteMagnitude))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            manager.ensureLayout(for: container)
            lay.append(Date().timeIntervalSince(started) * 1_000)
            guard manager.numberOfGlyphs > 0 else { throw DomainError.invalid }
            peak = max(peak, Self.footprint)
            done += 1

            try await step("Book: searching, run \(run + 1)", done, of: steps)
            started = Date()
            hits = BookSearch.hits(in: book, for: BookBenchmarkFixture.searchWord).count
            search.append(Date().timeIntervalSince(started) * 1_000)
            done += 1

            try await step("Book: contents and progress, run \(run + 1)", done, of: steps)
            started = Date()
            let progress = BookProgress(book)
            let entries = BookContents.entries(book)
            summary.append(Date().timeIntervalSince(started) * 1_000)
            guard progress.total > 0, !entries.isEmpty else { throw DomainError.invalid }
            done += 1
        }
        let blocks = book.chapters.reduce(0) { $0 + $1.blocks.count }
        var lines = ["", "Book · \(book.chapters.count) chapters · \(blocks) blocks · \(BookProgress(book).total) characters · \(hits) search hits · built in \(BenchmarkMeasure.format(build))"]
        for measure in [BenchmarkMeasure(name: "Set three chapters as text", milliseconds: set),
                        BenchmarkMeasure(name: "Lay out three chapters", milliseconds: lay),
                        BenchmarkMeasure(name: "Search the book", milliseconds: search),
                        BenchmarkMeasure(name: "Contents and progress", milliseconds: summary)] {
            lines.append("  " + measure.line)
            lines.append("    raw: " + measure.milliseconds.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) }.joined(separator: ", "))
        }
        return lines
    }

    static var thermal: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    /// The memory iPadOS counts against the app (physical footprint), in bytes.
    static var footprint: UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    static func megabytes(_ bytes: UInt64) -> String {
        String(format: "%.0f MB", locale: Locale(identifier: "en_US_POSIX"), Double(bytes) / 1_000_000)
    }
}

struct DeviceBenchmarkView: View {
    let header: String
    @StateObject private var benchmark = DeviceBenchmark()
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                if benchmark.running {
                    ProgressView(value: benchmark.fraction) { Text(benchmark.progress).manuscriptText(.subheadline) }
                    Button("Stop", role: .destructive) { benchmark.stop() }
                } else {
                    Button(benchmark.report.isEmpty ? "Run benchmark" : "Run again", systemImage: "stopwatch") {
                        copied = false
                        benchmark.start(header: header)
                    }
                }
            } footer: {
                Text("Builds test notebooks of \(DeviceBenchmark.sizes.map(String.init).joined(separator: ", ")) pages in a temporary folder, then times saving, opening and drawing pages \(DeviceBenchmark.runs) times each. A long test book is then set, laid out and searched as the reader does. Your notebooks are not touched. It takes a few minutes; keep Grimoire open and the iPad unplugged for a typical result.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            if !benchmark.report.isEmpty {
                ManuscriptSection("Results") {
                    Text(benchmark.report)
                        .font(.grimoireReport)
                        .textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy results", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = benchmark.report
                        copied = true
                    }
                }
            }
        }
        .manuscriptList()
        .navigationTitle("Performance benchmark")
        .onDisappear {
            benchmark.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        // Keep the screen awake while timing, so locking does not pause a run.
        .onChange(of: benchmark.running) { _, running in UIApplication.shared.isIdleTimerDisabled = running }
    }
}
