import WidgetKit
import SwiftUI
import AppIntents

// Grimoire's widgets (E14): today's moon on the Home and Lock Screens, and a way back into the
// last page. The extension cannot see the app's notebooks (that needs a shared app group), so
// the moon is worked out here from MoonCalendar.swift and the Continue widget opens the app,
// which takes you to the page you were on.

@main
struct GrimoireWidgets: WidgetBundle {
    var body: some Widget {
        MoonWidget()
        ContinueWidget()
        CaptureWidget()
    }
}

// MARK: - Moon

enum HemisphereChoice: String, AppEnum, CaseIterable {
    case northern, southern

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Hemisphere"
    static let caseDisplayRepresentations: [HemisphereChoice: DisplayRepresentation] = [
        .northern: "Northern",
        .southern: "Southern",
    ]

    var hemisphere: Hemisphere { self == .southern ? .southern : .northern }
}

struct MoonWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Moon"
    static let description = IntentDescription("Today's moon, the next full or new moon and the next sabbat.")

    @Parameter(title: "Hemisphere", default: .northern)
    var hemisphere: HemisphereChoice
}

struct MoonEntry: TimelineEntry {
    let date: Date
    let moon: MoonToday
}

struct MoonProvider: AppIntentTimelineProvider {
    private func entry(at date: Date, _ configuration: MoonWidgetIntent) -> MoonEntry {
        MoonEntry(date: date, moon: MoonToday.make(at: date, hemisphere: configuration.hemisphere.hemisphere, calendar: .current))
    }

    func placeholder(in context: Context) -> MoonEntry {
        MoonEntry(date: Date(), moon: MoonToday.make(at: Date(), hemisphere: .northern, calendar: .current))
    }

    func snapshot(for configuration: MoonWidgetIntent, in context: Context) async -> MoonEntry {
        entry(at: Date(), configuration)
    }

    /// One entry now and one at each of the next seven midnights; then a fresh timeline.
    func timeline(for configuration: MoonWidgetIntent, in context: Context) async -> Timeline<MoonEntry> {
        let calendar = Calendar.current
        var entries = [entry(at: Date(), configuration)]
        var day = calendar.startOfDay(for: Date())
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            entries.append(entry(at: day.addingTimeInterval(60), configuration))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct MoonWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoonEntry
    var colors = WidgetColors()

    private var moon: MoonToday { entry.moon }

    var body: some View {
        content
            .widgetURL(AppRoute.moonCalendar.url)
            .containerBackground(for: .widget) { colors[.panel] }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 2) {
                moonFace(largest: 28)
                Text("\(Int((moon.illumination * 100).rounded()))%")
                    .manuscriptText(.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(moon.phaseName), \(moon.litText)")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                moonFace(largest: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(moon.phaseName).manuscriptText(.headline).widgetAccentable()
                    Text(moon.litText).manuscriptText(.caption)
                    if let sabbat = moon.sabbatText(calendar: .current) { Text(sabbat).manuscriptText(.caption) }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            // The system draws this line itself, from one symbol and one text.
            Label("\(moon.phaseName) · \(moon.litText)", systemImage: moon.symbol)
        case .systemMedium:
            HStack(spacing: 16) {
                moonFace(largest: 88)
                VStack(alignment: .leading, spacing: 4) {
                    Text(moon.phaseName).manuscriptText(.title2).foregroundStyle(colors[.ink]).widgetAccentable()
                    Text(moon.litText).manuscriptText(.subheadline).foregroundStyle(colors[.inkMuted])
                    if let next = moon.nextPhaseText(calendar: .current) { line(next, symbol: "sparkles") }
                    if let sabbat = moon.sabbatText(calendar: .current) { line(sabbat, symbol: "sun.and.horizon") }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 4) {
                moonFace(largest: 60)
                // Last in line for the room, or it would halve the moon.
                Spacer(minLength: 0).layoutPriority(-1)
                Text(moon.phaseName).manuscriptText(.headline).foregroundStyle(colors[.ink]).widgetAccentable()
                    .lineLimit(2).minimumScaleFactor(0.7).layoutPriority(1)
                Text(moon.litText).manuscriptText(.caption).foregroundStyle(colors[.inkMuted])
                    .lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The app's drawn moon. It gives way to the words when text is large.
    private func moonFace(largest: CGFloat) -> some View {
        MoonDisk(illumination: moon.illumination, waxing: moon.waxing,
                 dark: colors[.tile], lit: colors[.gilt], edge: colors[.controlBorder])
            .aspectRatio(1, contentMode: .fit)
            .frame(minWidth: 20, maxWidth: largest, minHeight: 20, maxHeight: largest)
    }

    private func line(_ text: String, symbol: String) -> some View {
        Label {
            Text(text).foregroundStyle(colors[.ink])
        } icon: {
            Image(systemName: symbol).imageScale(.small).foregroundStyle(colors[.gilt])
        }
        .manuscriptText(.subheadline)
    }
}

struct MoonWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "grimoire.moon", intent: MoonWidgetIntent.self, provider: MoonProvider()) { entry in
            MoonWidgetView(entry: entry)
        }
        .configurationDisplayName("Moon")
        .description("Today's moon, the next full or new moon and the next sabbat. Tap to open the moon calendar.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Continue

struct DayEntry: TimelineEntry {
    let date: Date
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(DayEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date().addingTimeInterval(86_400)
        completion(Timeline(entries: [DayEntry(date: Date())], policy: .after(tomorrow)))
    }
}

struct ContinueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry
    var colors = WidgetColors()

    var body: some View {
        content
            .containerBackground(for: .widget) { colors[.panel] }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "pencil.line").font(.title2)
                .widgetURL(AppRoute.continueWriting.url)
                .accessibilityLabel("Continue writing")
        case .systemMedium:
            HStack(spacing: 8) {
                WidgetButton(title: "Continue", symbol: "pencil.line", route: .continueWriting)
                WidgetButton(title: "Moon calendar", symbol: "calendar", route: .moonCalendar)
            }
        default:
            WidgetTile(title: "Continue", symbol: "pencil.line",
                       detail: Text(entry.date, format: .dateTime.weekday(.wide).day().month()))
                .widgetURL(AppRoute.continueWriting.url)
        }
    }
}

struct ContinueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "grimoire.continue", provider: DayProvider()) { entry in
            ContinueWidgetView(entry: entry)
        }
        .configurationDisplayName("Continue")
        .description("Opens Grimoire at the page you were on, or the moon calendar.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

// MARK: - Capture and Now (E19)

/// A blank page in the Inbox in one tap, and Now beside it. Like Continue, it cannot read the
/// notebooks (no shared app group), so Now opens the list in the app rather than showing it.
struct CaptureWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry
    var colors = WidgetColors()

    var body: some View {
        content
            .containerBackground(for: .widget) { colors[.panel] }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "square.and.pencil").font(.title2)
                .widgetURL(AppRoute.capture.url)
                .accessibilityLabel("Capture a thought")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Capture", systemImage: "square.and.pencil").manuscriptText(.headline).widgetAccentable()
                Text("A blank page in your Inbox").manuscriptText(.caption).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(AppRoute.capture.url)
        case .systemMedium:
            HStack(spacing: 8) {
                WidgetButton(title: "Capture", symbol: "square.and.pencil", route: .capture)
                WidgetButton(title: "Now", symbol: "checklist.checked", route: .now)
            }
        default:
            WidgetTile(title: "Capture", symbol: "square.and.pencil", detail: Text("A blank page in your Inbox"))
                .widgetURL(AppRoute.capture.url)
        }
    }
}

struct CaptureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "grimoire.capture", provider: DayProvider()) { entry in
            CaptureWidgetView(entry: entry)
        }
        .configurationDisplayName("Capture and Now")
        .description("A blank page in your Inbox in one tap; the medium size adds Now, today's tasks and routines.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
