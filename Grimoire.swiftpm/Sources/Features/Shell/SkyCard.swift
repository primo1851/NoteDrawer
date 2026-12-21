import SwiftUI

/// Today's sky on Home (KAN-130): the moon's phase and light, its sign and the next, the day's
/// ruler and the next sabbat. VoiceOver reads the card as one element.
@MainActor struct SkyCard: View {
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
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text("Today's sky").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .manuscriptCard(framed: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's sky")
        .accessibilityValue(sky.accessibilityText(now: now, calendar: calendar))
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

/// The moon as it looks tonight: a `tile` disk with its lit part in gilt, on the side the Sun
/// lights it from (the right while waxing, seen from the north).
struct MoonDrawing: View {
    let illumination: Double
    let waxing: Bool

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let disk = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disk, with: .color(ReleaseAppearance.tile))
            // The terminator is a half ellipse whose width runs from +r (new) through 0 (quarter) to -r (full).
            let lit = min(max(illumination, 0), 1)
            let terminator = radius * (1 - 2 * lit)
            let side: CGFloat = waxing ? 1 : -1
            var path = Path()
            path.move(to: CGPoint(x: center.x, y: center.y - radius))
            path.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: !waxing)
            let steps = 32
            for i in 0...steps {
                let angle = Double.pi / 2 - Double.pi * Double(i) / Double(steps)
                path.addLine(to: CGPoint(x: center.x + side * terminator * CGFloat(cos(angle)),
                                         y: center.y + radius * CGFloat(sin(angle))))
            }
            path.closeSubpath()
            context.fill(path, with: .color(ReleaseAppearance.gilt))
            context.stroke(disk, with: .color(ReleaseAppearance.border), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
