import SwiftUI
import UIKit

/// Locale text for a template's built-in placeholders.
enum TemplateClock {
    static func context(pageNumber: Int, notebook: String, at date: Date = Date()) -> TemplateContext {
        let day = DateFormatter(); day.dateStyle = .long; day.timeStyle = .none
        let time = DateFormatter(); time.dateStyle = .none; time.timeStyle = .short
        let weekday = DateFormatter(); weekday.setLocalizedDateFormatFromTemplate("EEEE")
        return TemplateContext(date: date, dateText: day.string(from: date), timeText: time.string(from: date),
                               weekdayText: weekday.string(from: date), pageNumber: pageNumber, notebook: notebook)
    }
}

/// Choose a page template, fill in its fields, insert one page.
@MainActor struct PageTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let library: TemplateLibrary
    /// The page the new one follows, for prefilled fields.
    let previous: DomainPage?
    let context: TemplateContext
    let insert: (PageTemplate, [String: String]) -> Void
    /// Pages in this notebook made from a template, and bringing them up to date with it.
    var madeCount: (PageTemplate) -> Int = { _ in 0 }
    var updatePages: (PageTemplate) -> Void = { _ in }
    /// Opens the template's own page to edit in the notebook.
    var edit: ((PageTemplate) -> Void)? = nil
    /// Brings pages made from it up to date in every notebook.
    var updateEverywhere: ((PageTemplate) -> Void)? = nil
    @State private var exporting = false
    @State private var exported = ExportFile(data: Data())
    @State private var exportName = ""
    @State private var templates: [PageTemplate] = []
    @State private var query = ""
    @State private var chosen: PageTemplate?
    @State private var values: [String: String] = [:]
    @State private var renaming: PageTemplate?
    @State private var newName = ""
    @State private var newCollection = ""
    @State private var message = ""

    private var collections: [String] {
        var seen: [String] = []
        for t in shown where !seen.contains(t.collection) { seen.append(t.collection) }
        return seen
    }
    private var shown: [PageTemplate] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return templates.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || $0.collection.localizedCaseInsensitiveContains(q) }
    }
    private var hasStarters: Bool { StarterTemplates.all.allSatisfy { s in templates.contains { $0.id == s.id } } }

    var body: some View {
        NavigationStack {
            Group {
                if let chosen { fieldsForm(chosen) } else { list }
            }
            .manuscriptList()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if chosen != nil { Button("Back") { chosen = nil } } else { Button("Cancel") { dismiss() } }
                }
                if let chosen {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Insert page") { insert(chosen, values); dismiss() }.grimoirePrimaryButton()
                    }
                }
            }
        }
        .onAppear(perform: reload)
        .fileExporter(isPresented: $exporting, document: exported, contentType: .json, defaultFilename: exportName) { result in
            exported = ExportFile(data: Data())
            switch result {
            case .success(let file): message = ExportNaming.exportedMessage(to: file)
            case .failure(let error): message = "The template was not exported. \(error.localizedDescription)"
            }
        }
        .alert("Template", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            TextField("Collection", text: $newCollection)
            Button("Save") { saveRename() }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                TextField("Search templates", text: $query).textFieldStyle(.roundedBorder)
                if templates.isEmpty {
                    ManuscriptEmptyState("No page templates yet", symbol: "doc.on.doc",
                                         note: "Design a page, then choose Save as template in its menu in the Pages panel. Or start from the starter set for work, reading and a book of shadows.")
                }
                ForEach(collections, id: \.self) { collection in
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                        Text(collection).rubricHeading().accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], spacing: 14) {
                            ForEach(shown.filter { $0.collection == collection }) { card($0) }
                        }
                    }
                }
                if !hasStarters {
                    Button("Add starter templates", systemImage: "sparkles") {
                        // Only the starters not there yet, so a restyled one is never replaced.
                        do {
                            for t in StarterTemplates.all where !templates.contains(where: { $0.id == t.id }) { try library.save(t) }
                            reload()
                        }
                        catch { message = "The starter templates could not be saved." }
                    }.grimoireSecondaryButton()
                    Text("Meeting, stand-up, daily log, weekly plan, brain dump, one thing today, habit tracker, book card, chapter notes, quote, spell or ritual, correspondence, divination and moon journal. Only ones you don't have yet are added; restyle them, then save over them.")
                        .manuscriptNote(.caption)
                }
                if !message.isEmpty { Text(message).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.accent) }
            }.padding(ReleaseAppearance.Spacing.inset)
        }.navigationTitle("Page templates")
    }

    private func card(_ template: PageTemplate) -> some View {
        Button {
            values = template.prefill(from: previous)
            chosen = template
            if template.fields.isEmpty { insert(template, [:]); dismiss() }
        } label: {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                TemplateThumbnail(template: template).frame(height: 150)
                Text(template.name).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(1)
                if !template.fields.isEmpty {
                    Text(template.fields.joined(separator: ", ")).manuscriptNote(.caption).lineLimit(2)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(template.name)
        .accessibilityHint(template.fields.isEmpty ? "Inserts a page" : "Asks for " + template.fields.joined(separator: ", "))
        .contextMenu {
            if let edit {
                Button("Edit template", systemImage: "square.and.pencil") { edit(template); dismiss() }
            }
            Button("Rename or move", systemImage: "pencil") {
                newName = template.name; newCollection = template.collection; renaming = template
            }
            let made = madeCount(template)
            if made > 0 {
                Button("Update \(made) page\(made == 1 ? "" : "s") in this notebook", systemImage: "arrow.triangle.2.circlepath") {
                    updatePages(template); dismiss()
                }
            }
            if let updateEverywhere {
                Button("Update pages in every notebook", systemImage: "books.vertical") { updateEverywhere(template); dismiss() }
            }
            Button("Export…", systemImage: "square.and.arrow.up") { export(template) }
            Button("Delete template", systemImage: "trash", role: .destructive) {
                try? library.delete(template.id); reload()
            }
        }
    }

    private func fieldsForm(_ template: PageTemplate) -> some View {
        Form {
            Section {
                ForEach(template.fields, id: \.self) { field in
                    fieldInput(field, template.field(field))
                }
            } header: {
                Text(template.name).rubricHeading()
            } footer: {
                Text("Filled in automatically: date \(context.dateText), \(context.weekdayText), \(MoonPhase.name(at: context.date).lowercased()), page \(context.pageNumber). Values from the page before are offered again; each is saved on the new page and can be searched.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }.navigationTitle("New page")
    }

    @ViewBuilder private func fieldInput(_ name: String, _ type: TemplateField) -> some View {
        let binding = Binding(get: { values[name] ?? "" }, set: { values[name] = $0 })
        switch type.kind {
        case .text:
            TextField(name, text: binding, axis: .vertical).accessibilityLabel(name)
        case .longText:
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(name).manuscriptNote(.caption)
                TextField(name, text: binding, axis: .vertical).lineLimit(4...12).accessibilityLabel(name)
            }
        case .choice:
            HStack {
                Text(name)
                Spacer()
                ChoiceFieldMenu(name: name, choices: TemplateFieldChoices.list(type, keeping: values[name]),
                                value: binding, framed: false)
            }
        }
    }

    private func reload() {
        templates = library.load()
        addNewStarters()
    }

    /// Someone who already uses the starter set gets starters added in later versions (such as
    /// the work and planning ones) without looking for a button. A starter they deleted stays
    /// deleted: every starter offered once is remembered.
    private func addNewStarters() {
        let key = "grimoire.templates.starters.offered"
        let defaults = UserDefaults.standard
        var offered = Set(defaults.stringArray(forKey: key) ?? [])
        let usesStarters = StarterTemplates.all.contains { s in templates.contains { $0.id == s.id } }
        guard usesStarters else { return }
        if offered.isEmpty {
            // First look since this was added: only templates already saved count as offered.
            offered = Set(StarterTemplates.all.filter { s in templates.contains { $0.id == s.id } }.map { $0.id.uuidString })
        }
        var added = false
        for starter in StarterTemplates.all where !offered.contains(starter.id.uuidString) {
            offered.insert(starter.id.uuidString)
            guard !templates.contains(where: { $0.id == starter.id }) else { continue }
            if (try? library.save(starter)) != nil { added = true }
        }
        defaults.set(Array(offered), forKey: key)
        if added { templates = library.load() }
    }

    private func export(_ template: PageTemplate) {
        guard let data = try? TemplateFile.encode(template) else { message = "The template could not be exported."; return }
        exportName = TemplateFile.fileName(for: template)
        exported = ExportFile(data: data)
        exporting = true
    }

    private func saveRename() {
        guard var t = renaming else { return }
        t.name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        t.collection = newCollection.trimmingCharacters(in: .whitespacesAndNewlines)
        do { try library.save(t); reload() } catch { message = "Give the template a name and a collection." }
        renaming = nil
    }
}

/// A choice field's menu (E10): None, the choices, and Other… for a value of one's own.
struct ChoiceFieldMenu: View {
    let name: String
    let choices: [String]
    @Binding var value: String
    var framed = true
    var changed: () -> Void = {}
    @State private var askingOther = false
    @State private var otherDraft = ""

    var body: some View {
        Menu {
            Button("None") { value = ""; changed() }
            ForEach(choices, id: \.self) { choice in
                Button { value = choice; changed() } label: {
                    if choice == value { Label(choice, systemImage: "checkmark") } else { Text(choice) }
                }
            }
            Divider()
            Button("Other…", systemImage: "character.cursor.ibeam") {
                otherDraft = choices.contains(value) ? "" : value
                askingOther = true
            }
        } label: {
            HStack {
                Text(value.isEmpty ? "Choose" : value)
                    .foregroundStyle(value.isEmpty ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
                    .lineLimit(1)
                if framed { Spacer() }
                Image(systemName: "chevron.up.chevron.down").font(.grimoireSymbol(.caption)).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .padding(.horizontal, framed ? ReleaseAppearance.Spacing.panel : 0)
            .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
            .background(framed ? ReleaseAppearance.tile : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }
        .accessibilityLabel(name)
        .accessibilityValue(value.isEmpty ? "None" : value)
        .alert(name, isPresented: $askingOther) {
            TextField("Your own value", text: $otherDraft)
            Button("Cancel", role: .cancel) {}
            Button("Use") {
                let typed = String(otherDraft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(PageProperties.maxValueLength))
                value = typed
                changed()
            }
        } message: { Text("A value that is not in the list. It is saved on this page only.") }
    }
}

enum TemplateFieldChoices {
    /// A choice field's choices, with a value already on the page kept even if no longer listed.
    static func list(_ type: TemplateField, keeping current: String?) -> [String] {
        var list = type.offered(tables: Correspondences.current)
        if let current, !current.isEmpty, !list.contains(current) { list.append(current) }
        return list
    }
}

/// A miniature of the template's page (E8): the page drawn as it will look, with drawings,
/// components and paper, fields showing their names. A quick sketch of its text shows until then.
struct TemplateThumbnail: View {
    let template: PageTemplate
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            let page = template.page
            let scale = min(geometry.size.width / CGFloat(page.width), geometry.size.height / CGFloat(page.height))
            ZStack(alignment: .topLeading) {
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                } else {
                    sketch(page, scale: scale)
                }
            }
            .frame(width: CGFloat(page.width) * scale, height: CGFloat(page.height) * scale)
            .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(ReleaseAppearance.border))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
        .task(id: template) { await render() }
    }

    @MainActor private func render() async {
        let preview = template.preview(context: TemplateClock.context(pageNumber: 1, notebook: template.collection,
                                                                      at: Calendar.current.startOfDay(for: Date())))
        if let hit = PageThumbnailCache.cached(preview, maxDimension: 360, variant: "template") { image = hit; return }
        do {
            // Let the sheet open first, and stay out of the way of writing.
            try await Task.sleep(nanoseconds: 60_000_000)
            while !PencilPreviewActivity.isIdle { try await Task.sleep(nanoseconds: 250_000_000) }
            try Task.checkCancellation()
            image = PageThumbnailCache.image(preview, maxDimension: 360, variant: "template")
        } catch { return }
    }

    private func sketch(_ page: DomainPage, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.white) // content color
            if let data = page.paperBackground, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            }
            ForEach(page.layers.filter { $0.kind == .text && $0.textBox != nil }) { layer in
                let box = layer.textBox!
                let text = layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                Text(text.split(separator: "\n").first.map(String.init)?.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces) ?? "")
                    .font(.grimoireSymbol(size: max(4, CGFloat(box.size) * scale)))
                    .foregroundStyle(.black.opacity(0.75))
                    .lineLimit(1)
                    .frame(width: CGFloat(box.width) * scale, alignment: .leading)
                    .offset(x: CGFloat(box.x) * scale, y: CGFloat(box.y) * scale)
            }
        }
    }
}

/// Save a page as a template, or update the template it came from.
@MainActor struct SaveTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let library: TemplateLibrary
    let page: DomainPage
    /// Called after saving, with whether it replaced the template the page came from.
    var saved: (PageTemplate, Bool) -> Void = { _, _ in }
    @State private var name = ""
    @State private var collection = "Work"
    @State private var replacing: UUID?
    @State private var message = ""
    @State private var existing: [PageTemplate] = []
    @State private var kinds: [String: TemplateField.Kind] = [:]
    @State private var choiceText: [String: String] = [:]
    @State private var choiceTables: [String: UUID] = [:]

    private var collections: [String] {
        var all = StarterTemplates.collections
        for t in existing where !all.contains(t.collection) { all.append(t.collection) }
        return all
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Template name", text: $name)
                    Picker("Collection", selection: $collection) {
                        ForEach(collections, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Or a new collection", text: $collection)
                } footer: {
                    Text("Text written as {{Name}} becomes a field asked for each time; {{date}}, {{time}}, {{weekday}}, {{moon}}, {{page}} and {{notebook}} fill themselves in. Linked components stay linked.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                let fields = PageTemplate(name: "Template", collection: "Template", from: PageTemplate.restoringFields(in: page, from: existing.first { $0.id == page.templateID })).fields
                if !fields.isEmpty {
                    Section {
                        ForEach(fields, id: \.self) { field in
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                                Picker(field, selection: Binding(get: { kinds[field] ?? .text }, set: { kinds[field] = $0 })) {
                                    Text("Line").tag(TemplateField.Kind.text)
                                    Text("Long text").tag(TemplateField.Kind.longText)
                                    Text("Choice").tag(TemplateField.Kind.choice)
                                }
                                if kinds[field] == .choice {
                                    TextField("Choices, separated by commas", text: Binding(get: { choiceText[field] ?? "" }, set: { choiceText[field] = $0 }), axis: .vertical)
                                        .manuscriptText(.callout)
                                    if !Correspondences.current.isEmpty {
                                        Picker("And from a table", selection: Binding(get: { choiceTables[field] }, set: { choiceTables[field] = $0 })) {
                                            Text("No table").tag(UUID?.none)
                                            ForEach(Correspondences.current) { Text($0.name).tag(Optional($0.id)) }
                                        }
                                        .manuscriptText(.callout)
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Fields").rubricHeading()
                    } footer: {
                        Text("A line or a long text is typed each time; a choice is picked from its list, such as Tarot, Runes or Pendulum, or from the entries of a correspondence table.").manuscriptNote()
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
                if let source = existing.first(where: { $0.id == page.templateID }) {
                    Section {
                        Toggle("Replace “\(source.name)”", isOn: Binding(get: { replacing == source.id }, set: { replacing = $0 ? source.id : nil }))
                    } footer: {
                        Text("This page was made from that template. Replacing it changes pages made from now on; you can then bring the pages already made in this notebook up to date.").manuscriptNote()
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
                if !message.isEmpty { Text(message).foregroundStyle(ReleaseAppearance.accent).listRowBackground(ReleaseAppearance.panel) }
            }
            .manuscriptList()
            .navigationTitle("Save as template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            existing = library.load()
            name = page.name
            if let source = existing.first(where: { $0.id == page.templateID }) ?? StarterTemplates.all.first(where: { $0.id == page.templateID }) {
                if existing.contains(where: { $0.id == source.id }) { name = source.name; collection = source.collection; replacing = source.id }
                for field in source.fields where source.field(field).kind != .text {
                    kinds[field] = source.field(field).kind
                    choiceText[field] = (source.field(field).choices ?? []).joined(separator: ", ")
                    choiceTables[field] = source.field(field).table
                }
            }
        }
    }

    private func save() {
        // A page made from a template shows filled-in text; put the fields back.
        let source = PageTemplate.restoringFields(in: page, from: existing.first { $0.id == page.templateID })
        var types: [String: TemplateField] = [:]
        for (field, kind) in kinds where kind != .text {
            if kind == .choice {
                let choices = TemplateField.choices(from: choiceText[field] ?? "")
                let table = choiceTables[field]
                if !choices.isEmpty || table != nil {
                    types[field] = TemplateField(kind: .choice, choices: choices.isEmpty ? nil : choices, table: table)
                }
            } else {
                types[field] = TemplateField(kind: kind)
            }
        }
        let template = PageTemplate(id: replacing ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    collection: collection.trimmingCharacters(in: .whitespacesAndNewlines), from: source, created: Date(),
                                    fieldTypes: types)
        do { try library.save(template); saved(template, replacing != nil); dismiss() }
        catch { message = "The template could not be saved. Give it a name and a collection; a page over 40 MB cannot be a template." }
    }
}

/// A page's field values, editable.
@MainActor struct PagePropertiesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let page: DomainPage
    let save: ([String: String]?) -> Void
    @State private var rows: [(key: String, value: String)] = []
    @State private var newKey = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(rows.indices, id: \.self) { i in
                        HStack {
                            Text(rows[i].key).frame(width: 120, alignment: .leading).foregroundStyle(ReleaseAppearance.inkMuted)
                            TextField(rows[i].key, text: Binding(get: { rows[i].value }, set: { rows[i].value = $0 }), axis: .vertical)
                        }
                    }.onDelete { rows.remove(atOffsets: $0) }
                    HStack {
                        TextField("New property", text: $newKey)
                        Button("Add") {
                            let key = newKey.trimmingCharacters(in: .whitespaces)
                            guard TemplatePlaceholders.validName(key), !rows.contains(where: { $0.key == key }) else { return }
                            rows.append((key: key, value: "")); newKey = ""
                        }.disabled(!TemplatePlaceholders.validName(newKey.trimmingCharacters(in: .whitespaces)))
                    }
                } footer: {
                    Text("Properties such as Book, Chapter or Intent are found by search and carried to the next page made from a template with the same fields.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .navigationTitle("Properties")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        var out: [String: String] = [:]
                        for row in rows where !row.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            out[row.key] = String(row.value.prefix(PageProperties.maxValueLength))
                        }
                        save(out.isEmpty ? nil : out)
                        dismiss()
                    }
                }
            }
        }
        .onAppear { rows = (page.properties ?? [:]).sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.map { (key: $0.key, value: $0.value) } }
    }
}
