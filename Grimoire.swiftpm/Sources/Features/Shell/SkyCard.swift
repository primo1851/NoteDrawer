import SwiftUI

/// Today's sky on Home (KAN-130): the moon's phase and light, its sign and the next, the day's
/// ruler and the next sabbat. The whole card is a button to the moon calendar, and VoiceOver
/// reads it as one element.
@MainActor struct SkyCard: View {
    let onCalendar: () -> Void
    @AppStorage("grimoire.calendar.hemisphere") private var hemisphereName = Hemisphere.northern.rawValue
    @Environment(\.dynamicTypeSize) private var textSize
    /// Bumped at the ingress, every ten minutes, and when the day or the time zone changes, so
    /// the card works the sky out again.
    @State private var tick = 0

    var body: some View {
        let calendar = Calendar.current
        let today = SkyCache.today(hemisphere: Hemisphere(rawValue: hemisphereName) ?? .northern,
                                   calendar: calendar, tick: tick)
        let sky = today.sky, now = today.now
        Button(action: onCalendar) {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                heading
                HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.inset) {
                    if !textSize.isAccessibilitySize {
                        MoonDrawing(illumination: sky.moon.illumination, waxing: sky.moon.waxing)
                            .frame(width: 96, height: 96)
                    }
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                        line(glyph: "☾", title: sky.moon.phaseName, detail: sky.phaseLine(calendar: calendar))
                        line(glyph: sky.sign.glyph, title: sky.signLine, detail: sky.ingressLine(now: now, calendar: calendar))
                        line(glyph: sky.ruler.glyph, title: sky.ruler.dayTitle, detail: nil)
                        if let sabbat = sky.sabbatLine(calendar: calendar) {
                            line(glyph: "✦", title: sabbat, detail: nil)
                        }
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .manuscriptCard(framed: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Today's sky")
        .accessibilityValue(sky.accessibilityText(now: now, calendar: calendar))
        .accessibilityHint("Opens the moon calendar")
        .accessibilityIdentifier("Today's sky")
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            tick += 1
        }
        // While Home stays open, work the sky out again at the ingress or every ten minutes.
        .task(id: tick) {
            let wait = max(sky.refreshDate(after: Date()).timeIntervalSinceNow, 1)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            if !Task.isCancelled { tick += 1 }
        }
    }

    /// The card's name and where a tap leads, one above the other when the line is too short.
    private var heading: some View {
        let name = Text("Today's sky").rubricHeading()
        let link = HStack(spacing: ReleaseAppearance.Spacing.small) {
            Text("Calendar")
            Image(systemName: "chevron.right")
        }
        .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.accent)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: ReleaseAppearance.Spacing.inset) {
                name
                Spacer(minLength: 0)
                link
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                name
                link
            }
        }
    }

    private func line(glyph: String, title: String, detail: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: ReleaseAppearance.Spacing.control) {
            Text(glyph).manuscriptText(.headline).foregroundStyle(ReleaseAppearance.gilt)
                .frame(minWidth: 24, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).manuscriptText(.headline).foregroundStyle(ReleaseAppearance.ink)
                if let detail {
                    Text(detail).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The sky is worked out at most every ten minutes, so redrawing Home costs nothing.
@MainActor enum SkyCache {
    private static var last: (sky: SkyToday, at: Date, hemisphere: Hemisphere, zone: TimeZone, tick: Int)?

    static func today(hemisphere: Hemisphere, calendar: Calendar, tick: Int) -> (sky: SkyToday, now: Date) {
        let now = Date()
        if let last, last.hemisphere == hemisphere, last.zone == calendar.timeZone, last.tick == tick,
           now.timeIntervalSince(last.at) < 600, now < last.sky.ingress,
           calendar.isDate(now, inSameDayAs: last.at) {
            return (last.sky, now)
        }
        let sky = SkyToday.make(at: now, hemisphere: hemisphere, calendar: calendar)
        last = (sky, now, hemisphere, calendar.timeZone, tick)
        return (sky, now)
    }
}

/// The moon as it looks tonight, in the app's colors: a `tile` disk with its lit part in gilt.
struct MoonDrawing: View {
    let illumination: Double
    let waxing: Bool

    var body: some View {
        MoonDisk(illumination: illumination, waxing: waxing,
                 dark: ReleaseAppearance.tile, lit: ReleaseAppearance.gilt, edge: ReleaseAppearance.border)
    }
}
