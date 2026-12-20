import SwiftUI

/// What the Page card needs to know about the template a page was made from.
struct PageCardTemplate: Equatable {
    var name: String
    var collection: String
    var fields: [String]
    /// The choices of fields picked from a list.
    var choices: [String: [String]] = [:]
    /// Fields that take a longer text.
    var longFields: Set<String> = []
    /// Pages of this notebook made from it, the current one included.
    var pagesMade: Int
}

/// The right-hand card for the page being worked on (E7): its template, fields, the values filled in
/// automatically, tags, index settings and the pages that link to it. Edits are saved when a field is
/// left or submitted, so each one is a single undo step rather than one per keystroke.
@MainActor struct PageCardView: View {
    let page: DomainPage
    /// The open notebook, so backlinks from it show no notebook name.
    let notebookID: UUID
    let pageNumber: Int
    let pageCount: Int
    /// nil when the page was not made from a template, or that template is no longer saved.
    let template: PageCardTemplate?
    let backlinks: [KnowledgePage]
    let backlinksLoading: Bool
    let indexCount: Int?
    let bookTitle: String?
    let bookOpen: Bool
    /// Applies a change to the page with this id, as one undo step.
    let edit: (UUID, (inout DomainPage) -> Void) -> Void
    let updateFromTemplate: () -> Void
    let saveAsTemplate: () -> Void
    let editIndex: () -> Void
    let openPage: (PageAddress) -> Void
    let openConnections: () -> Void
    let toggleBook: () -> Void
    let close: () -> Void
    /// #themes written by hand on the page, read from its recognized handwriting (KAN-114).
    var handwrittenThemes: [String] = []
    /// Opens a theme's page, listing everything with that theme.
    var openTheme: ((String) -> Void)? = nil

    /// Filled in when the page is made, read only here.
    static let automaticKeys = ["Date", "Weekday", "Moon"]

    @State private var name = ""
    @State private var values: [String: String] = [:]
    @State private var newField = ""
    @State private var newTag = ""
    @State private var confirmingUpdate = false
    @FocusState private var focused: String?

    private var fieldKeys: [String] {
        var keys = template?.fields ?? []
        let stored = (page.properties ?? [:]).keys
            .filter { key in !Self.automaticKeys.contains(key) && !keys.contains(where: { $0.caseInsensitiveCompare(key) == .orderedSame }) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        keys += stored
        for key in values.keys where !keys.contains(key) { keys.append(key) }
        return keys
    }

    private var automatic: [(key: String, value: String)] {
        Self.automaticKeys.compactMap { key in page.properties?[key].map { (key: key, value: $0) } }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    templateSection
                    fieldsSection
                    if !automatic.isEmpty { automaticSection }
                    tagsSection
                    if let bookTitle { bookSection(bookTitle) }
                    if page.indexQuery != nil { indexSection }
                    backlinksSection
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear { load(page) }
        .onChange(of: page.id) { old, _ in
            save(pageID: old)
            load(page)
        }
        .onChange(of: page.properties) { _, _ in if focused == nil { load(page) } }
        .onChange(of: page.name) { _, _ in if focused != "name" { name = page.name } }
        .onChange(of: focused) { old, _ in if old != nil { save(pageID: page.id) } }
        .onDisappear { save(pageID: page.id) }
        .confirmationDialog("Update pages made from this template?", isPresented: $confirmingUpdate, titleVisibility: .visible) {
            let count = template?.pagesMade ?? 0
            Button("Update \(count) page\(count == 1 ? "" : "s")") { updateFromTemplate() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Paper, text box places and styles, and parts added to the template follow it. Writing, drawing and field values stay. Undo puts the pages back.")
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Page \(pageNumber) of \(pageCount)")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                TextField("Page name", text: $name)
                    .font(.title3.weight(.semibold))
                    .focused($focused, equals: "name")
                    .submitLabel(.done)
                    .onSubmit { focused = nil }
            }
            Button(action: close) {
                Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close page card")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var templateSection: some View {
        section("Template", symbol: "doc.on.doc") {
            if let template {
                VStack(alignment: .leading, spacing: 8) {
                    Text(template.name).font(.body.weight(.medium))
                    Text(template.collection + (template.pagesMade > 1 ? " · \(template.pagesMade) pages here" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Update from template", systemImage: "arrow.triangle.2.circlepath") { confirmingUpdate = true }
                        Spacer(minLength: 0)
                    }
                    .font(.callout)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(page.templateID == nil ? "Not made from a template." : "Made from a template that is no longer saved.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Save as template…", systemImage: "doc.badge.plus", action: saveAsTemplate).font(.callout)
                }
            }
        }
    }

    private var fieldsSection: some View {
        section("Fields", symbol: "list.bullet.rectangle") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(fieldKeys, id: \.self) { key in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(key).font(.caption).foregroundStyle(.secondary)
                        if let choices = template?.choices[key] {
                            ChoiceFieldMenu(name: key,
                                            choices: TemplateFieldChoices.list(TemplateField(kind: .choice, choices: choices), keeping: values[key]),
                                            value: Binding(get: { values[key] ?? "" }, set: { values[key] = $0 }),
                                            changed: { save(pageID: page.id) })
                        } else {
                        TextField(key, text: Binding(get: { values[key] ?? "" }, set: { values[key] = $0 }), axis: .vertical)
                            .lineLimit(template?.longFields.contains(key) == true ? 3...12 : 1...6)
                            .focused($focused, equals: "field." + key)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                        }
                    }
                }
                HStack {
                    TextField("New field", text: $newField)
                        .focused($focused, equals: "newField")
                        .onSubmit(addField)
                    Button("Add", action: addField).disabled(!canAddField)
                }
                .font(.callout)
            }
        }
    }

    private var automaticSection: some View {
        section("Filled in automatically", symbol: "moon.stars") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(automatic, id: \.key) { item in
                    HStack {
                        Text(item.key).foregroundStyle(.secondary)
                        Spacer()
                        if item.key == "Moon" { Image(systemName: Self.moonSymbol(item.value)).foregroundStyle(.secondary) }
                        Text(item.value)
                    }
                    .font(.callout)
                }
            }
        }
    }

    private var tagsSection: some View {
        section("Tags", symbol: "number") {
            VStack(alignment: .leading, spacing: 8) {
                let tags = page.tags ?? []
                if !tags.isEmpty {
                    PageCardFlow(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            Button { removeTag(tag) } label: {
                                HStack(spacing: 4) {
                                    Text("#" + tag)
                                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                                }
                                .font(.callout)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(ReleaseAppearance.tile, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove tag \(tag)")
                        }
                    }
                }
                let written = handwrittenThemes.filter { !Themes.contains(tags, $0) }
                if !written.isEmpty {
                    PageCardFlow(spacing: 6) {
                        ForEach(written, id: \.self) { theme in
                            Button { openTheme?(theme) } label: {
                                Label("#" + theme, systemImage: "pencil.and.scribble")
                                    .font(.callout)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .overlay(Capsule().strokeBorder(ReleaseAppearance.border))
                            }
                            .buttonStyle(.plain)
                            .disabled(openTheme == nil)
                            .accessibilityLabel("Theme \(theme), written on the page")
                        }
                    }
                    Text("Written on the page. Erase the #word to remove it.").font(.caption).foregroundStyle(.secondary)
                }
                TextField("Add tags, separated by commas", text: $newTag)
                    .font(.callout)
                    .focused($focused, equals: "tag")
                    .submitLabel(.done)
                    .onSubmit(addTags)
            }
        }
    }

    private func bookSection(_ title: String) -> some View {
        section("Book", symbol: "book") {
            HStack {
                Text(title).font(.callout).lineLimit(2)
                Spacer()
                Button(bookOpen ? "Close" : "Read", action: toggleBook).font(.callout)
            }
        }
    }

    private var indexSection: some View {
        section("Index page", symbol: "list.number") {
            HStack {
                Text(indexCount.map { "Lists \($0) page\($0 == 1 ? "" : "s")" } ?? "Lists matching pages")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Edit…", action: editIndex).font(.callout)
            }
        }
    }

    private var backlinksSection: some View {
        section(backlinks.isEmpty ? "Backlinks" : "Linked from \(backlinks.count) page\(backlinks.count == 1 ? "" : "s")",
                symbol: "link") {
            VStack(alignment: .leading, spacing: 6) {
                if backlinks.isEmpty {
                    Text(backlinksLoading ? "Looking through notebooks…" : "No pages link here yet.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(backlinks.prefix(30)) { link in
                    Button { openPage(link.address) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.uturn.backward").font(.caption).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(link.title.isEmpty ? "Untitled page" : link.title).lineLimit(1)
                                if link.address.notebookID != notebookID { Text(link.notebook).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                            }
                            Spacer(minLength: 0)
                        }
                        .font(.callout)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button("Links and backlinks…", systemImage: "point.3.connected.trianglepath.dotted", action: openConnections)
                    .font(.callout)
            }
        }
    }

    private func section<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Editing

    private func load(_ page: DomainPage) {
        name = page.name
        var next: [String: String] = [:]
        for (key, value) in page.properties ?? [:] where !Self.automaticKeys.contains(key) { next[key] = value }
        values = next
    }

    /// Writes the name and field drafts to the page they were typed on, if anything changed.
    private func save(pageID: UUID) {
        let typedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let drafts = values
        edit(pageID) { page in
            if !typedName.isEmpty, typedName != page.name { page.name = String(typedName.prefix(200)) }
            var properties = page.properties ?? [:]
            for (key, value) in drafts {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                properties[key] = trimmed.isEmpty ? nil : String(trimmed.prefix(PageProperties.maxValueLength))
            }
            let result = properties.isEmpty ? nil : properties
            if PageProperties.valid(result) { page.properties = result }
        }
    }

    private var canAddField: Bool {
        let key = newField.trimmingCharacters(in: .whitespaces)
        return TemplatePlaceholders.validName(key) && !TemplatePlaceholders.isBuiltIn(key)
            && !fieldKeys.contains(where: { $0.caseInsensitiveCompare(key) == .orderedSame })
            && fieldKeys.count < PageProperties.maxCount
    }

    private func addField() {
        guard canAddField else { return }
        let key = newField.trimmingCharacters(in: .whitespaces)
        values[key] = ""
        newField = ""
        focused = "field." + key
    }

    private func addTags() {
        let added = KnowledgeGraph.tags(newTag)
        newTag = ""
        guard !added.isEmpty else { return }
        edit(page.id) { page in
            var tags = page.tags ?? []
            for tag in added where !tags.contains(tag) { tags.append(tag) }
            page.tags = KnowledgeGraph.tags(tags.joined(separator: ","))
        }
    }

    private func removeTag(_ tag: String) {
        edit(page.id) { page in
            let rest = (page.tags ?? []).filter { $0 != tag }
            page.tags = rest.isEmpty ? nil : rest
        }
    }

    static func moonSymbol(_ phase: String) -> String {
        switch phase {
        case "New moon": return "moonphase.new.moon"
        case "Waxing crescent": return "moonphase.waxing.crescent"
        case "First quarter": return "moonphase.first.quarter"
        case "Waxing gibbous": return "moonphase.waxing.gibbous"
        case "Full moon": return "moonphase.full.moon"
        case "Waning gibbous": return "moonphase.waning.gibbous"
        case "Last quarter": return "moonphase.last.quarter"
        case "Waning crescent": return "moonphase.waning.crescent"
        default: return "moon"
        }
    }
}

/// Lays chips out in rows, wrapping when a row is full.
struct PageCardFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}
