import SwiftUI

/// Every checkbox from every notebook (E12), ticked off here or on its page.
@MainActor struct ActionItemsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: WorkspaceModel
    let open: (PageAddress) -> Void
    @State private var items: [ActionItem] = []
    @State private var loading = true
    @State private var problem: String?
    @AppStorage("grimoire.actions.show") private var showing = "Open"

    private struct PageGroup: Identifiable {
        var address: PageAddress
        var notebook: String
        var page: String
        var items: [ActionItem]
        var id: String { address.id }
    }

    private var shown: [ActionItem] {
        switch showing {
        case "Done": return items.filter(\.done)
        case "All": return items
        default: return items.filter { !$0.done }
        }
    }

    private var groups: [PageGroup] {
        var out: [PageGroup] = []
        for item in shown {
            if let i = out.firstIndex(where: { $0.address == item.address }) {
                out[i].items.append(item)
            } else {
                out.append(PageGroup(address: item.address, notebook: item.notebookTitle, page: item.pageName, items: [item]))
            }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Show", selection: $showing) {
                        Text("Open").tag("Open")
                        Text("Done").tag("Done")
                        Text("All").tag("All")
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Checkboxes from every notebook: “- [ ]” lines in text, and the box the square stroke adds. Ticking one here ticks it on its page.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                if loading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if shown.isEmpty {
                    Text(showing == "Open" ? "Nothing open. Well done." : "No actions here yet.")
                        .foregroundStyle(ReleaseAppearance.inkMuted)
                        .listRowBackground(ReleaseAppearance.panel)
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { item in row(item) }
                    } header: {
                        Button {
                            dismiss()
                            open(group.address)
                        } label: {
                            HStack(spacing: ReleaseAppearance.Spacing.control) {
                                Text(group.page).manuscriptText(.subheadline).fontWeight(.semibold).foregroundStyle(ReleaseAppearance.ink)
                                Text(group.notebook).manuscriptNote(.caption)
                                Spacer()
                                Image(systemName: "arrow.up.right.square")
                            }
                            .textCase(nil)
                        }
                        .accessibilityLabel("Open \(group.page) in \(group.notebook)")
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle("Actions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await load() } }
                        .disabled(loading)
                }
            }
            .alert("Actions", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
            .task { await load() }
        }
    }

    private func row(_ item: ActionItem) -> some View {
        Button { toggle(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: item.done ? "checkmark.square.fill" : "square")
                    .font(.grimoireSymbol(.title3))
                    .foregroundStyle(ReleaseAppearance.accent)
                Text(item.text)
                    .strikethrough(item.done)
                    .foregroundStyle(item.done ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.text)
        .accessibilityValue(item.done ? "Done" : "Open")
        .accessibilityHint(item.done ? "Marks it as not done" : "Marks it as done")
    }

    private func toggle(_ item: ActionItem) {
        guard let document = model.snapshot(item.notebookID), let page = ActionItems.toggling(item, in: document) else {
            problem = "This line has changed on its page, so the list was refreshed."
            Task { await load() }
            return
        }
        guard model.replacePage(page, in: item.notebookID) else {
            problem = model.status
            return
        }
        if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].done.toggle() }
        Haptics.selection()
    }

    private func load() async {
        loading = true
        let documents = await model.allDocuments()
        items = documents.flatMap { ActionItems.items(in: $0) }
        loading = false
    }
}

/// A week at a glance (E12): the pages made in every notebook, the actions still open and the moons.
@MainActor struct WeeklyReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: WorkspaceModel
    let open: (PageAddress) -> Void
    let addPage: (_ name: String, _ text: String) -> Void
    @AppStorage("grimoire.calendar.hemisphere") private var hemisphereName = Hemisphere.northern.rawValue
    @State private var anchor = Date()
    @State private var documents: [DomainDocument]?
    @State private var review: WeeklyReview?

    private var calendar: Calendar { Calendar.current }
    private var hemisphere: Hemisphere { Hemisphere(rawValue: hemisphereName) ?? .northern }
    private var week: DateInterval { WeeklyReviewBuilder.week(containing: anchor, calendar: calendar) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
                            .accessibilityLabel("Previous week")
                        Spacer()
                        VStack(spacing: ReleaseAppearance.Spacing.small) {
                            Text("Week of " + week.start.formatted(.dateTime.day().month(.wide)))
                                .manuscriptText(.title2)
                            if !calendar.isDate(anchor, equalTo: Date(), toGranularity: .weekOfYear) {
                                Button("This week") { anchor = Date() }.manuscriptText(.caption)
                            }
                        }
                        Spacer()
                        Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
                            .accessibilityLabel("Next week")
                    }
                    .buttonStyle(.borderless)
                }
                .listRowBackground(ReleaseAppearance.panel)
                if let review {
                    ManuscriptSection("Moon") {
                        ForEach(review.days) { day in
                            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                                Image(systemName: MoonCalendar.symbol(day.phaseName)).foregroundStyle(ReleaseAppearance.gilt).frame(width: 24)
                                    .accessibilityHidden(true)
                                Text(day.day.formatted(.dateTime.weekday(.abbreviated).day()))
                                    .frame(width: 70, alignment: .leading)
                                Text([day.principal?.name ?? day.phaseName, day.sabbat?.name].compactMap { $0 }.joined(separator: " · "))
                                    .fontWeight(day.principal != nil || day.sabbat != nil ? .semibold : .regular)
                                Spacer()
                            }
                            .manuscriptText(.callout)
                        }
                    }
                    Section {
                        if review.pages.isEmpty {
                            Text("No pages made this week. Pages record the day they were made from this version on.")
                                .foregroundStyle(ReleaseAppearance.inkMuted)
                        }
                        ForEach(review.pages) { page in
                            Button {
                                dismiss()
                                open(page.address)
                            } label: {
                                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                    Text(page.title).foregroundStyle(ReleaseAppearance.ink)
                                    Text(page.notebookTitle + " · " + page.created.formatted(.dateTime.weekday(.wide).hour().minute()))
                                        .manuscriptNote(.caption)
                                }
                            }
                        }
                    } header: {
                        Text("Pages made (\(review.pages.count))").rubricHeading()
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                    Section {
                        if review.openActions.isEmpty { Text("Nothing open.").foregroundStyle(ReleaseAppearance.inkMuted) }
                        ForEach(Array(review.openActions.prefix(100))) { item in
                            Button {
                                dismiss()
                                open(item.address)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: ReleaseAppearance.Spacing.panel) {
                                    Image(systemName: "square").foregroundStyle(ReleaseAppearance.accent)
                                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                        Text(item.text).foregroundStyle(ReleaseAppearance.ink)
                                        Text(item.pageName + " · " + item.notebookTitle).manuscriptNote(.caption)
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Open actions (\(review.openActions.count))" + (review.doneActions > 0 ? " · \(review.doneActions) done this week" : "")).rubricHeading()
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                } else {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }
            }
            .manuscriptList()
            .navigationTitle("Weekly review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add as a page", systemImage: "doc.badge.plus") {
                        guard let review else { return }
                        addPage("Week of " + review.week.start.formatted(.dateTime.day().month(.abbreviated)),
                                WeeklyReviewBuilder.text(review, calendar: calendar))
                        dismiss()
                    }
                    .disabled(review == nil)
                }
            }
            .task {
                documents = await model.allDocuments()
                rebuild()
            }
            .onChange(of: anchor) { _, _ in rebuild() }
            .onChange(of: hemisphereName) { _, _ in rebuild() }
        }
    }

    private func shift(_ weeks: Int) {
        anchor = calendar.date(byAdding: .weekOfYear, value: weeks, to: anchor) ?? anchor
    }

    private func rebuild() {
        guard let documents else { return }
        review = WeeklyReviewBuilder.review(week: week, documents: documents, hemisphere: hemisphere, calendar: calendar)
    }
}
