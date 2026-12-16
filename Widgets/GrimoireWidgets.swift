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

    private var moon: MoonToday { entry.moon }
    private static let accent = Color(red: 0.86, green: 0.75, blue: 0.95)

    var body: some View {
        content
            .widgetURL(AppRoute.moonCalendar.url)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.12, green: 0.09, blue: 0.18), Color(red: 0.2, green: 0.14, blue: 0.27)],
                               startPoint: .top, endPoint: .bottom)
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: moon.symbol).font(.title3)
                Text("\(Int((moon.illumination * 100).rounded()))%").font(.caption2.monospacedDigit())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(moon.phaseName), \(moon.litText)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(moon.phaseName, systemImage: moon.symbol).font(.headline).widgetAccentable()
                Text(moon.litText).font(.caption)
                if let sabbat = moon.sabbatText(calendar: .current) { Text(sabbat).font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Label("\(moon.phaseName) · \(moon.litText)", systemImage: moon.symbol)
        case .systemMedium:
            HStack(spacing: 16) {
                moonFace
                VStack(alignment: .leading, spacing: 4) {
                    Text(moon.phaseName).font(.system(.headline, design: .serif))
                    Text(moon.litText).font(.caption).foregroundStyle(.white.opacity(0.75))
                    if let next = moon.nextPhaseText(calendar: .current) {
                        Label(next, systemImage: "sparkles").font(.caption)
                    }
                    if let sabbat = moon.sabbatText(calendar: .current) {
                        Label(sabbat, systemImage: "sun.and.horizon").font(.caption)
                    }
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                moonFace
                Spacer(minLength: 0)
                Text(moon.phaseName).font(.system(.subheadline, design: .serif).weight(.semibold)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.8)
                Text(moon.litText).font(.caption2).foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var moonFace: some View {
        Image(systemName: moon.symbol)
            .font(.system(size: family == .systemMedium ? 54 : 40))
            .foregroundStyle(Self.accent)
            .accessibilityLabel(moon.phaseName)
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
    private static let ink = Color(red: 0.43, green: 0.28, blue: 0.56)

    var body: some View {
        content
            .containerBackground(for: .widget) { Color(red: 0.98, green: 0.96, blue: 0.93) }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "pencil.line").font(.title2)
                .widgetURL(AppRoute.continueWriting.url)
                .accessibilityLabel("Continue writing")
        case .systemMedium:
            HStack(spacing: 10) {
                button("Continue", symbol: "pencil.line", route: .continueWriting)
                button("Moon calendar", symbol: "calendar", route: .moonCalendar)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "pencil.line").font(.system(size: 30)).foregroundStyle(Self.ink)
                Spacer(minLength: 0)
                Text("Continue").font(.system(.headline, design: .serif)).foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.16))
                Text(entry.date, format: .dateTime.weekday(.wide).day().month()).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(AppRoute.continueWriting.url)
        }
    }

    private func button(_ title: String, symbol: String, route: AppRoute) -> some View {
        Link(destination: route.url) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(Self.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Self.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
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
    private static let ink = Color(red: 0.43, green: 0.28, blue: 0.56)

    var body: some View {
        content
            .containerBackground(for: .widget) { Color(red: 0.98, green: 0.96, blue: 0.93) }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "square.and.pencil").font(.title2)
                .widgetURL(AppRoute.capture.url)
                .accessibilityLabel("Capture a thought")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Capture", systemImage: "square.and.pencil").font(.headline).widgetAccentable()
                Text("A blank page in your Inbox").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(AppRoute.capture.url)
        case .systemMedium:
            HStack(spacing: 10) {
                button("Capture", symbol: "square.and.pencil", route: .capture)
                button("Now", symbol: "checklist.checked", route: .now)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "square.and.pencil").font(.system(size: 30)).foregroundStyle(Self.ink)
                Spacer(minLength: 0)
                Text("Capture").font(.system(.headline, design: .serif)).foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.16))
                Text("A blank page in your Inbox").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(AppRoute.capture.url)
        }
    }

    private func button(_ title: String, symbol: String, route: AppRoute) -> some View {
        Link(destination: route.url) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(Self.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Self.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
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
