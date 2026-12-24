import SwiftUI

/// Correspondence tables (E11): herbs, crystals, planets, colours and one's own tables, with
/// columns, entries linked to pages in any notebook, and CSV to share. Tables belong to every notebook.
struct CorrespondenceTablesView: View {
    @Environment(\.dismiss) private var dismiss
    let library: CorrespondenceLibrary
    /// A table to open straight away, as from a search result (KAN-112).
    var openTable: UUID? = nil
    /// The entry to show in it, marked and scrolled to (KAN-172).
    var openEntry: UUID? = nil
    let currentPage: PageAddress
    let currentPageName: String
    let pageName: (PageAddress) -> String?
    let open: (PageAddress) -> Void
    @State private var tables: [CorrespondenceTable] = []
    @State private var loaded = false
    @State private var path: [UUID] = []
    /// The entry marked in the table on screen.
    @State private var marked: UUID?
    @State private var naming = false
    @State private var draftName = ""
    @State private var problem: String?

    private var missingStarters: [CorrespondenceTable] {
        CorrespondenceStarter.tables.filter { starter in !tables.contains { $0.id == starter.id } }
    }

    /// Entries that link to the page the sheet was opened from.
    private struct Linked: Identifiable {
        var tableID: UUID
        var tableName: String
        var entry: CorrespondenceEntry
        var id: UUID { entry.id }
    }

    private var linkedHere: [Linked] {
        tables.flatMap { table in
            table.entries.filter { $0.pages.contains(currentPage) }.map { Linked(tableID: table.id, tableName: table.name, entry: $0) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                let here = linkedHere
                if !here.isEmpty {
                    ManuscriptSection("Linked to this page") {
                        ForEach(here) { item in
                            Button { marked = item.entry.id; path = [item.tableID] } label: {
                                LabeledContent(item.entry.name, value: item.tableName)
                            }
                        }
                    }
                }
                Section {
                    ForEach(tables) { table in
                        NavigationLink(value: table.id) {
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(table.name).manuscriptText(.headline)
                                Text(summary(table)).manuscriptNote(.caption).lineLimit(1)
                            }
                        }
                    }
                    .onDelete { offsets in tables.remove(atOffsets: offsets); persist() }
                    .onMove { from, to in tables.move(fromOffsets: from, toOffset: to); persist() }
                } footer: {
                    Text("A template's choice field can offer a table's entries, and an index page can list the pages whose field names an entry, with that entry's columns.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                if !missingStarters.isEmpty {
                    Section {
                        Button("Add the starter tables back", systemImage: "arrow.uturn.backward") {
                            tables.append(contentsOf: missingStarters)
                            persist()
                        }
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle("Correspondences")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                CorrespondenceTableDetail(
                    table: binding(id), marked: marked, currentPage: currentPage, currentPageName: currentPageName, pageName: pageName,
                    open: { address in persist(); dismiss(); open(address) },
                    delete: {
                        path.removeAll()
                        tables.removeAll { $0.id == id }
                        persist()
                    })
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { persist(); dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("New table", systemImage: "plus") { draftName = ""; naming = true }
                        .disabled(tables.count >= CorrespondenceLibrary.maxTables)
                }
                ToolbarItem(placement: .secondaryAction) { EditButton() }
            }
            .alert("New table", isPresented: $naming) {
                TextField("Name", text: $draftName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { create() }
            } message: {
                Text("Add its columns once it exists, such as Planet or Element.")
            }
            .alert("Couldn't save the tables", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
        }
        .onAppear {
            guard !loaded else { return }
            tables = library.load()
            loaded = true
            if let openTable, tables.contains(where: { $0.id == openTable }) { marked = openEntry; path = [openTable] }
        }
        // Back at the list of tables, the mark has done its work.
        .onChange(of: path) { _, open in if open.isEmpty { marked = nil } }
        .onDisappear { persist() }
    }

    private func summary(_ table: CorrespondenceTable) -> String {
        let count = "\(table.entries.count) \(table.entries.count == 1 ? "entry" : "entries")"
        return table.columns.isEmpty ? count : count + " · " + table.columns.joined(separator: ", ")
    }

    private func binding(_ id: UUID) -> Binding<CorrespondenceTable> {
        Binding(
            get: { tables.first { $0.id == id } ?? CorrespondenceTable(id: id, name: "", columns: []) },
            set: { updated in
                guard let i = tables.firstIndex(where: { $0.id == id }), tables[i] != updated else { return }
                tables[i] = updated
                persist()
            })
    }

    private func create() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let table = CorrespondenceTable(name: String(name.prefix(60)), columns: [])
        tables.append(table)
        persist()
        path.append(table.id)
    }

    private func persist() {
        guard loaded else { return }
        let kept = tables.filter(\.valid)
        do {
            try library.save(kept)
            Correspondences.current = kept
        } catch {
            problem = error.localizedDescription
        }
    }
}

struct CorrespondenceTableDetail: View {
    @Binding var table: CorrespondenceTable
    /// The entry a search result or a page link opened: scrolled to, marked, and where VoiceOver starts.
    var marked: UUID? = nil
    let currentPage: PageAddress
    let currentPageName: String
    let pageName: (PageAddress) -> String?
    let open: (PageAddress) -> Void
    let delete: () -> Void
    @State private var search = ""
    @State private var editing: CorrespondenceEntry?
    @State private var addingColumn = false
    @State private var renamingColumn: String?
    @State private var columnName = ""
    @State private var renaming = false
    @State private var tableName = ""
    @State private var confirmingDelete = false
    @AccessibilityFocusState private var spoken: UUID?

    private var shown: [CorrespondenceEntry] { table.search(search) }

    var body: some View {
        ScrollViewReader { proxy in
            tableList.task { await show(marked, with: proxy) }
        }
    }

    /// Brings the marked entry to the middle once the list has its rows. One deleted since is
    /// not in the table, which then opens at the top as usual.
    @MainActor private func show(_ entry: UUID?, with proxy: ScrollViewProxy) async {
        guard let entry, table.entries.contains(where: { $0.id == entry }) else { return }
        try? await Task.sleep(for: .milliseconds(100))
        proxy.scrollTo(entry, anchor: .center)
        // After the table has slid in: focus set during a push is lost.
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        spoken = entry
    }

    private var tableList: some View {
        List {
            Section {
                ForEach(table.columns, id: \.self) { column in
                    Text(column)
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { columnName = column; renamingColumn = column }
                            Button("Delete", systemImage: "trash", role: .destructive) { removeColumn(column) }
                        }
                }
                .onDelete { offsets in
                    for column in offsets.map({ table.columns[$0] }) { removeColumn(column) }
                }
                .onMove { from, to in table.columns.move(fromOffsets: from, toOffset: to) }
                Button("Add column", systemImage: "plus") { columnName = ""; addingColumn = true }
                    .disabled(table.columns.count >= CorrespondenceTable.maxColumns)
            } header: {
                Text("Columns").rubricHeading()
            } footer: {
                Text("Touch and hold a column to rename it.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                ForEach(shown) { entry in
                    Button { editing = entry } label: { row(entry) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(entry.id == marked ? .isSelected : [])
                        .accessibilityFocused($spoken, equals: entry.id)
                        .listRowBackground(entry.id == marked ? ReleaseAppearance.selection : ReleaseAppearance.panel)
                }
                .onDelete { offsets in
                    let ids = offsets.map { shown[$0].id }
                    table.entries.removeAll { ids.contains($0.id) }
                }
                if search.isEmpty {
                    Button("Add entry", systemImage: "plus") { editing = CorrespondenceEntry(name: "") }
                        .disabled(table.entries.count >= CorrespondenceTable.maxEntries)
                        .listRowBackground(ReleaseAppearance.panel)
                }
            } header: {
                Text(search.isEmpty ? "\(table.entries.count) \(table.entries.count == 1 ? "entry" : "entries")" : "\(shown.count) found").rubricHeading()
            }
        }
        .manuscriptList()
        .searchable(text: $search, prompt: "Search \(table.name)")
        .navigationTitle(table.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Rename table", systemImage: "pencil") { tableName = table.name; renaming = true }
                    ShareLink(item: table.csv, preview: SharePreview(table.name)) {
                        Label("Share as CSV", systemImage: "square.and.arrow.up")
                    }
                    Divider()
                    Button("Delete table", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Table options")
            }
        }
        .sheet(item: $editing) { entry in
            CorrespondenceEntryEditor(
                entry: entry, columns: table.columns, isNew: !table.entries.contains { $0.id == entry.id },
                currentPage: currentPage, currentPageName: currentPageName, pageName: pageName, open: open,
                save: { upsert($0) })
        }
        .alert("Add column", isPresented: $addingColumn) {
            TextField("Column", text: $columnName)
            Button("Cancel", role: .cancel) {}
            Button("Add") { addColumn() }
        }
        .alert("Rename column", isPresented: Binding(get: { renamingColumn != nil }, set: { if !$0 { renamingColumn = nil } })) {
            TextField("Column", text: $columnName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let old = renamingColumn { renameColumn(old) } }
        }
        .alert("Rename table", isPresented: $renaming) {
            TextField("Name", text: $tableName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = tableName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { table.name = String(name.prefix(60)) }
            }
        }
        .confirmationDialog("Delete \(table.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete table", role: .destructive) { delete() }
        } message: {
            Text("Its entries and their page links go. Pages, templates and index pages that used it stay, without its choices and columns.")
        }
    }

    private func row(_ entry: CorrespondenceEntry) -> some View {
        let details = table.columns.compactMap { entry.value($0) }.filter { !$0.isEmpty }
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(entry.name).manuscriptText(.headline)
                if !details.isEmpty {
                    Text(details.joined(separator: " · ")).manuscriptNote(.caption).lineLimit(2)
                }
            }
            Spacer(minLength: ReleaseAppearance.Spacing.control)
            if !entry.pages.isEmpty {
                Label("\(entry.pages.count)", systemImage: "link").manuscriptNote(.caption)
                    .accessibilityLabel("\(entry.pages.count) linked pages")
            }
        }
        .frame(minHeight: ReleaseAppearance.touchTarget)
        .contentShape(Rectangle())
    }

    private func cleanColumn() -> String? {
        let name = String(columnName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !name.isEmpty else { return nil }
        return name
    }

    private func addColumn() {
        guard let name = cleanColumn(), table.columns.count < CorrespondenceTable.maxColumns,
              !table.columns.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { return }
        table.columns.append(name)
    }

    private func renameColumn(_ old: String) {
        guard let name = cleanColumn(), name != old,
              !table.columns.contains(where: { $0 != old && $0.caseInsensitiveCompare(name) == .orderedSame }),
              let i = table.columns.firstIndex(of: old) else { return }
        var next = table
        next.columns[i] = name
        for e in next.entries.indices {
            if let value = next.entries[e].values.removeValue(forKey: old) { next.entries[e].values[name] = value }
        }
        table = next
    }

    private func removeColumn(_ column: String) {
        var next = table
        next.columns.removeAll { $0 == column }
        for e in next.entries.indices { next.entries[e].values.removeValue(forKey: column) }
        table = next
    }

    private func upsert(_ entry: CorrespondenceEntry) {
        if let i = table.entries.firstIndex(where: { $0.id == entry.id }) {
            table.entries[i] = entry
        } else if table.entries.count < CorrespondenceTable.maxEntries {
            table.entries.append(entry)
        }
    }
}

struct CorrespondenceEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var entry: CorrespondenceEntry
    let columns: [String]
    let isNew: Bool
    let currentPage: PageAddress
    let currentPageName: String
    let pageName: (PageAddress) -> String?
    let open: (PageAddress) -> Void
    let save: (CorrespondenceEntry) -> Void

    private var cleaned: CorrespondenceEntry {
        var next = entry
        next.name = String(next.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        next.values = next.values.filter { item in
            columns.contains(item.key) && !item.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return next
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $entry.name)
                        .manuscriptText(.title2)
                }
                .listRowBackground(ReleaseAppearance.panel)
                if !columns.isEmpty {
                    ManuscriptSection("Correspondences") {
                        ForEach(columns, id: \.self) { column in
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(column).manuscriptNote(.caption)
                                TextField(column, text: value(column), axis: .vertical)
                            }
                        }
                    }
                }
                Section {
                    ForEach(entry.pages) { address in
                        Button {
                            if !cleaned.name.isEmpty { save(cleaned) }
                            dismiss()
                            open(address)
                        } label: {
                            Label(pageName(address) ?? "Unavailable page", systemImage: "doc.text")
                        }
                    }
                    .onDelete { entry.pages.remove(atOffsets: $0) }
                    if !entry.pages.contains(currentPage) {
                        Button("Link to “\(currentPageName)”", systemImage: "link") { entry.pages.append(currentPage) }
                            .disabled(entry.pages.count >= 200)
                    }
                } header: {
                    Text("Pages").rubricHeading()
                } footer: {
                    Text("Linked pages open from here, from any notebook.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .navigationTitle(isNew ? "New entry" : entry.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(cleaned); dismiss() }
                        .disabled(cleaned.name.isEmpty)
                }
            }
        }
    }

    private func value(_ column: String) -> Binding<String> {
        Binding(
            get: { entry.values[column] ?? "" },
            set: { entry.values[column] = $0.isEmpty ? nil : String($0.prefix(CorrespondenceTable.maxValueLength)) })
    }
}
