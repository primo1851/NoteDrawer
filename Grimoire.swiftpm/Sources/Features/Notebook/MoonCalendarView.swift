import SwiftUI

/// The moon and sabbat calendar (E11): a month of moons, the sabbats for your hemisphere and the
/// pages made each day in every notebook. Tap a day for its pages or to start one from a template.
@MainActor struct MoonCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: WorkspaceModel
    let templates: [PageTemplate]
    let open: (PageAddress) -> Void
    let newPage: (PageTemplate?, Date) -> Void
    @AppStorage("grimoire.calendar.hemisphere") private var hemisphereName = Hemisphere.northern.rawValue
    @State private var month = Date()
    @State private var selected: Date? = Calendar.current.startOfDay(for: Date())

    private var calendar: Calendar { Calendar.current }
    private var hemisphere: Hemisphere { Hemisphere(rawValue: hemisphereName) ?? .northern }
    /// The other notebooks' pages; nil until they have been read.
    @State private var others: [DatedPage]?
    @State private var unreadable = 0
    /// Notebooks showing every page of a day, past the first few.
    @State private var expanded: Set<UUID> = []
    /// An imported PDF can put hundreds of pages on one day.
    private static let pageLimit = 8

    /// The open notebook's pages are here at once; the rest join them when they have been read.
    private var dated: [DatedPage] { DatedPage.all(in: model.document) + (others ?? []) }
    private var days: [MoonCalendarDay] {
        MoonCalendar.month(containing: month, hemisphere: hemisphere, calendar: calendar, pages: dated)
    }

    var body: some View {
        NavigationStack {
            let shown = days
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                    header
                    ManuscriptDoubleRule()
                    grid(shown)
                    if let selected, let day = shown.first(where: { calendar.isDate($0.day, inSameDayAs: selected) }) {
                        detail(day)
                    }
                    upcoming
                }
                .padding(ReleaseAppearance.Spacing.section)
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Moon calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Picker("Hemisphere", selection: $hemisphereName) {
                        ForEach(Hemisphere.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .pickerStyle(.menu)
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        let current = model.document.id
        let read = await model.notebookSummaries()
        guard !Task.isCancelled else { return }
        others = read.filter { $0.id != current }.flatMap(\.dated)
        unreadable = max(0, model.books.count - read.count)
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { monthArrow("chevron.left") }
                .accessibilityLabel("Previous month")
            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year())).manuscriptText(.title)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { shift(1) } label: { monthArrow("chevron.right") }
                .accessibilityLabel("Next month")
        }
        .overlay(alignment: .trailing) {
            if !calendar.isDate(month, equalTo: Date(), toGranularity: .month) {
                Button("Today") { month = Date(); selected = calendar.startOfDay(for: Date()) }
                    .manuscriptText(.callout)
                    .frame(minHeight: ReleaseAppearance.touchTarget)
                    .padding(.trailing, ReleaseAppearance.touchTarget + ReleaseAppearance.Spacing.control)
            }
        }
    }

    private func monthArrow(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.grimoireSymbol(size: ReleaseAppearance.iconSize))
            .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
    }

    private func shift(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) { month = next; selected = nil }
    }

    private func grid(_ shown: [MoonCalendarDay]) -> some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        let ordered = Array(symbols[first...] + symbols[..<first])
        let lead = shown.first.map { (calendar.component(.weekday, from: $0.day) - calendar.firstWeekday + 7) % 7 } ?? 0
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, symbol in
                Text(symbol).manuscriptNote(.caption).fontWeight(.semibold)
            }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 68) }
            ForEach(shown) { day in cell(day) }
        }
    }

    private func cell(_ day: MoonCalendarDay) -> some View {
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: day.day) } ?? false
        let isToday = calendar.isDateInToday(day.day)
        let shape = RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
        return Button { selected = day.day } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day.day))")
                    .manuscriptText(isToday ? .headline : .callout)
                    .foregroundStyle(isToday ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                Image(systemName: MoonCalendar.symbol(day.phaseName))
                    .font(.grimoireSymbol(day.principal != nil ? .body : .caption))
                    .foregroundStyle(day.principal != nil ? ReleaseAppearance.gilt : ReleaseAppearance.inkMuted)
                HStack(spacing: 3) {
                    if day.sabbat != nil {
                        Image(systemName: "sparkle").font(.grimoireSymbol(.caption2)).foregroundStyle(ReleaseAppearance.gilt)
                    }
                    if !day.pages.isEmpty { Text("\(day.pages.count)").manuscriptNote(.caption).fontWeight(.semibold) }
                }
                .frame(minHeight: 14)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(isSelected ? ReleaseAppearance.selection : ReleaseAppearance.tile, in: shape)
            // The outline marks the chosen day by shape as well as color.
            .overlay { if isSelected { shape.strokeBorder(ReleaseAppearance.accent, lineWidth: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.day.formatted(date: .long, time: .omitted) + ", " + day.phaseName
                            + (day.sabbat.map { ", " + $0.name } ?? "")
                            + (day.pages.isEmpty ? "" : ", \(day.pages.count) page\(day.pages.count == 1 ? "" : "s")"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(_ day: MoonCalendarDay) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text(day.day.formatted(date: .complete, time: .omitted)).manuscriptText(.title2)
                .accessibilityAddTraits(.isHeader)
            giltLabel("\(day.phaseName) · \(Int((day.illumination * 100).rounded()))% lit, \(day.waxing ? "waxing" : "waning")",
                      symbol: MoonCalendar.symbol(day.phaseName))
            if let sabbat = day.sabbat {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sabbat.name).manuscriptText(.headline)
                        Text(sabbat.meaning).manuscriptNote(.callout)
                    }
                } icon: { Image(systemName: "sparkle").foregroundStyle(ReleaseAppearance.gilt) }
            }
            ForEach(MoonCalendar.notebooks(day.pages, open: model.document.id)) { notebook in pages(notebook) }
            if others == nil {
                Text("Looking in your other notebooks…").manuscriptNote(.callout)
            } else if day.pages.isEmpty {
                Text("No pages made this day.").manuscriptNote(.callout)
            }
            if unreadable > 0 {
                Text(unreadable == 1 ? "1 notebook could not be read." : "\(unreadable) notebooks could not be read.")
                    .manuscriptNote()
            }
            Menu {
                Button("Blank page", systemImage: "doc") { newPage(nil, day.day); dismiss() }
                if !templates.isEmpty {
                    Divider()
                    ForEach(templates) { template in
                        Button(template.name) { newPage(template, day.day); dismiss() }
                    }
                }
            } label: {
                Label("New page for this day", systemImage: "plus")
            }
            .menuStyle(.button).grimoirePrimaryButton()
            Text("Goes in the open notebook, \(model.document.title).").manuscriptNote()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .manuscriptCard(framed: true)
    }

    private func giltLabel(_ text: String, symbol: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(ReleaseAppearance.gilt) }
    }

    /// One notebook's pages for the day, under its title.
    private func pages(_ notebook: CalendarNotebook) -> some View {
        let shown = expanded.contains(notebook.id) ? notebook.pages : Array(notebook.pages.prefix(Self.pageLimit))
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Text(notebook.title).rubricHeading()
                .accessibilityAddTraits(.isHeader)
            ForEach(shown) { page in
                Button {
                    dismiss()
                    open(page.address)
                } label: {
                    Label(page.title, systemImage: "doc.text").frame(maxWidth: .infinity, alignment: .leading)
                }
                .grimoireSecondaryButton()
                .accessibilityLabel("\(page.title), \(notebook.title)")
            }
            if shown.count < notebook.pages.count {
                Button("Show all \(notebook.pages.count) pages") { expanded.insert(notebook.id) }
                    .frame(minHeight: ReleaseAppearance.touchTarget)
                    .accessibilityLabel("Show all \(notebook.pages.count) pages in \(notebook.title)")
            }
        }
    }

    /// The next sabbats and full and new moons, from today.
    private var upcoming: some View {
        let now = Date()
        let year = calendar.component(.year, from: now)
        let sabbats = (SabbatCalendar.days(year: year, hemisphere: hemisphere, calendar: calendar)
                       + SabbatCalendar.days(year: year + 1, hemisphere: hemisphere, calendar: calendar))
            .filter { $0.day >= calendar.startOfDay(for: now) }.prefix(3)
        let moons = LunarPhase.phases(from: now, to: now.addingTimeInterval(45 * 86_400))
            .filter { $0.phase == .full || $0.phase == .new }.prefix(3)
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Text("Coming up").rubricHeading().accessibilityAddTraits(.isHeader)
            ForEach(Array(sabbats.enumerated()), id: \.offset) { _, item in
                giltLabel("\(item.sabbat.name) · \(item.day.formatted(date: .abbreviated, time: .omitted))", symbol: "sparkle")
            }
            ForEach(Array(moons.enumerated()), id: \.offset) { _, item in
                giltLabel("\(item.phase.name) · \(item.date.formatted(date: .abbreviated, time: .shortened))",
                          symbol: MoonCalendar.symbol(item.phase.name))
            }
            Text("Moon times are worked out on this iPad and shown in your time zone.")
                .manuscriptNote()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .manuscriptCard(framed: true)
    }
}
