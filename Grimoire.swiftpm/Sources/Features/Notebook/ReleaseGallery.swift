import SwiftUI
import UIKit

@MainActor struct ReleaseGallery:View {
    @ObservedObject var model:WorkspaceModel
    /// Where you stopped in each notebook (E19), shown on its Continue card.
    @ObservedObject var organiser = Organiser.shared
    let folders:[String:String]
    let onFolder:(UUID,String)->Void
    let onOpen:(UUID)->Void
    let onNew: () -> Void
    let onImport:()->Void
    let onSettings:()->Void
    let onRecover:(UUID)->Void
    let onClose:()->Void
    var onDuplicate: (UUID) -> Void = { _ in }
    var onBackup: (() -> Void)? = nil
    /// Opens a notebook in a window of its own; nil where the iPad shows one window.
    var onNewWindow: ((UUID) -> Void)? = nil
    /// New notebook, labelled with a space.
    var onNewIn: ((LibrarySpace) -> Void)? = nil
    /// A labelled notebook on a starter page, or a book to read.
    var onQuickStart: ((LibrarySpace) -> Void)? = nil
    /// Opens a passage found by searching inside books: the reading notebook if there is one,
    /// the book, and where in it.
    var onBookHit: ((UUID?, BookLink) -> Void)? = nil
    var onStudy: ((UUID) -> Void)? = nil
    /// Opens a theme's page, or every theme for nil (KAN-115).
    var onTheme: ((String?) -> Void)? = nil
    /// Set when the Library is drawn inside the shell (KAN-129): the shell's space (nil for All).
    /// The shell's sidebar then picks the space and closes the Library, so this one hides both.
    var embeddedSpace: LibrarySpace?? = nil
    private var embedded: Bool { embeddedSpace != nil }
    @State private var bookResults: [LibraryBookResult] = []
    @State private var searchedBooks: [ReflowBook]?
    private struct PassageSearch: Equatable {
        let query: String
        let books: Set<UUID>?
    }

    private var passageSearch: PassageSearch {
        guard let currentSpace else { return PassageSearch(query: query, books: nil) }
        let membership = spaces
        let ids = entries.compactMap { membership[$0.id] == currentSpace ? $0.bookID : nil }
        return PassageSearch(query: query, books: Set(ids))
    }
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    private var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    private var spaces: [UUID: LibrarySpace] { LibrarySpace.decode(spaceData, in: spaceList) }
    /// The space the Library is showing, if any.
    private var currentSpace: LibrarySpace? {
        filter.hasPrefix("Space: ") ? spaceList.space(String(filter.dropFirst(7))) : nil
    }
    @AppStorage(BackupReminder.storageKey) private var lastBackup = 0.0
    @AppStorage("grimoire.gallery.favorites") private var favoriteStorage=""
    @AppStorage("grimoire.gallery.grid") private var grid=true
    @State private var query=""
    @State private var foldersVisible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filter="All notebooks"
    @State private var sort="Recent"
    @AppStorage(NotebookJacket.storageKey) private var coverData = "{}"
    @AppStorage("grimoire.gallery.density") private var density = ShelfDensity.standard
    @State private var designing: GalleryEntry?
    @State private var collapsedFolders:Set<String>=[]
    @State private var covers: [String: String] = [:]
    private var recentIDs:[String]{UserDefaults.standard.stringArray(forKey:"grimoire.gallery.recentIDs") ?? []}
    private var tags:[String]{Array(Set(entries.flatMap(\.tags))).sorted()}
    @discardableResult
    private func setCover(_ style: String, id: UUID) -> Bool {
        do {
            coverData = try NotebookJacket.replacing(id, with: style, in: coverData)
            return true
        } catch {
            if designing == nil {
                toast = GrimoireToast(text: "Couldn’t save the cover. Existing covers are unchanged.",
                                      symbol: "exclamationmark.triangle")
            }
            return false
        }
    }
    @State private var entries:[GalleryEntry]=[]
    @Environment(\.dynamicTypeSize) private var typeSize
    private var showCovers: Bool { grid && !typeSize.isAccessibilitySize }
    @State private var toast: GrimoireToast? = nil
    @State private var showingReadingStats = false

    /// Whether the two-week backup nudge is showing (E17: the footer appears only then).
    private var backupDue: Bool {
        onBackup != nil && BackupReminder.isDue(last: BackupReminder.date(stored: lastBackup), now: Date())
    }

    /// A quiet nudge to back up, shown only when the last backup is two weeks old or missing.
    private var libraryFooter: some View {
        let last = BackupReminder.date(stored: lastBackup)
        return HStack(spacing: ReleaseAppearance.Spacing.panel) {
            Label(BackupReminder.text(last: last, now: Date()), systemImage: "exclamationmark.circle")
                .lineLimit(1)
            Spacer(minLength: 8)
            if let onBackup {
                Button("Back up now", action: onBackup)
                    .grimoireSecondaryButton()
            }
        }
        .manuscriptNote()
        .padding(.horizontal, ReleaseAppearance.Spacing.section).padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.chrome)
        .accessibilityElement(children: .contain)
    }

    /// Moves to Recently Deleted at once and offers Undo, rather than asking first.
    private func trash(_ entry: GalleryEntry) {
        let id = entry.id
        model.trashNotebook(id)
        guard !model.books.contains(id) else { return }
        Haptics.tap()
        toast = GrimoireToast(text: "“" + entry.title + "” moved to Recently Deleted", symbol: "trash",
                              actionTitle: "Undo", action: { model.restoreTrashedNotebook(id) })
    }
    @State private var deletedTitles: [UUID: String] = [:]
    @State private var assigning:UUID?
    @State private var folderDraft=""
    @State private var renaming: UUID?
    @State private var nameDraft = ""
    var favorites:Set<String>{Set(favoriteStorage.split(separator:",").map(String.init))}
    var folderNames:[String]{InterfaceLibrary.folderTree(Array(folders.values))}
    /// Whether a notebook belongs under a sidebar filter, ignoring the search text.
    func includes(_ entry: GalleryEntry, in name: String) -> Bool {
        let folder = folders[entry.id.uuidString] ?? ""
        switch name {
        case "All notebooks": return true
        case "Pinned": return favorites.contains(entry.id.uuidString)
        case "Open notebooks": return model.tabs.ids.contains(entry.id)
        case "Unfiled": return folder.isEmpty
        case "Recent": return recentIDs.contains(entry.id.uuidString)
        default:
            if name.hasPrefix("Space: ") { return spaces[entry.id]?.key == String(name.dropFirst(7)) }
            if name.hasPrefix("Tag: ") { return entry.tags.contains(String(name.dropFirst(5))) }
            if name.hasPrefix("Folder: ") { return InterfaceLibrary.contains(folder: String(name.dropFirst(8)), path: folder) }
            return false
        }
    }
    private func filterCount(_ name: String) -> Int {
        name == "Recently Deleted" ? deletedTitles.count : entries.filter { includes($0, in: name) }.count
    }
    var filtered:[GalleryEntry]{
        let matches=entries.filter{entry in
            let folder=folders[entry.id.uuidString] ?? ""
            let included=includes(entry, in: filter)
            return included && (query.isEmpty || entry.title.localizedCaseInsensitiveContains(query) || folder.localizedCaseInsensitiveContains(query) || entry.tags.contains(where:{$0.localizedCaseInsensitiveContains(query)}))
        }
        return matches.sorted{a,b in if sort=="Recent" {let x=recentIDs.firstIndex(of:a.id.uuidString) ?? Int.max;let y=recentIDs.firstIndex(of:b.id.uuidString) ?? Int.max;if x != y{return x<y}};if sort=="Pages" && a.count != b.count{return a.count>b.count};return a.title.localizedStandardCompare(b.title) == .orderedAscending}
    }
    var body:some View {
        GeometryReader{proxy in
            let wide = proxy.size.width >= 680
            VStack(spacing:0){
                libraryToolbar(wide: wide)
                Divider().overlay(ReleaseAppearance.border)
                HStack(spacing:0){
                    if wide && foldersVisible { sidebar.frame(width: 220); Divider().overlay(ReleaseAppearance.border) }
                    VStack(alignment:.leading,spacing:ReleaseAppearance.Spacing.inset){
                        if !wide {Picker("Library filter",selection:$filter){filterChoices}.pickerStyle(.menu)}
                        if filter == "Recently Deleted" {
                            libraryHeader
                            deletedNotebooks.task(id: model.books) {
                                do { deletedTitles = try NotebookTrash(notebooks: model.root).titles() }
                                catch { model.status = error.localizedDescription }
                            }
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.inset) {
                                    libraryHeader
                                    if query.isEmpty && (filter == "All notebooks" || currentSpace != nil) {
                                        libraryHome
                                    }
                                    if query.isEmpty && filter == "All notebooks", let onTheme {
                                        ThemeGraphCard(model: model, onTheme: onTheme)
                                    }
                                    if !bookResults.isEmpty && onBookHit != nil { bookSearchResults }
                                    notebookResults
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, ReleaseAppearance.Spacing.section)
                            }
                        }
                    }
                    .padding(.horizontal, wide ? ReleaseAppearance.Spacing.section : ReleaseAppearance.Spacing.inset).padding(.top, ReleaseAppearance.Spacing.section)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(ReleaseAppearance.shelf)
                }
                if backupDue {
                    Divider().overlay(ReleaseAppearance.border)
                    libraryFooter
                }
            }.background(ReleaseAppearance.panel)
        }
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
        .grimoireToast($toast)
        .onChange(of: coverData, initial: true) { _, data in
            covers = (try? JSONDecoder().decode([String: String].self, from: Data(data.utf8))) ?? [:]
        }
        .sheet(item: $designing) { entry in
            let style = covers[entry.id.uuidString] ?? Self.defaultCover(entry.id)
            NotebookCoverDesigner(title: entry.title, initial: NotebookJacket(style: style) ?? NotebookJacket()) {
                setCover($0.style, id: entry.id)
            }
        }
        .onAppear { organiser.attach(notebooks: model.root); followShellSpace() }
        .onChange(of: embeddedSpace) { _, _ in followShellSpace() }
        .task(id: model.books.map(\.uuidString) + [filter]) { await reload() }
        .task(id: passageSearch) { await searchBooks() }.alert("Move to folder",isPresented:Binding(get:{assigning != nil},set:{if !$0{assigning=nil}})){
            TextField("Folder path (e.g. Studies/Botany)",text:$folderDraft)
            Button("Move"){if let id=assigning{onFolder(id,folderDraft)};assigning=nil}
            Button("Cancel",role:.cancel){assigning=nil}
        }
        .alert("Rename notebook", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Notebook name", text: $nameDraft)
            Button("Rename") {
                if let id = renaming { model.renameNotebook(id, to: nameDraft); Task { await reload() } }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }
    private var filterTitle: String {
        filterLabel(filter).replacingOccurrences(of: "Tag: ", with: "")
    }

    /// The shelf's name with Reading stats beside it, or below it where there is no room.
    private var libraryHeader: some View {
        Group {
            if filter == "Recently Deleted" {
                shelfTitle
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: ReleaseAppearance.Spacing.inset) {
                        shelfTitle
                        Spacer(minLength: 0)
                        readingStatsButton
                    }
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                        shelfTitle
                        readingStatsButton
                    }
                }
            }
        }
        .sheet(isPresented: $showingReadingStats) { ReadingStatsView(log: ReadingLog(notebooks: model.root)) }
    }

    private var readingStatsButton: some View {
        Button("Reading stats", systemImage: "chart.bar") { showingReadingStats = true }.grimoireSecondaryButton()
    }

    /// The shelf's name, how many notebooks it holds and today's moon, in one quiet line.
    private var shelfTitle: some View {
        let count = filter == "Recently Deleted" ? matchingDeleted.count : filtered.count
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text(filterTitle).manuscriptText(.display)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Text(Self.notebookCount(count))
                Text("·").accessibilityHidden(true)
                todayMoon
            }
            .manuscriptNote(.subheadline)
        }
    }

    private var queryField: some View {
        HStack(spacing: ReleaseAppearance.Spacing.control) {
            Image(systemName: "magnifyingglass").foregroundStyle(ReleaseAppearance.inkMuted).accessibilityHidden(true)
            TextField("Search notebooks", text: $query).textFieldStyle(.plain)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                }.grimoireTip("Clear search")
            }
        }
        .frame(minHeight: ReleaseAppearance.touchTarget).padding(.horizontal, ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    /// Covers or a list, and the order, each showing its current choice.
    private var viewMenu: some View {
        Menu {
            Picker("View", selection: $grid) {
                Label("Covers", systemImage: "square.grid.2x2").tag(true)
                Label("List", systemImage: "list.bullet").tag(false)
            }
            if showCovers {
                Menu("Cover size") {
                    Picker("Cover size", selection: $density) {
                        ForEach(ShelfDensity.allCases, id: \.self) { size in
                            Text(size.rawValue).tag(size)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            Picker("Sort by", selection: $sort) {
                Text("Recently opened").tag("Recent")
                Text("Name").tag("Name")
                Text("Page count").tag("Pages")
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
        }
        .grimoireTip("View and sort", detail: "Choose cover size, list view or sort order.")
    }

    /// Everything that adds to the Library in one place (E17): a blank notebook, the
    /// one-tap starts for each space, and Import.
    private func newMenu(expanded: Bool) -> some View {
        // Only the original spaces have a one-tap start.
        let shown = (currentSpace.map { [$0] } ?? LibrarySpace.original).filter(LibrarySpace.original.contains)
        return Menu {
            Button("Blank notebook", systemImage: "book.closed") { newNotebook() }
            if let onQuickStart, !shown.isEmpty {
                Section("Start from") {
                    ForEach(shown) { space in
                        Button(Self.quickStartTitle(space), systemImage: spaceList.symbol(space)) { onQuickStart(space) }
                    }
                }
            }
            Section {
                Button("Import…", systemImage: "square.and.arrow.down", action: onImport)
            }
        } label: {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Image(systemName: "plus")
                if expanded { Text("New") }
            }
            .manuscriptText(.headline)
            .foregroundStyle(ReleaseAppearance.onPrimary)
            .padding(.horizontal, expanded ? ReleaseAppearance.Spacing.inset : 0).frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
            .background(ReleaseAppearance.primaryFill, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }
        .grimoireTip("New", detail: "A blank notebook, a daily log, a book to read, a moon journal, or Import.")
        .padding(.leading, ReleaseAppearance.Spacing.small)
    }

    /// One light bar (E17): folders, search, view, Settings, New, and back to the notebook.
    private func libraryToolbar(wide: Bool) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            if wide {
                Button { withAnimation(.calm(.snappy(duration: 0.25), reduceMotion: reduceMotion)) { foldersVisible.toggle() } } label: {
                    Image(systemName: "sidebar.left").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                }.grimoireTip(foldersVisible ? "Hide folders" : "Show folders")
            }
            queryField.foregroundStyle(ReleaseAppearance.ink).frame(maxWidth: 400)
            Spacer(minLength: 8)
            viewMenu
            Button(action: onSettings) {
                Image(systemName: "gearshape").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget).contentShape(Rectangle())
            }.grimoireTip("Settings")
            newMenu(expanded: wide)
            if !embedded {
                Button(action: onClose) {
                    Image(systemName: "xmark").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                }.grimoireTip("Return to notebook")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(ReleaseAppearance.accent)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.chrome)
    }

    private var childFolders: [String] {
        guard query.isEmpty else { return [] }
        let parent: String
        if filter == "All notebooks" { parent = "" }
        else if filter.hasPrefix("Folder: ") { parent = String(filter.dropFirst(8)) }
        else { return [] }
        return folderNames.filter { path in
            path.split(separator: "/").dropLast().joined(separator: "/") == parent
        }
    }

    private var folderShelf: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 154), spacing: 12)], spacing: 10) {
            ForEach(childFolders, id: \.self) { path in
                Button { filter = "Folder: " + path } label: {
                    HStack(spacing: ReleaseAppearance.Spacing.panel) {
                        Image(systemName: "folder.fill").font(.grimoireSymbol(.title2))
                            .foregroundStyle(ReleaseAppearance.accent)
                        Text(path.split(separator: "/").last.map(String.init) ?? path)
                            .manuscriptText(.subheadline).fontWeight(.medium).lineLimit(2)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.grimoireSymbol(.caption2)).foregroundStyle(ReleaseAppearance.inkMuted)
                    }.padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(maxWidth: .infinity, minHeight: 50)
                        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var notebookResults: some View {
        let entries = filtered
        if entries.isEmpty {
            ManuscriptEmptyState(query.isEmpty ? "No notebooks" : "No matching notebooks", symbol: "books.vertical",
                                 note: query.isEmpty
                     ? (filter == "All notebooks" ? "Start a notebook for handwriting, calligraphy or drawing." : "No notebooks here yet.")
                     : "Try another title, folder or tag.") {
                if !query.isEmpty { Button("Clear search") { query = "" } }
                else { Button("New notebook", systemImage: "plus") { onNew() }.grimoirePrimaryButton() }
            }
        } else {
            Group {
                if !childFolders.isEmpty { folderShelf.padding(.bottom, ReleaseAppearance.Spacing.panel) }
                if showCovers {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: density.minimum, maximum: density.minimum + 64), spacing: 24, alignment: .top)], spacing: 26) {
                        ForEach(entries) { entry in card(entry) }
                    }
                } else {
                    LazyVStack(spacing: ReleaseAppearance.Spacing.control) {
                        ForEach(entries) { entry in card(entry) }
                    }
                }
            }
        }
    }

    private var matchingDeleted: [UUID] {
        deletedTitles.keys.filter { id in
            query.isEmpty || (deletedTitles[id] ?? "").localizedCaseInsensitiveContains(query)
        }.sorted { (deletedTitles[$0] ?? "").localizedStandardCompare(deletedTitles[$1] ?? "") == .orderedAscending }
    }

    @ViewBuilder private var deletedNotebooks: some View {
        if matchingDeleted.isEmpty {
            ManuscriptEmptyState(query.isEmpty ? "No deleted notebooks" : "No matching notebooks", symbol: "trash")
        } else {
            List(matchingDeleted, id: \.self) { id in
                HStack {
                    Label(deletedTitles[id] ?? id.uuidString, systemImage: "book.closed")
                    Spacer()
                    Button("Restore") { model.restoreTrashedNotebook(id) }.grimoireSecondaryButton()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }
    }

    /// The filter that shows the shell's space.
    private var embeddedFilter: String {
        (embeddedSpace ?? nil).map { "Space: " + $0.key } ?? "All notebooks"
    }

    private func followShellSpace() {
        if embedded { filter = embeddedFilter }
    }

    private var filterNames: [String] {
        var names: [String] = ["All notebooks"]
        names += spaceList.spaces.map { "Space: " + $0.key }
        names += ["Pinned", "Recent", "Open notebooks", "Unfiled", "Recently Deleted"]
        names += folderNames.map { "Folder: " + $0 }
        names += tags.map { "Tag: " + $0 }
        return names
    }
    /// What a filter is called: a space by its current name, a folder by its path.
    private func filterLabel(_ name: String) -> String {
        guard name.hasPrefix("Space: ") else { return name.replacingOccurrences(of: "Folder: ", with: "") }
        let key = String(name.dropFirst(7))
        return spaceList.space(key).map(spaceList.name) ?? key
    }
    @ViewBuilder var filterChoices: some View {
        ForEach(filterNames, id: \.self) { name in Text(filterLabel(name)).tag(name) }
    }
    var sidebar:some View {ScrollView{VStack(alignment:.leading,spacing:ReleaseAppearance.Spacing.small){
        if !embedded {
            filterRow("All notebooks","books.vertical")
            sidebarHeading("Spaces").padding(.top, ReleaseAppearance.Spacing.panel)
            ForEach(spaceList.spaces) { space in filterRow("Space: " + space.key, spaceList.symbol(space)) }
        } else {
            filterRow(embeddedFilter, currentSpace.map(spaceList.symbol) ?? "books.vertical")
        }
        sidebarHeading("Collections").padding(.top, ReleaseAppearance.Spacing.panel)
        filterRow("Pinned","pin");filterRow("Recent","clock");filterRow("Open notebooks","rectangle.stack");filterRow("Unfiled","tray");filterRow("Recently Deleted","trash")
        if !folderNames.isEmpty { sidebarHeading("Folders").padding(.top, ReleaseAppearance.Spacing.panel) }
        ForEach(folderNames.filter{path in !collapsedFolders.contains(where:{path.hasPrefix($0+"/")})},id:\.self){path in
            HStack(spacing:ReleaseAppearance.Spacing.small){if folderNames.contains(where:{$0.hasPrefix(path+"/")}) {Button{if !collapsedFolders.insert(path).inserted{collapsedFolders.remove(path)}}label:{Image(systemName:collapsedFolders.contains(path) ? "chevron.right":"chevron.down").font(.grimoireSymbol(.caption2))}.buttonStyle(.plain).grimoireTip(collapsedFolders.contains(path) ? "Expand folder" : "Collapse folder")};Button{filter="Folder: "+path}label:{Label(path.split(separator:"/").last.map(String.init) ?? path,systemImage:"folder").lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).padding(ReleaseAppearance.Spacing.control).background(filter=="Folder: "+path ? ReleaseAppearance.selection : Color.clear,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))}.buttonStyle(.plain)}.padding(.leading,CGFloat(max(0,path.split(separator:"/").count-1))*12)
        }
        if !tags.isEmpty {sidebarHeading("Tags").padding(.top, ReleaseAppearance.Spacing.panel);ForEach(tags,id:\.self){filterRow("Tag: "+$0,"tag")}}
    }.padding(ReleaseAppearance.Spacing.panel)}.background(ReleaseAppearance.chrome)}
    private func sidebarHeading(_ title: String) -> some View {
        Text(title).rubricHeading()
            .padding(.horizontal, ReleaseAppearance.Spacing.panel).accessibilityAddTraits(.isHeader)
    }
    func filterRow(_ name:String,_ icon:String)->some View{
        let selected = filter == name
        let count = filterCount(name)
        return Button{filter=name}label:{
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Image(systemName: icon).frame(width: 22)
                    .foregroundStyle(selected ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                Text(filterLabel(name).replacingOccurrences(of:"Tag: ",with:"")).lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)").manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
                }
            }
            .manuscriptText(.subheadline).fontWeight(selected ? .semibold : .regular)
            .padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(minHeight: ReleaseAppearance.touchTarget)
            .background(selected ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(filterLabel(name).replacingOccurrences(of:"Tag: ",with:"Tag "))
        .accessibilityValue(count == 1 ? "1 notebook" : "\(count) notebooks")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    private func card(_ entry: GalleryEntry) -> some View {
        Group {
            if showCovers {
                // A cover and its name, nothing else (E17): the name opens the notebook's menu,
                // and touching and holding the cover shows the same menu.
                VStack(spacing: ReleaseAppearance.Spacing.small) {
                    Button { onOpen(entry.id) } label: { cover(entry) }
                        .buttonStyle(.plain).accessibilityLabel(entry.title)
                        .contextMenu { notebookMenuItems(entry) }
                    RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                        .fill(LinearGradient(colors: [ReleaseAppearance.border, ReleaseAppearance.tile,
                                                      ReleaseAppearance.border], startPoint: .top, endPoint: .bottom))
                        .frame(height: 6)
                        .shadow(color: .black.opacity(0.12), radius: 3, y: 3)
                        .accessibilityHidden(true)
                    notebookActions(entry, showsTitle: true)
                    notebookDetails(entry, centered: true)
                }
            } else {
                HStack(spacing: ReleaseAppearance.Spacing.inset) {
                    Button { onOpen(entry.id) } label: {
                        HStack(spacing: ReleaseAppearance.Spacing.inset) {
                            cover(entry)
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(entry.title).manuscriptText(.headline).lineLimit(1)
                                notebookDetails(entry, centered: false)
                            }
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { notebookMenuItems(entry) }
                    notebookActions(entry, showsTitle: false)
                }
                .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
                .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            }
        }
    }

    /// Pages, the space and, for a book, how far through it: one quiet line under the name.
    private func notebookDetails(_ entry: GalleryEntry, centered: Bool) -> some View {
        var parts: [String] = [entry.count == 1 ? "1 page" : "\(entry.count) pages"]
        if let space = spaces[entry.id] { parts.append(spaceList.name(space)) }
        return VStack(alignment: centered ? .center : .leading, spacing: 4) {
            Text(parts.joined(separator: " · ")).manuscriptNote(.caption).lineLimit(1)
            if let progress = entry.progress { readingProgress(progress, lastRead: entry.lastRead) }
        }
        .frame(maxWidth: centered ? .infinity : nil, alignment: centered ? .center : .leading)
    }

    /// How far through the book, as a thin bar and a percentage (E12).
    private func readingProgress(_ fraction: Double, lastRead: Date?) -> some View {
        // When the book was last opened (E13), as "2 days ago".
        let when = lastRead.map { " · " + $0.formatted(.relative(presentation: .named)) } ?? ""
        return HStack(spacing: ReleaseAppearance.Spacing.control) {
            ProgressView(value: min(1, max(0, fraction)))
                .tint(ReleaseAppearance.accent)
                .frame(maxWidth: 70)
            Text(BookProgress.label(fraction) + when).manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BookProgress.label(fraction) + (lastRead.map { ", last read " + $0.formatted(.relative(presentation: .named)) } ?? ""))
    }

    /// The notebook's menu. Under a cover it is the name with a small chevron, as in other
    /// notebook apps; in the list it is the ⋯ button at the end of the row.
    private func notebookActions(_ entry: GalleryEntry, showsTitle: Bool) -> some View {
        Menu { notebookMenuItems(entry) } label: {
            if showsTitle {
                HStack(spacing: ReleaseAppearance.Spacing.small) {
                    Text(entry.title).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .foregroundStyle(ReleaseAppearance.ink)
                    Image(systemName: "chevron.down").font(.grimoireSymbol(.caption2, weight: .bold))
                        .foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .padding(.horizontal, ReleaseAppearance.Spacing.control)
                .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
            } else {
                Image(systemName: "ellipsis").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(entry.title))
        .grimoireTip("Notebook actions")
    }

    @ViewBuilder private func notebookMenuItems(_ entry: GalleryEntry) -> some View {
        let favorite = favorites.contains(entry.id.uuidString)
        Button("Open", systemImage: "book") { onOpen(entry.id) }
        if let onNewWindow {
            Button("Open in new window", systemImage: "rectangle.split.2x1") { onNewWindow(entry.id) }
        }
        Section {
            Button(favorite ? "Unpin" : "Pin",
                   systemImage: favorite ? "pin.slash" : "pin") { toggleFavorite(entry.id) }
            Button("Rename", systemImage: "pencil") {
                nameDraft = entry.title; renaming = entry.id
            }
            Button("Duplicate", systemImage: "plus.square.on.square") { onDuplicate(entry.id) }
        }
        Section {
            Picker(selection: Binding(get: { spaces[entry.id] }, set: { space in
                model.assignSpace(entry.id, to: space)
            })) {
                Text("None").tag(LibrarySpace?.none)
                ForEach(spaceList.spaces) { space in
                    Label(spaceList.name(space), systemImage: spaceList.symbol(space)).tag(Optional(space))
                }
            } label: { Label("Space", systemImage: "square.stack") }
            .pickerStyle(.menu)
            Button("Move to folder", systemImage: "folder") {
                folderDraft = folders[entry.id.uuidString] ?? ""; assigning = entry.id
            }
            if !entry.hasCustomCover {
                Button("Design cover", systemImage: "paintpalette") { designing = entry }
                Menu("Cover") {
                    ForEach(["First page", "Lavender", "Forest", "Midnight", "Parchment"], id: \.self) { style in
                        Button(style) { setCover(style, id: entry.id) }
                    }
                }
            }
        }
        Section {
            Button("Recover a separate copy", systemImage: "clock.arrow.circlepath") { onRecover(entry.id) }
            Button("Move to Recently Deleted", systemImage: "trash", role: .destructive) { trash(entry) }
        }
    }

    private func cover(_ entry: GalleryEntry) -> some View {
        let favorite = favorites.contains(entry.id.uuidString)
        let style = covers[entry.id.uuidString] ?? Self.defaultCover(entry.id)
        let design = entry.hasCustomCover ? nil : NotebookJacket.designed(style)
        return ZStack(alignment: .leading) {
            ReleaseAppearance.paper
            if let jacket = design {
                NotebookJacketView(design: jacket, title: entry.title)
            } else if !entry.hasCustomCover, style != "First page" {
                legacyCover(style, title: entry.title)
            } else {
                ReleaseNotebookCover(model: model, id: entry.id, fillsCover: entry.hasCustomCover)
            }
            // Only the image and classic covers need the additional spine.
            if design == nil {
                LinearGradient(colors: [.black.opacity(0.22), .white.opacity(0.10), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: showCovers ? 14 : 4)
            }
        }
        .aspectRatio(showCovers ? 0.75 : nil, contentMode: .fit)
        .frame(width: showCovers ? nil : 42, height: showCovers ? nil : 56)
        .frame(maxWidth: showCovers ? .infinity : nil)
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(Color.black.opacity(0.08))) // content color
        .overlay(alignment: .topTrailing) {
            if favorite && showCovers {
                Image(systemName: "pin.fill").font(.grimoireSymbol(.caption2, weight: .bold))
                    .foregroundStyle(Color.white) // content color
                    .padding(ReleaseAppearance.Spacing.control)
                    .background(Color.black.opacity(0.28), in: Circle()) // content color
                    .padding(ReleaseAppearance.Spacing.control)
            }
        }
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
        .shadow(color: .black.opacity(0.10), radius: 10, y: 6)
        .accessibilityHidden(true)
    }

    private func legacyCover(_ style: String, title: String) -> some View {
        let color = Self.clothColor(style)
        return ZStack {
            color
            // A soft cloth sheen, lighter at the top.
            LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.12)],
                           startPoint: .top, endPoint: .bottom)
            if showCovers {
                VStack {
                    Spacer(minLength: 0)
                    // A paper title plate, as on a bound notebook.
                    Text(title)
                        .manuscriptText(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .foregroundStyle(Color(red: 0.20, green: 0.15, blue: 0.22)) // content color
                        .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
                        .frame(maxWidth: .infinity)
                        .background(ReleaseAppearance.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(color.opacity(0.5), lineWidth: 1).padding(ReleaseAppearance.Spacing.small))
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                }
                .padding(.leading, ReleaseAppearance.Spacing.section).padding(.trailing, ReleaseAppearance.Spacing.inset)
            } else {
                Image(systemName: "book.closed").foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    static func clothColor(_ style: String) -> Color {
        (NotebookJacket.Shade(rawValue: style) ?? .lavender).color
    }

    /// The cover style chosen in the Library for a notebook, or its own default cloth.
    static func coverStyle(_ id: UUID) -> String {
        let stored = UserDefaults.standard.string(forKey: NotebookJacket.storageKey) ?? "{}"
        let covers = (try? JSONDecoder().decode([String: String].self, from: Data(stored.utf8))) ?? [:]
        return covers[id.uuidString] ?? defaultCover(id)
    }

    /// Notebooks without a chosen cover get a cloth color from their ID, so each keeps its own.
    static func defaultCover(_ id: UUID) -> String {
        let styles = ["Lavender", "Forest", "Midnight", "Parchment"]
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        return styles[bytes.reduce(0) { ($0 + Int($1)) % styles.count }]
    }
    // MARK: Library home (E7)

    /// A new notebook joins the space being shown.
    private func newNotebook() {
        if let space = currentSpace, let onNewIn { onNewIn(space) } else { onNew() }
    }

    /// Today's moon, as a Grimoire page made now would record it.
    private var todayMoon: some View {
        let now = Date()
        let phase = MoonPhase.name(at: now)
        let lit = Int((MoonPhase.illumination(at: now) * 100).rounded())
        return Label("\(phase), \(lit)% lit", systemImage: PageCardView.moonSymbol(phase))
            .labelStyle(GiltIconLabelStyle())
            .lineLimit(1)
            .accessibilityLabel("Moon today: \(phase), \(lit) percent lit")
    }

    private var continuing: [GalleryEntry] {
        LibrarySpace.continuing(recent: recentIDs, available: entries.map(\.id), spaces: spaces, in: currentSpace)
            .compactMap { id in entries.first { $0.id == id } }
    }

    /// Where you left off, above the shelf; nothing else (E17: the space chips live in the
    /// sidebar and the one-tap starts in New).
    @ViewBuilder private var libraryHome: some View {
        let recent = continuing
        if let latest = recent.first {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                sectionHeading("Continue")
                featuredSession(latest)
                if recent.count > 1 {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                            secondarySessions(Array(recent.dropFirst()))
                        }
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.panel) {
                                secondarySessions(Array(recent.dropFirst()))
                            }
                            .padding(.vertical, ReleaseAppearance.Spacing.small)
                        }
                    }
                }
                sectionHeading("Notebooks").padding(.top, ReleaseAppearance.Spacing.panel)
            }
        }
    }

    @ViewBuilder private func secondarySessions(_ recent: [GalleryEntry]) -> some View {
        ForEach(recent) { entry in
            VStack(alignment: .leading, spacing: 0) {
                continueCard(entry)
                if entry.bookID != nil, entry.source?.available != false, let onStudy {
                    Button { onStudy(entry.id) } label: {
                        Label("Book and notes", systemImage: "rectangle.split.2x1")
                            .manuscriptText(.subheadline).fontWeight(.medium)
                            .frame(minHeight: ReleaseAppearance.touchTarget).padding(.horizontal, ReleaseAppearance.Spacing.panel)
                    }
                    .foregroundStyle(ReleaseAppearance.accent)
                    .accessibilityLabel("Open book and notes for " + entry.title)
                }
            }
        }
    }

    private func sessionCover(_ entry: GalleryEntry) -> some View {
        let style = covers[entry.id.uuidString] ?? Self.defaultCover(entry.id)
        return ZStack {
            ReleaseAppearance.paper
            if !entry.hasCustomCover, let jacket = NotebookJacket.designed(style) {
                NotebookJacketView(design: jacket, title: entry.title)
            } else if !entry.hasCustomCover, style != "First page" {
                legacyCover(style, title: entry.title)
            } else {
                ReleaseNotebookCover(model: model, id: entry.id, fillsCover: entry.hasCustomCover)
            }
        }
        .frame(width: 72, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .accessibilityHidden(true)
    }

    private func featuredSession(_ entry: GalleryEntry) -> some View {
        let study = entry.bookID != nil && onStudy != nil && entry.source?.available != false
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if study, let onStudy { onStudy(entry.id) } else { onOpen(entry.id) }
            } label: {
                HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.inset) {
                    if !typeSize.isAccessibilitySize { sessionCover(entry) }
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                        Label(study ? "Resume study" : "Continue writing",
                              systemImage: study ? "rectangle.split.2x1" : "pencil.line")
                            .manuscriptText(.subheadline).fontWeight(.medium).foregroundStyle(ReleaseAppearance.accent)
                        Text(study ? (entry.source?.title ?? entry.title) : entry.title)
                            .manuscriptText(.title2)
                            .fixedSize(horizontal: false, vertical: true)
                        if study, entry.source?.title != nil {
                            Text(entry.title).manuscriptNote(.subheadline)
                        }
                        if study, let chapter = entry.source?.chapter {
                            Text(chapter).manuscriptNote(.subheadline).lineLimit(2)
                        }
                        if let number = entry.pageNumber {
                            Text("Notebook page \(number) of \(entry.count)").manuscriptNote(.caption)
                        }
                        if let progress = entry.progress { readingProgress(progress, lastRead: entry.lastRead) }
                        if let note = stopNote(entry) {
                            Label(note, systemImage: "bookmark").manuscriptText(.subheadline).lineLimit(3)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.grimoireSymbol(.subheadline, weight: .semibold))
                        .foregroundStyle(ReleaseAppearance.inkMuted).accessibilityHidden(true)
                }
                .padding(ReleaseAppearance.Spacing.inset)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library.resume")
            .accessibilityElement(children: .combine)
            .accessibilityHint(study ? "Opens the book and notebook at your saved places." : "Opens your saved notebook.")
            if study {
                Divider().overlay(ReleaseAppearance.border).padding(.horizontal, ReleaseAppearance.Spacing.inset)
                Button { onOpen(entry.id) } label: {
                    Label("Open notebook only", systemImage: "book.closed")
                        .manuscriptText(.subheadline).frame(minHeight: ReleaseAppearance.touchTarget).padding(.horizontal, ReleaseAppearance.Spacing.inset)
                }.buttonStyle(.plain)
            } else if entry.bookID != nil && entry.source?.available == false {
                Text("Book unavailable. You can open the notebook separately. Restore the original book from a backup to resume reading.")
                    .manuscriptNote(.subheadline).padding(ReleaseAppearance.Spacing.inset)
            }
        }
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
            .strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).rubricHeading().accessibilityAddTraits(.isHeader)
    }

    /// The line written on leaving the notebook (E19), if any.
    private func stopNote(_ entry: GalleryEntry) -> String? {
        organiser.state.stopNotes[entry.id.uuidString]?.text
    }

    /// What VoiceOver reads for a Continue card.
    private func continueLabel(_ entry: GalleryEntry) -> String {
        var label = entry.bookID != nil ? "Open notebook " : "Continue writing in "
        label += entry.title
        if let progress = entry.progress {
            let read: String = BookProgress.label(progress)
            label += ", " + read
        }
        if let note = stopNote(entry) {
            label += ". Last time: " + note
        }
        return label
    }

    private func continueCard(_ entry: GalleryEntry) -> some View {
        let space = spaces[entry.id]
        return Button { onOpen(entry.id) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: space.map(spaceList.symbol) ?? "book.closed")
                    .font(.grimoireSymbol(.title3)).foregroundStyle(ReleaseAppearance.accent)
                    .frame(width: 40, height: 48)
                    .background(ReleaseAppearance.selection, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(entry.bookID != nil ? "Open notebook" : "Continue writing").manuscriptText(.caption)
                        .foregroundStyle(ReleaseAppearance.inkMuted)
                    Text(entry.title).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(1)
                    if let progress = entry.progress {
                        readingProgress(progress, lastRead: entry.lastRead)
                    } else {
                        Text(entry.count == 1 ? "1 page" : "\(entry.count) pages")
                            .manuscriptNote(.caption)
                    }
                    if let note = stopNote(entry) {
                        Label(note, systemImage: "bookmark")
                            .manuscriptNote(.caption).lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
            }
            .padding(ReleaseAppearance.Spacing.panel)
            .frame(width: typeSize.isAccessibilitySize ? nil : 260)
            .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border.opacity(0.6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(continueLabel(entry))
        .accessibilityAddTraits(.isButton)
    }

    static func quickStartTitle(_ space: LibrarySpace) -> String {
        switch space {
        case .work: return "Daily log"
        case .reading: return "Read a book"
        default: return "Moon journal"
        }
    }

    /// Passages from inside the books (E10), a few per book, for searches of three letters or more.
    private func searchBooks() async {
        let allowed = passageSearch.books
        bookResults = []
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3, onBookHit != nil else { bookResults = []; searchedBooks = nil; return }
        do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
        let library = BookLibrary(notebooks: model.root)
        let known = searchedBooks
        let (books, results) = await Task.detached(priority: .userInitiated) { () -> ([ReflowBook], [LibraryBookResult]) in
            let books = known ?? library.ids().compactMap { library.load($0) }
            let candidates = books.filter { allowed?.contains($0.id) ?? true }
            return (books, BookSearch.library(candidates, for: text))
        }.value
        guard !Task.isCancelled else { return }
        searchedBooks = books
        bookResults = results
    }

    private var bookSearchResults: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Label("In books", systemImage: "text.book.closed").manuscriptText(.headline)
            LazyVStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                ForEach(bookResults) { result in
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                        Text(result.title).font(.manuscript(.headline))
                            + Text(result.total > result.hits.count ? "  · \(result.total) places" : "")
                                .font(.manuscript(.caption)).foregroundColor(ReleaseAppearance.inkMuted)
                        ForEach(result.hits) { hit in
                            Button {
                                let membership = spaces
                                let notebook = entries.first {
                                    $0.bookID == result.bookID && (currentSpace == nil || membership[$0.id] == currentSpace)
                                }?.id
                                onBookHit?(notebook, BookLink(bookID: result.bookID, start: hit.start, end: hit.end))
                            } label: {
                                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                    (Text("…" + hit.before) + Text(hit.match).bold() + Text(hit.after + "…"))
                                        .manuscriptText(.callout).lineLimit(2)
                                        .foregroundStyle(ReleaseAppearance.ink)
                                    Text(hit.chapterTitle).manuscriptNote(.caption).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(ReleaseAppearance.Spacing.control)
                                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
    }

    static func notebookCount(_ count: Int) -> String { count == 1 ? "1 notebook" : "\(count) notebooks" }
    func toggleFavorite(_ id:UUID){var set=favorites;if !set.insert(id.uuidString).inserted{set.remove(id.uuidString)};favoriteStorage=set.sorted().joined(separator:",")}
    /// Reads each notebook's title, page count and tags off the main thread, from the
    /// package summary rather than every page's artwork. Open notebooks use memory.
    func reload() async {
        let ids = model.books
        let open = Dictionary(ids.compactMap { id in model.openDocument(id).map { (id, NotebookSummary($0)) } },
                              uniquingKeysWith: { first, _ in first })
        let packages = ids.filter { open[$0] == nil }.map { ($0, model.package($0)) }
        let read = await Task.detached(priority: .userInitiated) { () -> [UUID: NotebookSummary] in
            var result: [UUID: NotebookSummary] = [:]
            for (id, package) in packages { result[id] = try? package.summary() }
            return result
        }.value
        guard !Task.isCancelled, ids == model.books else { return }
        // A notebook restored from a backup or export brings its space with it.
        var stored: [UUID: String] = [:]
        for id in ids { if let space = (open[id] ?? read[id])?.space { stored[id] = space } }
        let adopted = LibrarySpace.adopting(spaceData, from: stored, in: spaceList)
        if adopted != spaceData { spaceData = adopted }
        let books = BookLibrary(notebooks: model.root)
        let bookIDs = ids.compactMap { (open[$0] ?? read[$0])?.bookID }
        let featured = LibrarySpace.continuing(recent: recentIDs, available: ids, spaces: spaces, in: currentSpace).first
        let featuredBook = (filter == "All notebooks" || currentSpace != nil)
            ? featured.flatMap { (open[$0] ?? read[$0])?.bookID } : nil
        let reading = await Task.detached(priority: .utility) { () -> [UUID: GalleryReading] in
            var result: [UUID: GalleryReading] = [:]
            for id in Set(bookIDs) {
                guard !Task.isCancelled else { return result }
                let state = books.state(id)
                let exists = FileManager.default.fileExists(atPath: books.directory(id).appendingPathComponent("book.json").path)
                let book = id == featuredBook ? books.load(id) : nil
                let source = book.map { StudyResumeSummary(book: $0, state: state) }
                result[id] = GalleryReading(progress: state.progress, lastRead: state.lastRead,
                    title: source?.title, chapter: source?.chapter, available: id == featuredBook ? book != nil : exists)
            }
            return result
        }.value
        guard !Task.isCancelled, ids == model.books else { return }
        entries = ids.map { id in
            let summary = open[id] ?? read[id]
            return GalleryEntry(id: id, title: summary?.title ?? model.title(id), count: summary?.pageCount ?? 0,
                                tags: summary?.tags ?? [], hasCustomCover: summary?.hasCustomCover ?? false,
                                bookID: summary?.bookID, progress: summary?.bookID.flatMap { reading[$0]?.progress },
                                lastRead: summary?.bookID.flatMap { reading[$0]?.lastRead },
                                source: summary?.bookID.flatMap { reading[$0] }, pageNumber: summary?.selectedPageNumber)
        }
    }
}
struct GalleryEntry:Identifiable {let id:UUID;let title:String;let count:Int;let tags:[String];let hasCustomCover:Bool;var bookID:UUID? = nil
    /// How far through its book the reader is (E12), for a reading notebook.
    var progress: Double? = nil
    /// When its book was last read (E13).
    var lastRead: Date? = nil
    var source: GalleryReading? = nil
    var pageNumber: Int? = nil
}

/// How far through a book and when it was last read, for the Library's cards.
struct GalleryReading {
    var progress: Double?
    var lastRead: Date?
    var title: String? = nil
    var chapter: String? = nil
    var available = true
}

@MainActor struct ReleaseNotebookCover:View {
    @ObservedObject var model:WorkspaceModel
    let id:UUID
    let fillsCover: Bool
    @State private var image:UIImage?
    var body:some View {
        Group {
            if let image {
                GeometryReader { geometry in
                    Image(uiImage: image).resizable()
                        .aspectRatio(contentMode: fillsCover ? .fill : .fit)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }.clipped()
            }
            else {Image(systemName:"book.closed").font(.grimoireSymbol(.largeTitle)).foregroundStyle(ReleaseAppearance.accent).frame(maxWidth:.infinity,maxHeight:.infinity)}
        }.task(id:id){
            if let doc = model.openDocument(id) {
                if let data = doc.coverImage, let cover = UIImage(data: data) {
                    image = cover
                } else if let page = doc.pages.first {
                    image = PageThumbnailCache.image(page, maxDimension: 200)
                }
                return
            }
            // Closed notebooks: read only the cover or the first page, off the main thread.
            let package = model.package(id)
            let stored = await Task.detached(priority: .utility) { () -> (Data?, DomainPage?) in
                let cover: Data? = try? package.coverImage()
                if cover != nil { return (cover, nil) }
                let first: DomainPage? = try? package.firstPage()
                return (nil, first)
            }.value
            guard !Task.isCancelled else { return }
            if let data = stored.0, let cover = UIImage(data: data) {
                image = cover
            } else if let page = stored.1 {
                image = PageThumbnailCache.image(page, maxDimension: 200)
            }
        }.onDisappear{image=nil}
    }
}
