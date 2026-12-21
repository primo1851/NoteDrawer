import SwiftUI

/// Chooses what an index page lists: a template, conditions on properties, columns, order and groups.
@MainActor struct PageIndexQuerySheet: View {
    @Environment(\.dismiss) private var dismiss
    let document: DomainDocument
    let templates: [PageTemplate]
    /// The index page being edited, so it is not listed in its own preview.
    let indexPageID: UUID?
    let save: (PageIndexQuery) -> Void
    @State private var query: PageIndexQuery
    @State private var newColumn = ""

    init(document: DomainDocument, templates: [PageTemplate], query: PageIndexQuery?, indexPageID: UUID?, save: @escaping (PageIndexQuery) -> Void) {
        self.document = document
        self.templates = templates
        self.indexPageID = indexPageID
        self.save = save
        _query = State(initialValue: query ?? PageIndexQuery(title: "Index"))
    }

    /// Templates used in this notebook first, then the rest of the library.
    private var templateChoices: [PageTemplate] {
        let used = Set(document.pages.compactMap(\.templateID))
        return templates.filter { used.contains($0.id) } + templates.filter { !used.contains($0.id) }
    }
    private var keys: [String] {
        var all = PageIndex.suggestedKeys(document, templateID: query.templateID)
        for key in query.columns + query.conditions.map(\.key) where !all.contains(key) && TemplatePlaceholders.validName(key) { all.append(key) }
        return all
    }
    private var matching: [PageIndexRow] { PageIndex.rows(document, query, excluding: indexPageID) }
    private var canSave: Bool { query.valid && (query.templateID != nil || !query.conditions.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $query.title)
                    Picker("Pages made from", selection: $query.templateID) {
                        Text("Any template").tag(UUID?.none)
                        ForEach(templateChoices) { Text($0.name).tag(Optional($0.id)) }
                    }
                } footer: {
                    Text("An index lists pages of this notebook. Its list is written on the page as text and refreshed each time you open it; write and draw around it freely.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Where") {
                    ForEach($query.conditions) { $condition in
                        HStack(spacing: ReleaseAppearance.Spacing.control) {
                            Menu {
                                ForEach(keys, id: \.self) { key in Button(key) { condition.key = key } }
                            } label: {
                                Text(condition.key.isEmpty ? "Property" : condition.key).frame(minWidth: 90, alignment: .leading)
                            }
                            Picker("Match", selection: $condition.match) {
                                Text("is").tag(PageIndexQuery.Condition.Match.equals)
                                Text("contains").tag(PageIndexQuery.Condition.Match.contains)
                                Text("is filled in").tag(PageIndexQuery.Condition.Match.present)
                                if !Correspondences.current.isEmpty {
                                    Text("is in table").tag(PageIndexQuery.Condition.Match.inTable)
                                }
                            }.labelsHidden().fixedSize()
                            if condition.match == .inTable {
                                Picker("Table", selection: $condition.value) {
                                    Text("Choose a table").tag("")
                                    ForEach(Correspondences.current) { Text($0.name).tag($0.id.uuidString) }
                                }.labelsHidden()
                            } else if condition.match != .present {
                                TextField("Value", text: $condition.value)
                            }
                        }
                    }
                    .onDelete { query.conditions.remove(atOffsets: $0) }
                    if query.conditions.count < PageIndexQuery.maxConditions {
                        Menu {
                            ForEach(keys, id: \.self) { key in
                                Button(key) { query.conditions.append(PageIndexQuery.Condition(key: key, match: .equals)) }
                            }
                        } label: { Label("Add condition", systemImage: "plus") }
                            .disabled(keys.isEmpty)
                    }
                }
                Section {
                    ForEach(keys, id: \.self) { key in
                        Toggle(key, isOn: Binding(get: { query.columns.contains(key) }, set: { on in
                            if on { if query.columns.count < PageIndexQuery.maxColumns { query.columns.append(key) } }
                            else { query.columns.removeAll { $0 == key } }
                        }))
                    }
                    HStack {
                        TextField("Another property", text: $newColumn)
                        Button("Add") {
                            let key = newColumn.trimmingCharacters(in: .whitespaces)
                            guard TemplatePlaceholders.validName(key), !query.columns.contains(key), query.columns.count < PageIndexQuery.maxColumns else { return }
                            query.columns.append(key); newColumn = ""
                        }.disabled(!TemplatePlaceholders.validName(newColumn.trimmingCharacters(in: .whitespaces)))
                    }
                    ForEach(query.columns.filter { !keys.contains($0) }, id: \.self) { column in
                        Toggle(column, isOn: Binding(get: { true }, set: { if !$0 { query.columns.removeAll { $0 == column } } }))
                    }
                    if !Correspondences.current.isEmpty && !keys.isEmpty {
                        Menu {
                            ForEach(keys, id: \.self) { key in
                                Menu(key) {
                                    ForEach(Correspondences.current) { table in
                                        Section(table.name) {
                                            ForEach(table.columns, id: \.self) { column in
                                                Button(column) {
                                                    let name = PageIndexQuery.tableColumn(key, column)
                                                    if !query.columns.contains(name), query.columns.count < PageIndexQuery.maxColumns { query.columns.append(name) }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } label: { Label("Add a column from a table", systemImage: "tablecells") }
                    }
                } header: {
                    Text("Show").rubricHeading()
                } footer: {
                    Text("Each page is listed by its name, followed by these properties in the order you switch them on. A column from a table, such as Herb › Planet, shows that column of the entry the page's field names.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Order") {
                    Picker("Sort by", selection: $query.sortBy) {
                        Text("Notebook order").tag(String?.none)
                        ForEach(keys, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    if query.sortBy != nil { Toggle("Descending", isOn: $query.descending) }
                    Picker("Group by", selection: $query.groupBy) {
                        Text("No groups").tag(String?.none)
                        ForEach(keys, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                }
                ManuscriptSection("Preview") {
                    let rows = matching
                    if !canSave {
                        Text("Choose a template or add a condition.").foregroundStyle(ReleaseAppearance.inkMuted)
                    } else if rows.isEmpty {
                        Text("No pages match yet. The index fills in as you add pages.").foregroundStyle(ReleaseAppearance.inkMuted)
                    } else {
                        ForEach(rows.prefix(8), id: \.pageID) { row in
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(row.name).manuscriptText(.subheadline).fontWeight(.semibold)
                                let details = row.values.filter { !$0.isEmpty }
                                if !details.isEmpty { Text(details.joined(separator: " · ")).manuscriptNote(.caption) }
                            }
                        }
                        if rows.count > 8 { Text("and \(rows.count - 8) more").manuscriptNote(.caption) }
                    }
                }
            }
            .manuscriptList()
            .navigationTitle(indexPageID == nil ? "New index page" : "Index")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(indexPageID == nil ? "Add page" : "Done") {
                        var cleaned = query
                        cleaned.title = cleaned.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        cleaned.conditions.removeAll { $0.key.isEmpty }
                        save(cleaned); dismiss()
                    }.disabled(!canSave)
                }
            }
            .onChange(of: query.templateID) { old, new in
                // Name a new index after its template.
                if query.title == "Index" || templates.contains(where: { $0.id == old && $0.name == query.title }),
                   let template = templates.first(where: { $0.id == new }) { query.title = template.name }
            }
        }
    }
}

/// The pages an index lists, to open one.
@MainActor struct PageIndexListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let query: PageIndexQuery
    let rows: [PageIndexRow]
    let open: (UUID) -> Void
    let edit: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty { Text("No pages match yet.").foregroundStyle(ReleaseAppearance.inkMuted).listRowBackground(ReleaseAppearance.panel) }
                ForEach(Array(rows.enumerated()), id: \.element.pageID) { index, row in
                    if let key = query.groupBy, index == 0 || rows[index - 1].group != row.group {
                        Text((row.group ?? "").isEmpty ? "No \(key)" : row.group!)
                            .rubricHeading().padding(.top, ReleaseAppearance.Spacing.control)
                            .accessibilityAddTraits(.isHeader)
                            .listRowBackground(Color.clear)
                    }
                    Button { open(row.pageID); dismiss() } label: {
                        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                            Text(row.name).manuscriptText(.headline)
                            let details = zip(query.columns, row.values).filter { !$0.1.isEmpty }.map { "\($0.0): \($0.1)" }
                            if !details.isEmpty { Text(details.joined(separator: " · ")).manuscriptNote(.caption) }
                        }.frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle(query.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Edit index") { dismiss(); edit() } }
            }
        }
    }
}

/// Shown on an index page: how many pages it lists, and the way to open or change them.
struct PageIndexBanner: View {
    let count: Int
    let open: () -> Void
    let edit: () -> Void
    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            Image(systemName: "list.bullet.rectangle").foregroundStyle(ReleaseAppearance.accent)
            Text("Index · \(count) page\(count == 1 ? "" : "s")").manuscriptText(.subheadline).fontWeight(.semibold)
            Button("Open a page", action: open).grimoireSecondaryButton()
            Button("Edit", action: edit).grimoireSecondaryButton()
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.chrome, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
        .foregroundStyle(ReleaseAppearance.ink)
        .accessibilityElement(children: .contain)
    }
}
