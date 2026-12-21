import SwiftUI

/// Now (E19): today's routines and tasks, and the next small step of each. Everything else
/// waits folded away as Still open or Later, never as overdue.
@MainActor struct NowView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: WorkspaceModel
    @ObservedObject var organiser = Organiser.shared
    let open: (PageAddress) -> Void
    let capture: () -> Void
    @State private var items: [ActionItem] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var stepsFor: ActionItem?
    @State private var pickingDayFor: ActionItem?
    @State private var editingRoutines = false
    @State private var showOpen = false
    @State private var showLater = false
    @AppStorage("grimoire.steps.oneAtATime") private var oneStepAtATime = true

    private var summary: NowSummary { NowList.build(items: items, state: organiser.state, now: Date()) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                        Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .manuscriptText(.title2)
                        Text("Only what matters today. Everything else waits quietly below.")
                            .manuscriptNote(.subheadline)
                    }
                    .listRowBackground(Color.clear)
                    Button(action: { dismiss(); capture() }) {
                        Label("Capture a thought", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
                if loading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                        .listRowBackground(ReleaseAppearance.panel)
                } else {
                    routineSections
                    ManuscriptSection("Today") {
                        if summary.today.isEmpty {
                            Text("Nothing for today. Tasks you remind yourself of today, and tasks on today's pages, appear here.")
                                .manuscriptNote(.callout)
                        }
                        ForEach(summary.today) { row($0) }
                    }
                    if !summary.open.isEmpty {
                        Section {
                            DisclosureGroup(isExpanded: $showOpen) {
                                ForEach(summary.open) { row($0) }
                            } label: {
                                Text("Still open · \(summary.open.count)").manuscriptText(.headline)
                            }
                        }
                        .listRowBackground(ReleaseAppearance.panel)
                    }
                    if !summary.later.isEmpty {
                        Section {
                            DisclosureGroup(isExpanded: $showLater) {
                                ForEach(summary.later) { row($0) }
                            } label: {
                                Text("Later · \(summary.later.count)").manuscriptText(.headline)
                            }
                        }
                        .listRowBackground(ReleaseAppearance.panel)
                    }
                }
            }
            .manuscriptList()
            .navigationTitle("Now")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
                ToolbarItem(placement: .primaryAction) {
                    Button("Routines", systemImage: "repeat") { editingRoutines = true }
                }
            }
            .alert("Now", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(problem ?? "") }
            .sheet(item: $stepsFor) { item in TaskStepsSheet(item: item) }
            .sheet(item: $pickingDayFor) { item in ReminderDaySheet(item: item) }
            .sheet(isPresented: $editingRoutines) { RoutinesEditor() }
            .task { await load() }
        }
    }

    // MARK: Routines

    @ViewBuilder private var routineSections: some View {
        ForEach(summary.routines) { routine in
            Section {
                ForEach(routine.items) { item in
                    let ticked = organiser.state.isTicked(item.id, on: Date())
                    Button {
                        organiser.change { $0.toggleTick(item.id, on: Date()) }
                        Haptics.selection()
                    } label: {
                        HStack(spacing: ReleaseAppearance.Spacing.panel) {
                            Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                                .font(.grimoireSymbol(.title2)).foregroundStyle(ReleaseAppearance.accent)
                            Text(item.text).strikethrough(ticked)
                                .foregroundStyle(ticked ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.text)
                    .accessibilityValue(ticked ? "Done" : "Open")
                }
            } header: {
                Label(routine.name, systemImage: routine.time.symbol).rubricHeading()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

    // MARK: Tasks

    private func row(_ item: ActionItem) -> some View {
        let detail = organiser.state.detail(for: item)
        return HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.panel) {
            Button { toggle(item) } label: {
                Image(systemName: item.done ? "checkmark.square.fill" : "square")
                    .font(.grimoireSymbol(.title2)).foregroundStyle(ReleaseAppearance.accent)
                    .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.done ? "Mark as not done" : "Mark as done")
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(item.text).manuscriptText(.body)
                if let steps = detail?.steps, !steps.isEmpty {
                    if oneStepAtATime {
                        if let next = detail?.nextStep {
                            Button { tickStep(item, next) } label: {
                                Label("Next: " + next.text, systemImage: "circle")
                                    .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink)
                                    .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Label("All steps done", systemImage: "checkmark.circle").manuscriptNote(.callout)
                        }
                    } else {
                        ForEach(steps) { step in
                            Button { tickStep(item, step) } label: {
                                Label(step.text, systemImage: step.done ? "checkmark.circle.fill" : "circle")
                                    .manuscriptText(.callout).foregroundStyle(step.done ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
                                    .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                HStack(spacing: ReleaseAppearance.Spacing.control) {
                    if let remind = detail?.remindAt {
                        Label(remind.formatted(.dateTime.weekday(.abbreviated).hour().minute()), systemImage: "bell")
                    }
                    Text(item.notebookTitle + " · " + item.pageName).lineLimit(1)
                }
                .manuscriptNote(.caption)
            }
            .padding(.top, ReleaseAppearance.Spacing.panel)
            Spacer(minLength: 0)
            taskMenu(item, detail: detail)
        }
    }

    private func taskMenu(_ item: ActionItem, detail: TaskDetail?) -> some View {
        Menu {
            Section("Remind me") {
                ForEach(ReminderChoice.allCases) { choice in
                    if let date = choice.date(from: Date()) {
                        Button(choice.rawValue) { organiser.setReminder(item, at: date) }
                    }
                }
                Button("Pick a day…") { pickingDayFor = item }
                if detail?.remindAt != nil {
                    Button("No reminder", role: .destructive) { organiser.setReminder(item, at: nil) }
                }
            }
            Button(detail?.later == true ? "Back to Now" : "Later", systemImage: detail?.later == true ? "arrow.uturn.up" : "moon.zzz") {
                organiser.change { $0.update(item) { $0.later = detail?.later == true ? nil : true } }
            }
            Button("Steps…", systemImage: "list.bullet.indent") { stepsFor = item }
            Button("Open the page", systemImage: "arrow.up.right.square") { dismiss(); open(item.address) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.grimoireSymbol(.title3))
                .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(item.text)")
    }

    private func tickStep(_ item: ActionItem, _ step: TaskStep) {
        organiser.change { state in
            state.update(item) { detail in
                guard var steps = detail.steps, let i = steps.firstIndex(where: { $0.id == step.id }) else { return }
                steps[i].done.toggle()
                detail.steps = steps
            }
        }
        Haptics.selection()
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
        if !item.done { Reminders.cancel(item.id) }
        Haptics.selection()
    }

    private func load() async {
        loading = true
        organiser.attach(notebooks: model.root)
        let documents = await model.allDocuments()
        items = documents.flatMap { ActionItems.items(in: $0) }
        organiser.rescheduleReminders(items: items)
        loading = false
    }
}

/// A task's small steps, added by writing (Scribble) and ticked with the Pencil.
@MainActor struct TaskStepsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var organiser = Organiser.shared
    let item: ActionItem
    @State private var draft = ""
    @AppStorage("grimoire.steps.oneAtATime") private var oneStepAtATime = true

    private var steps: [TaskStep] { organiser.state.detail(for: item)?.steps ?? [] }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(item.text).manuscriptText(.headline)
                    Toggle("Show one step at a time", isOn: $oneStepAtATime)
                } footer: {
                    Text("Small steps make a big task easier to start. Now shows the next one.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Steps") {
                    ForEach(steps) { step in
                        Button {
                            change { list in
                                if let i = list.firstIndex(where: { $0.id == step.id }) { list[i].done.toggle() }
                            }
                        } label: {
                            Label(step.text, systemImage: step.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(step.done ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
                                .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in change { $0.remove(atOffsets: offsets) } }
                    .onMove { from, to in change { $0.move(fromOffsets: from, toOffset: to) } }
                    HStack {
                        TextField("Write a step", text: $draft)
                            .onSubmit(add)
                            .frame(minHeight: ReleaseAppearance.touchTarget)
                        Button("Add", action: add).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .manuscriptList()
            .navigationTitle("Steps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { add(); dismiss() }.fontWeight(.semibold) }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
        }
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        change { $0.append(TaskStep(text: String(text.prefix(200)))) }
        draft = ""
    }

    private func change(_ body: (inout [TaskStep]) -> Void) {
        organiser.change { state in
            state.update(item) { detail in
                var list = detail.steps ?? []
                body(&list)
                detail.steps = list.isEmpty ? nil : list
            }
        }
    }
}

/// A reminder on a chosen day, at nine in the morning; the day is tapped on a month.
@MainActor struct ReminderDaySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var organiser = Organiser.shared
    let item: ActionItem
    @State private var day = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var hour = ReminderChoice.morningHour

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Day", selection: $day, in: Date()..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Time") {
                    Picker("Time", selection: $hour) {
                        Text("Morning").tag(ReminderChoice.morningHour)
                        Text("Afternoon").tag(ReminderChoice.afternoonHour)
                        Text("Evening").tag(ReminderChoice.eveningHour)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .manuscriptList()
            .navigationTitle("Remind me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        if let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day) {
                            organiser.setReminder(item, at: max(date, Date().addingTimeInterval(60)))
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// Routines: checklists that start fresh on the days they are due.
@MainActor struct RoutinesEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var organiser = Organiser.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(organiser.state.routines) { routine in
                        NavigationLink {
                            RoutineDetail(routineID: routine.id)
                        } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(routine.name)
                                    Text(daysText(routine) + " · " + routine.time.rawValue)
                                        .manuscriptNote(.caption)
                                }
                            } icon: { Image(systemName: routine.time.symbol) }
                            .frame(minHeight: ReleaseAppearance.touchTarget)
                        }
                    }
                    .onDelete { offsets in organiser.change { $0.routines.remove(atOffsets: offsets) } }
                } footer: {
                    Text("A routine shows on Now on the days it is due, and starts fresh each day.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                Section {
                    Button("New routine", systemImage: "plus") {
                        organiser.change { $0.routines.append(Routine(name: "Routine", items: [])) }
                    }
                    if organiser.state.routines.isEmpty {
                        Button("Add a morning and a closing-down routine", systemImage: "sparkles") {
                            organiser.change { $0.routines.append(contentsOf: Routine.starters) }
                        }
                    }
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .navigationTitle("Routines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
        }
    }

    private func daysText(_ routine: Routine) -> String {
        if routine.days.isEmpty || routine.days.count == 7 { return "Every day" }
        let symbols = Calendar.current.shortWeekdaySymbols
        return routine.days.sorted().compactMap { symbols.indices.contains($0 - 1) ? symbols[$0 - 1] : nil }.joined(separator: " ")
    }
}

@MainActor struct RoutineDetail: View {
    @ObservedObject var organiser = Organiser.shared
    let routineID: UUID
    @State private var draft = ""

    private var routine: Routine? { organiser.state.routines.first { $0.id == routineID } }

    var body: some View {
        Form {
            if let routine {
                ManuscriptSection("Name") {
                    TextField("Name", text: Binding(get: { routine.name }, set: { value in edit { $0.name = String(value.prefix(60)) } }))
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                }
                ManuscriptSection("When") {
                    Picker("Part of the day", selection: Binding(get: { routine.time }, set: { value in edit { $0.time = value } })) {
                        ForEach(RoutineTime.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    weekdayChips(routine)
                }
                ManuscriptSection("Checklist") {
                    ForEach(routine.items) { item in Text(item.text).frame(minHeight: ReleaseAppearance.touchTarget, alignment: .leading) }
                        .onDelete { offsets in edit { $0.items.remove(atOffsets: offsets) } }
                        .onMove { from, to in edit { $0.items.move(fromOffsets: from, toOffset: to) } }
                    HStack {
                        TextField("Write an item", text: $draft).onSubmit(add).frame(minHeight: ReleaseAppearance.touchTarget)
                        Button("Add", action: add).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .manuscriptList()
        .navigationTitle(routine?.name ?? "Routine")
        .toolbar { EditButton() }
        .onDisappear(perform: add)
    }

    private func weekdayChips(_ routine: Routine) -> some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return HStack(spacing: ReleaseAppearance.Spacing.small) {
            ForEach(1...7, id: \.self) { day in
                let on = routine.days.isEmpty || routine.days.contains(day)
                Button {
                    edit { value in
                        var days = value.days.isEmpty ? Set(1...7) : value.days
                        if days.contains(day) { days.remove(day) } else { days.insert(day) }
                        value.days = days.count == 7 ? [] : days
                    }
                } label: {
                    Text(symbols.indices.contains(day - 1) ? symbols[day - 1] : "\(day)")
                        .manuscriptText(.subheadline).fontWeight(.semibold)
                        .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                        .background(on ? ReleaseAppearance.selection : ReleaseAppearance.tile, in: Circle())
                        .foregroundStyle(on ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        edit { $0.items.append(RoutineItem(text: String(text.prefix(120)))) }
        draft = ""
    }

    private func edit(_ body: (inout Routine) -> Void) {
        organiser.change { state in
            guard let i = state.routines.firstIndex(where: { $0.id == routineID }) else { return }
            body(&state.routines[i])
        }
    }
}
