import Charts
import SwiftUI

/// Library › Reading stats (KAN-55): minutes a day, pages an hour, streaks and the reading in each book.
@MainActor struct ReadingStatsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ReadingStats.goalKey) private var goal = 0
    let log: ReadingLog
    @State private var sessions: [ReadingSession] = []
    @State private var stats: ReadingStats?
    /// The day touched on the chart.
    @State private var touched: Date?

    var body: some View {
        NavigationStack {
            List {
                if let stats {
                    if stats.books.isEmpty {
                        ManuscriptSection("Your reading") {
                            Text("No reading yet. Open a book and turn a few pages, then look here again.")
                                .foregroundStyle(ReleaseAppearance.inkMuted)
                        }
                    } else {
                        summary(stats)
                        minutesSection(stats)
                    }
                    goalSection
                    if !stats.books.isEmpty { booksSection(stats) }
                } else {
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle("Reading stats")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task {
            let saved = log
            sessions = await Task.detached(priority: .userInitiated) { saved.sessions() }.value
            count()
        }
        .onChange(of: goal) { _, _ in count() }
    }

    private func count() {
        stats = ReadingStats(sessions, goalMinutes: goal, now: Date(), calendar: .current)
    }

    // MARK: Numbers

    private func summary(_ stats: ReadingStats) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: ReleaseAppearance.Spacing.inset, alignment: .leading)],
                      alignment: .leading, spacing: ReleaseAppearance.Spacing.inset) {
                tile("Today", stats.today > 0 ? ReadingPace.label(minutes: stats.today / 60) : "0 min",
                     note: goal > 0 ? "of \(goal) min" : nil)
                tile("Pages an hour", stats.pagesPerHour.map { "\(Int($0.rounded()))" } ?? "Not yet",
                     note: stats.pagesPerHour == nil ? "after 5 minutes of reading" : "last 30 days")
                tile("Current streak", ReadingStats.daysLabel(stats.currentStreak))
                tile("Best streak", ReadingStats.daysLabel(stats.bestStreak))
            }
            .padding(.vertical, ReleaseAppearance.Spacing.control)
        }
        .listRowBackground(ReleaseAppearance.panel)
    }

    private func tile(_ title: String, _ value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text(title).manuscriptNote()
            Text(value).manuscriptText(.title2)
            if let note { Text(note).manuscriptNote(.caption) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Minutes a day

    private func minutesSection(_ stats: ReadingStats) -> some View {
        let read = stats.days.filter { $0.seconds > 0 }
        return ManuscriptSection("Minutes a day, last 30 days") {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                Text(readout(stats)).manuscriptText(.callout)
                chart(stats)
            }
            .padding(.vertical, ReleaseAppearance.Spacing.control)
            if !read.isEmpty {
                DisclosureGroup("Days with reading") {
                    ForEach(read.reversed()) { day in
                        LabeledContent(Self.name(day.day), value: ReadingPace.label(minutes: day.seconds / 60))
                    }
                }
            }
        }
    }

    private func chart(_ stats: ReadingStats) -> some View {
        let chosen = chosenDay(stats)
        return Chart {
            ForEach(stats.days) { day in
                BarMark(x: .value("Day", day.day, unit: .day), y: .value("Minutes", day.seconds / 60), width: .ratio(0.7))
                    .foregroundStyle(ReleaseAppearance.accent)
                    .cornerRadius(ReleaseAppearance.Radius.small)
                    .opacity(chosen == nil || chosen?.day == day.day ? 1 : 0.4)
                    .accessibilityLabel(Self.name(day.day))
                    .accessibilityValue(day.seconds > 0 ? ReadingPace.label(minutes: day.seconds / 60) : "No reading")
            }
            if goal > 0 {
                RuleMark(y: .value("Minutes", Double(goal)))
                    .foregroundStyle(ReleaseAppearance.inkMuted)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Goal \(goal) min").manuscriptNote(.caption)
                    }
            }
        }
        .chartXSelection(value: $touched)
        .chartYScale(domain: 0...stats.chartTop(goalMinutes: goal))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(ReleaseAppearance.border)
                AxisValueLabel {
                    if let minutes = value.as(Double.self) { Text("\(Int(minutes))").manuscriptNote(.caption) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(date, format: .dateTime.day().month(.abbreviated)).manuscriptNote(.caption)
                    }
                }
            }
        }
        .frame(height: 220)
    }

    private func chosenDay(_ stats: ReadingStats) -> ReadingStats.Day? {
        touched.flatMap { date in stats.days.last { $0.day <= date } }
    }

    /// The day touched, or the 30 days together.
    private func readout(_ stats: ReadingStats) -> String {
        if let day = chosenDay(stats) {
            guard day.seconds > 0 else { return Self.name(day.day) + ": no reading" }
            return Self.name(day.day) + ": " + ReadingPace.label(minutes: day.seconds / 60).lowercased()
                + ", " + ReadingStats.pagesLabel(day.pages, printed: true).lowercased()
        }
        let read = stats.days.filter { $0.seconds > 0 }
        guard !read.isEmpty else { return "No reading in the last 30 days" }
        return ReadingPace.label(minutes: read.reduce(0) { $0 + $1.seconds } / 60) + " on " + ReadingStats.daysLabel(read.count)
    }

    private static func name(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    // MARK: Goal and books

    private var goalSection: some View {
        ManuscriptSection("Goal", footer: goal == 0
                          ? "Without a goal, any day with reading counts toward the streak."
                          : "A day counts toward the streak when it reaches the goal. A new goal applies to earlier days too.") {
            Picker("Minutes a day", selection: $goal) {
                ForEach(ReadingStats.goals, id: \.self) { minutes in
                    Text(minutes == 0 ? "Off" : "\(minutes) minutes").tag(minutes)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func booksSection(_ stats: ReadingStats) -> some View {
        ManuscriptSection("Books", footer: "Pages are the printed book’s or the PDF’s when the book has them. Other books are counted in standard pages of 1,500 characters. A session counts after 10 seconds and a page turn, and long pauses are left out.") {
            ForEach(stats.books) { book in
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(book.title).manuscriptText(.headline)
                    Text(detail(book)).manuscriptNote()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func detail(_ book: ReadingStats.Book) -> String {
        var parts = [ReadingPace.label(minutes: book.seconds / 60), ReadingStats.pagesLabel(book.pages, printed: book.printed)]
        if let pace = book.pagesPerHour { parts.append("\(Int(pace.rounded())) an hour") }
        parts.append("last read " + Self.name(book.lastRead))
        return parts.joined(separator: " · ")
    }
}
