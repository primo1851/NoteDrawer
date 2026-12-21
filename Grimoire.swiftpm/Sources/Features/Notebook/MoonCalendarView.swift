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
                VStack(alignment: .leading, spacing: 16) {
                    header
                    grid(shown)
                    if let selected, let day = shown.first(where: { calendar.isDate($0.day, inSameDayAs: selected) }) {
                        detail(day)
                    }
                    upcoming
                }
                .padding(18)
            }
            .background(ReleaseAppearance.panel)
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
            Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Previous month")
            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year())).font(.system(.title2, design: .serif).weight(.semibold))
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .accessibilityLabel("Next month")
        }
        .overlay(alignment: .trailing) {
            if !calendar.isDate(month, equalTo: Date(), toGranularity: .month) {
                Button("Today") { month = Date(); selected = calendar.startOfDay(for: Date()) }
                    .font(.callout).padding(.trailing, 52)
            }
        }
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
                Text(symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 64) }
            ForEach(shown) { day in cell(day) }
        }
    }

    private func cell(_ day: MoonCalendarDay) -> some View {
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: day.day) } ?? false
        let isToday = calendar.isDateInToday(day.day)
        return Button { selected = day.day } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day.day))")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? ReleaseAppearance.accent : Color.primary)
                Image(systemName: MoonCalendar.symbol(day.phaseName))
                    .font(day.principal != nil ? .body : .caption)
                    .foregroundStyle(day.principal != nil ? Color.primary : Color.secondary)
                HStack(spacing: 3) {
                    if day.sabbat != nil { Image(systemName: "sparkle").font(.caption2).foregroundStyle(ReleaseAppearance.accent) }
                    if !day.pages.isEmpty { Text("\(day.pages.count)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
                }
                .frame(height: 12)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(isSelected ? ReleaseAppearance.accent.opacity(0.16) : ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.day.formatted(date: .long, time: .omitted) + ", " + day.phaseName
                            + (day.sabbat.map { ", " + $0.name } ?? "")
                            + (day.pages.isEmpty ? "" : ", \(day.pages.count) page\(day.pages.count == 1 ? "" : "s")"))
    }

    private func detail(_ day: MoonCalendarDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(day.day.formatted(date: .complete, time: .omitted)).font(.headline)
            Label("\(day.phaseName) · \(Int((day.illumination * 100).rounded()))% lit, \(day.waxing ? "waxing" : "waning")",
                  systemImage: MoonCalendar.symbol(day.phaseName))
            if let sabbat = day.sabbat {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sabbat.name).font(.callout.weight(.semibold))
                        Text(sabbat.meaning).font(.callout).foregroundStyle(.secondary)
                    }
                } icon: { Image(systemName: "sparkle").foregroundStyle(ReleaseAppearance.accent) }
            }
            ForEach(MoonCalendar.notebooks(day.pages, open: model.document.id)) { notebook in pages(notebook) }
            if others == nil {
                Text("Looking in your other notebooks…").font(.callout).foregroundStyle(.secondary)
            } else if day.pages.isEmpty {
                Text("No pages made this day.").font(.callout).foregroundStyle(.secondary)
            }
            if unreadable > 0 {
                Text(unreadable == 1 ? "1 notebook could not be read." : "\(unreadable) notebooks could not be read.")
                    .font(.caption).foregroundStyle(.secondary)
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
            .buttonStyle(.borderedProminent)
            Text("Goes in the open notebook, \(model.document.title).").font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
    }

    /// One notebook's pages for the day, under its title.
    private func pages(_ notebook: CalendarNotebook) -> some View {
        let shown = expanded.contains(notebook.id) ? notebook.pages : Array(notebook.pages.prefix(Self.pageLimit))
        return VStack(alignment: .leading, spacing: 6) {
            Text(notebook.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(shown) { page in
                Button {
                    dismiss()
                    open(page.address)
                } label: {
                    Label(page.title, systemImage: "doc.text").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered).controlSize(.large)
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
        return VStack(alignment: .leading, spacing: 6) {
            Text("Coming up").font(.headline)
            ForEach(Array(sabbats.enumerated()), id: \.offset) { _, item in
                Label("\(item.sabbat.name) · \(item.day.formatted(date: .abbreviated, time: .omitted))", systemImage: "sparkle")
            }
            ForEach(Array(moons.enumerated()), id: \.offset) { _, item in
                Label("\(item.phase.name) · \(item.date.formatted(date: .abbreviated, time: .shortened))",
                      systemImage: MoonCalendar.symbol(item.phase.name))
            }
            Text("Moon times are worked out on this iPad and shown in your time zone.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}
