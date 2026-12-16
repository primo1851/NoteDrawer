import SwiftUI
import UIKit

@MainActor struct ReleaseGallery:View {
    @ObservedObject var model:WorkspaceModel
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
    @State private var bookResults: [LibraryBookResult] = []
    @State private var searchedBooks: [ReflowBook]?
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    private var spaces: [UUID: LibrarySpace] { LibrarySpace.decode(spaceData) }
    /// The space the Library is showing, if any.
    private var currentSpace: LibrarySpace? {
        filter.hasPrefix("Space: ") ? LibrarySpace(rawValue: String(filter.dropFirst(7))) : nil
    }
    @AppStorage(BackupReminder.storageKey) private var lastBackup = 0.0
    @AppStorage("grimoire.gallery.favorites") private var favoriteStorage=""
    @AppStorage("grimoire.gallery.grid") private var grid=true
    @State private var query=""
    @State private var foldersVisible = true
    @State private var filter="All notebooks"
    @State private var sort="Recent"
    @AppStorage("grimoire.gallery.covers") private var coverData="{}"
    @State private var collapsedFolders:Set<String>=[]
    private var covers:[String:String]{(try? JSONDecoder().decode([String:String].self,from:Data(coverData.utf8))) ?? [:]}
    private var recentIDs:[String]{UserDefaults.standard.stringArray(forKey:"grimoire.gallery.recentIDs") ?? []}
    private var tags:[String]{Array(Set(entries.flatMap(\.tags))).sorted()}
    private func setCover(_ style:String,id:UUID){var next=covers;next[id.uuidString]=style;if let data=try? JSONEncoder().encode(next){coverData=String(decoding:data,as:UTF8.self)}}
    @State private var entries:[GalleryEntry]=[]
    @State private var toast: GrimoireToast? = nil

    /// Where the notebooks are and when they were last backed up, with a nudge after two weeks.
    private var libraryFooter: some View {
        let last = BackupReminder.date(stored: lastBackup)
        let due = BackupReminder.isDue(last: last, now: Date())
        return HStack(spacing: 10) {
            Label("Saved on this iPad · " + Self.notebookCount(model.books.count), systemImage: "internaldrive")
                .lineLimit(1)
            Spacer(minLength: 8)
            Label(BackupReminder.text(last: last, now: Date()),
                  systemImage: due ? "exclamationmark.circle" : "checkmark.circle")
                .foregroundStyle(due ? Color.orange : Color.secondary)
                .lineLimit(1)
            if let onBackup {
                Button(due ? "Back up now" : "Back up", action: onBackup)
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
        .font(.caption).foregroundStyle(.secondary)
        .padding(.horizontal, 12).padding(.vertical, 8)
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
        case "Favorites": return favorites.contains(entry.id.uuidString)
        case "Open notebooks": return model.tabs.ids.contains(entry.id)
        case "Unfiled": return folder.isEmpty
        case "Recent": return recentIDs.contains(entry.id.uuidString)
        default:
            if name.hasPrefix("Space: ") { return spaces[entry.id]?.rawValue == String(name.dropFirst(7)) }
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
            VStack(spacing:0){
                documentTabs(wide: proxy.size.width >= 680)
                Divider()
                libraryToolbar
                Divider()
                HStack(spacing:0){
                    if proxy.size.width >= 680 && foldersVisible { sidebar.frame(width: 208); Divider() }
                    VStack(alignment:.leading,spacing:10){
                        if proxy.size.width<680 {Picker("Library filter",selection:$filter){filterChoices}.pickerStyle(.menu)}
                        HStack {
                            if proxy.size.width >= 680 {
                                Button { foldersVisible.toggle() } label: {
                                    Image(systemName: "sidebar.left").frame(width: 44, height: 44)
                                }.accessibilityLabel(foldersVisible ? "Hide folders" : "Show folders")
                            }
                            Text(filterTitle).font(.system(.largeTitle, design: .serif))
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            todayMoon
                            Text(Self.notebookCount(filter == "Recently Deleted" ? matchingDeleted.count : filtered.count)).font(.caption)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(ReleaseAppearance.tile, in: Capsule())
                        }
                        if query.isEmpty && (filter == "All notebooks" || currentSpace != nil) {
                            libraryHome
                        }
                        if !bookResults.isEmpty && filter != "Recently Deleted" && onBookHit != nil {
                            bookSearchResults
                        }
                        if filter == "Recently Deleted" {
                            deletedNotebooks.task(id: model.books) {
                                do { deletedTitles = try NotebookTrash(notebooks: model.root).titles() }
                                catch { model.status = error.localizedDescription }
                            }
                        } else { notebookResults }
                    }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(ReleaseAppearance.shelf)
                }
                Divider()
                libraryFooter
            }.background(ReleaseAppearance.panel)
        }
        .grimoireToast($toast)
        .task(id:model.books){await reload()}
        .task(id: query) { await searchBooks() }.alert("Move to folder",isPresented:Binding(get:{assigning != nil},set:{if !$0{assigning=nil}})){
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
        filter.replacingOccurrences(of: "Folder: ", with: "").replacingOccurrences(of: "Tag: ", with: "")
            .replacingOccurrences(of: "Space: ", with: "")
    }

    private func documentTabs(wide: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "book").font(.title3).accessibilityHidden(true)
            if wide { Text("Grimoire").font(.system(.title3, design: .serif).weight(.semibold)) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    Text("Library").font(.subheadline.bold())
                        .padding(.horizontal, 16).frame(minHeight: 42)
                        .foregroundStyle(Color.primary)
                        .background(ReleaseAppearance.chrome, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                        .accessibilityAddTraits(.isSelected)
                    ForEach(model.tabs.ids, id: \.self) { id in
                        Button { onOpen(id) } label: {
                            Text(model.title(id)).lineLimit(1)
                                .padding(.horizontal, 12).frame(minHeight: 44)
                                .background(ReleaseAppearance.inactiveTab, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Button(action: onClose) {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.buttonStyle(.plain).grimoireTip("Return to notebook")
        }
        .foregroundStyle(ReleaseAppearance.tabInk)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .background(ReleaseAppearance.tabStrip)
    }

    private var queryField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search notebooks", text: $query).textFieldStyle(.plain)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }.grimoireTip("Clear search")
            }
        }
        .frame(minHeight: 44).padding(.horizontal, 10)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    private func libraryActions(expanded: Bool) -> some View {
        HStack(spacing: 2) {
            // Layout and order together, each showing its current choice.
            Menu {
                Picker("View", selection: $grid) {
                    Label("Covers", systemImage: "square.grid.2x2").tag(true)
                    Label("List", systemImage: "list.bullet").tag(false)
                }
                Picker("Sort by", selection: $sort) {
                    Text("Recently opened").tag("Recent")
                    Text("Name").tag("Name")
                    Text("Page count").tag("Pages")
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: grid ? "square.grid.2x2" : "list.bullet")
                    if expanded { Text("View") }
                }.padding(.horizontal, expanded ? 8 : 0).frame(minWidth: 44, minHeight: 44)
            }
            .grimoireTip("View and sort", detail: "Show covers or a list, and choose the order.")
            Button(action: onImport) {
                HStack(spacing: 6) { Image(systemName: "square.and.arrow.down"); if expanded { Text("Import") } }
                    .padding(.horizontal, expanded ? 8 : 0).frame(minWidth: 44, minHeight: 44)
            }.grimoireTip("Import notebook")
            Button(action: onSettings) {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }.grimoireTip("Settings")
            Button { newNotebook() } label: {
                HStack(spacing: 6) { Image(systemName: "plus"); if expanded { Text("New notebook").fontWeight(.semibold) } }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, expanded ? 14 : 0).frame(minWidth: 44, minHeight: 44)
                    .background(ReleaseAppearance.primaryFill, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            }.grimoireTip("New notebook").padding(.leading, 6)
        }.buttonStyle(.plain)
    }

    private var libraryToolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack { queryField.frame(minWidth: 180); libraryActions(expanded: true).fixedSize() }
            HStack { queryField.frame(minWidth: 150); libraryActions(expanded: false).fixedSize() }
            VStack(alignment: .trailing, spacing: 5) { queryField; libraryActions(expanded: false) }
        }.padding(.horizontal, 12).padding(.vertical, 7).background(ReleaseAppearance.chrome)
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
                    HStack(spacing: 10) {
                        Image(systemName: "folder.fill").font(.title2)
                            .foregroundStyle(ReleaseAppearance.accent)
                        Text(path.split(separator: "/").last.map(String.init) ?? path)
                            .font(.subheadline.weight(.medium)).lineLimit(2)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    }.padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 50)
                        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var notebookResults: some View {
        let entries = filtered
        if entries.isEmpty {
            ContentUnavailableView {
                Label(query.isEmpty ? "No notebooks" : "No matching notebooks", systemImage: "books.vertical")
            } description: {
                Text(query.isEmpty
                     ? (filter == "All notebooks" ? "Start a notebook for handwriting, calligraphy or drawing." : "No notebooks here yet.")
                     : "Try another title, folder or tag.")
            } actions: {
                if !query.isEmpty { Button("Clear search") { query = "" } }
                else { Button("New notebook", systemImage: "plus") { onNew() }.grimoirePrimaryButton() }
            }
        } else {
            ScrollView {
                if !childFolders.isEmpty { folderShelf.padding(.bottom, 12) }
                if grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 182, maximum: 292), spacing: 18)], spacing: 16) {
                        ForEach(entries) { entry in card(entry) }
                    }
                } else {
                    LazyVStack(spacing: 7) {
                        ForEach(entries) { entry in card(entry) }
                    }
                }
            }.padding(.vertical, 4)
        }
    }

    private var matchingDeleted: [UUID] {
        deletedTitles.keys.filter { id in
            query.isEmpty || (deletedTitles[id] ?? "").localizedCaseInsensitiveContains(query)
        }.sorted { (deletedTitles[$0] ?? "").localizedStandardCompare(deletedTitles[$1] ?? "") == .orderedAscending }
    }

    @ViewBuilder private var deletedNotebooks: some View {
        if matchingDeleted.isEmpty {
            ContentUnavailableView(query.isEmpty ? "No deleted notebooks" : "No matching notebooks", systemImage: "trash")
        } else {
            List(matchingDeleted, id: \.self) { id in
                HStack {
                    Label(deletedTitles[id] ?? id.uuidString, systemImage: "book.closed")
                    Spacer()
                    Button("Restore") { model.restoreTrashedNotebook(id) }.buttonStyle(.bordered)
                }
            }.listStyle(.plain)
        }
    }

    private var filterNames: [String] {
        var names: [String] = ["All notebooks"]
        names += LibrarySpace.allCases.map { "Space: " + $0.rawValue }
        names += ["Favorites", "Recent", "Open notebooks", "Unfiled", "Recently Deleted"]
        names += folderNames.map { "Folder: " + $0 }
        names += tags.map { "Tag: " + $0 }
        return names
    }
    private static func filterLabel(_ name: String) -> String {
        name.replacingOccurrences(of: "Folder: ", with: "").replacingOccurrences(of: "Space: ", with: "")
    }
    @ViewBuilder var filterChoices: some View {
        ForEach(filterNames, id: \.self) { name in Text(Self.filterLabel(name)).tag(name) }
    }
    var sidebar:some View {ScrollView{VStack(alignment:.leading,spacing:4){
        sidebarHeading("Library")
        filterRow("All notebooks","books.vertical")
        sidebarHeading("Spaces").padding(.top, 10)
        ForEach(LibrarySpace.allCases) { space in filterRow("Space: " + space.rawValue, space.symbol) }
        sidebarHeading("Collections").padding(.top, 10)
        filterRow("Favorites","star");filterRow("Recent","clock");filterRow("Open notebooks","rectangle.stack");filterRow("Unfiled","tray");filterRow("Recently Deleted","trash")
        sidebarHeading("Folders").padding(.top, 10)
        if folderNames.isEmpty {
            Text("Use Move to folder in a notebook's ⋯ menu to start one.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.vertical, 4)
        }
        ForEach(folderNames.filter{path in !collapsedFolders.contains(where:{path.hasPrefix($0+"/")})},id:\.self){path in
            HStack(spacing:4){if folderNames.contains(where:{$0.hasPrefix(path+"/")}) {Button{if !collapsedFolders.insert(path).inserted{collapsedFolders.remove(path)}}label:{Image(systemName:collapsedFolders.contains(path) ? "chevron.right":"chevron.down").font(.caption2)}.buttonStyle(.plain).grimoireTip(collapsedFolders.contains(path) ? "Expand folder" : "Collapse folder")};Button{filter="Folder: "+path}label:{Label(path.split(separator:"/").last.map(String.init) ?? path,systemImage:"folder").lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).padding(8).background(filter=="Folder: "+path ? ReleaseAppearance.selection : Color.clear,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))}.buttonStyle(.plain)}.padding(.leading,CGFloat(max(0,path.split(separator:"/").count-1))*12)
        }
        if !tags.isEmpty {sidebarHeading("Tags").padding(.top, 10);ForEach(tags,id:\.self){filterRow("Tag: "+$0,"tag")}}
    }.padding(12)}.background(ReleaseAppearance.chrome)}
    private func sidebarHeading(_ title: String) -> some View {
        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).accessibilityAddTraits(.isHeader)
    }
    func filterRow(_ name:String,_ icon:String)->some View{
        let selected = filter == name
        let count = filterCount(name)
        return Button{filter=name}label:{
            HStack(spacing: 8) {
                Image(systemName: icon).frame(width: 22)
                    .foregroundStyle(selected ? ReleaseAppearance.accent : Color.secondary)
                Text(name.replacingOccurrences(of:"Tag: ",with:"").replacingOccurrences(of:"Space: ",with:"")).lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .padding(.horizontal, 10).frame(minHeight: 40)
            .background(selected ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name.replacingOccurrences(of:"Tag: ",with:"Tag ").replacingOccurrences(of:"Space: ",with:""))
        .accessibilityValue(count == 1 ? "1 notebook" : "\(count) notebooks")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    private func card(_ entry: GalleryEntry) -> some View {
        Group {
            if grid {
                VStack(alignment: .leading, spacing: 3) {
                    Button { onOpen(entry.id) } label: { cover(entry) }
                        .buttonStyle(.plain).accessibilityLabel(entry.title)
                    HStack(spacing: 0) {
                        notebookCaption(entry)
                        Spacer(minLength: 0)
                        notebookActions(entry)
                    }
                }.padding(5)
            } else {
                HStack(spacing: 12) {
                    Button { onOpen(entry.id) } label: {
                        HStack(spacing: 12) {
                            cover(entry)
                            notebookCaption(entry)
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    notebookActions(entry)
                }.padding(8).background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            }
        }
    }

    private func notebookCaption(_ entry: GalleryEntry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.title).font(.system(.headline, design: .serif)).lineLimit(grid ? 2 : 1)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if let space = spaces[entry.id] {
                    Label(space.rawValue, systemImage: space.symbol)
                        .labelStyle(.titleAndIcon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ReleaseAppearance.accent)
                }
                Text(entry.count == 1 ? "1 page" : "\(entry.count) pages").font(.caption).foregroundStyle(.secondary)
            }
            if let progress = entry.progress { readingProgress(progress, lastRead: entry.lastRead) }
        }
    }

    /// How far through the book, as a thin bar and a percentage (E12).
    private func readingProgress(_ fraction: Double, lastRead: Date?) -> some View {
        // When the book was last opened (E13), as "2 days ago".
        let when = lastRead.map { " · " + $0.formatted(.relative(presentation: .named)) } ?? ""
        return HStack(spacing: 6) {
            ProgressView(value: min(1, max(0, fraction)))
                .tint(ReleaseAppearance.accent)
                .frame(maxWidth: 90)
            Text(BookProgress.label(fraction) + when).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BookProgress.label(fraction) + (lastRead.map { ", last read " + $0.formatted(.relative(presentation: .named)) } ?? ""))
    }

    private func notebookActions(_ entry: GalleryEntry) -> some View {
        let favorite = favorites.contains(entry.id.uuidString)
        return HStack(spacing: 0) {
            Button { toggleFavorite(entry.id) } label: {
                Image(systemName: favorite ? "star.fill" : "star")
                    .foregroundStyle(ReleaseAppearance.accent).frame(width: 44, height: 44)
                    // The whole square takes the tap, not only the star's lines.
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).grimoireTip(favorite ? "Remove from favorites" : "Add to favorites")
            Menu {
                Button("Rename", systemImage: "pencil") {
                    nameDraft = entry.title; renaming = entry.id
                }
                Button("Duplicate", systemImage: "plus.square.on.square") { onDuplicate(entry.id) }
                if let onNewWindow {
                    Button("Open in new window", systemImage: "rectangle.split.2x1") { onNewWindow(entry.id) }
                }
                Picker(selection: Binding(get: { spaces[entry.id] }, set: { space in
                    model.assignSpace(entry.id, to: space)
                })) {
                    Text("None").tag(LibrarySpace?.none)
                    ForEach(LibrarySpace.allCases) { space in
                        Label(space.rawValue, systemImage: space.symbol).tag(Optional(space))
                    }
                } label: { Label("Space", systemImage: "square.stack") }
                .pickerStyle(.menu)
                Button("Move to folder", systemImage: "folder") {
                    folderDraft = folders[entry.id.uuidString] ?? ""; assigning = entry.id
                }
                if !entry.hasCustomCover {
                    Menu("Cover") {
                        ForEach(["First page", "Lavender", "Forest", "Midnight", "Parchment"], id: \.self) { style in
                            Button(style) { setCover(style, id: entry.id) }
                        }
                    }
                }
                Button("Move to Recently Deleted", systemImage: "trash", role: .destructive) { trash(entry) }
                Button("Recover a separate copy", systemImage: "clock.arrow.circlepath") { onRecover(entry.id) }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .accessibilityValue(Text(entry.title))
                .grimoireTip("Notebook actions")
        }
    }

    private func cover(_ entry: GalleryEntry) -> some View {
        ZStack(alignment: .leading) {
            ReleaseAppearance.paper
            if !entry.hasCustomCover, case let style = covers[entry.id.uuidString] ?? Self.defaultCover(entry.id), style != "First page" {
                legacyCover(style, title: entry.title)
            } else {
                ReleaseNotebookCover(model: model, id: entry.id, fillsCover: entry.hasCustomCover)
            }
            LinearGradient(colors: [.black.opacity(0.25), .white.opacity(0.16), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: grid ? 19 : 5)
            if grid {
                RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                    .strokeBorder(.white.opacity(0.34), lineWidth: 1)
                    .padding(8)
            }
        }
        .frame(width: grid ? nil : 52, height: grid ? 202 : 64)
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border))
        .shadow(color: .black.opacity(0.14), radius: 4, y: 3)
        .accessibilityHidden(true)
    }

    private func legacyCover(_ style: String, title: String) -> some View {
        let color = Self.clothColor(style)
        return ZStack {
            color
            // A soft cloth sheen, lighter at the top.
            LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.12)],
                           startPoint: .top, endPoint: .bottom)
            if grid {
                VStack {
                    Spacer(minLength: 0)
                    // A paper title plate, as on a bound notebook.
                    Text(title)
                        .font(.system(.subheadline, design: .serif, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .foregroundStyle(Color(red: 0.20, green: 0.15, blue: 0.22))
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(ReleaseAppearance.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(color.opacity(0.5), lineWidth: 1).padding(2))
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 26).padding(.trailing, 16)
            } else {
                Image(systemName: "book.closed").foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    static func clothColor(_ style: String) -> Color {
        switch style {
        case "Forest": return Color(red: 0.23, green: 0.39, blue: 0.32)
        case "Midnight": return Color(red: 0.19, green: 0.22, blue: 0.36)
        case "Parchment": return Color(red: 0.50, green: 0.39, blue: 0.27)
        default: return Color(red: 0.49, green: 0.36, blue: 0.59)
        }
    }

    /// The cover style chosen in the Library for a notebook, or its own default cloth.
    static func coverStyle(_ id: UUID) -> String {
        let stored = UserDefaults.standard.string(forKey: "grimoire.gallery.covers") ?? "{}"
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
        return Label("\(phase) · \(lit)%", systemImage: PageCardView.moonSymbol(phase))
            .font(.caption)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(ReleaseAppearance.tile, in: Capsule())
            .accessibilityLabel("Moon today: \(phase), \(lit) percent lit")
    }

    private var spaceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                spaceChip("All", symbol: "books.vertical", tag: "All notebooks")
                ForEach(LibrarySpace.allCases) { space in
                    spaceChip(space.rawValue, symbol: space.symbol, tag: "Space: " + space.rawValue)
                }
            }
        }
    }

    private func spaceChip(_ title: String, symbol: String, tag: String) -> some View {
        let selected = filter == tag
        return Button { filter = tag } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12).frame(minHeight: 36)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? AnyShapeStyle(ReleaseAppearance.primaryFill) : AnyShapeStyle(ReleaseAppearance.tile), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var continuing: [GalleryEntry] {
        LibrarySpace.continuing(recent: recentIDs, available: entries.map(\.id), spaces: spaces, in: currentSpace)
            .compactMap { id in entries.first { $0.id == id } }
    }

    @ViewBuilder private var libraryHome: some View {
        VStack(alignment: .leading, spacing: 12) {
            spaceChips
            let recent = continuing
            if !recent.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) { ForEach(recent) { entry in continueCard(entry) } }
                }
            }
            if onQuickStart != nil || onNewIn != nil { quickStarts }
        }
        .padding(.bottom, 4)
    }

    private func continueCard(_ entry: GalleryEntry) -> some View {
        let space = spaces[entry.id]
        return Button { onOpen(entry.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: space?.symbol ?? "book.closed.fill")
                    .font(.title3).foregroundStyle(Color.white)
                    .frame(width: 40, height: 50)
                    .background(ReleaseAppearance.primaryFill, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(space == .reading ? "Continue reading" : "Continue writing").font(.caption.weight(.semibold))
                        .foregroundStyle(ReleaseAppearance.accent)
                    Text(entry.title).font(.system(.headline, design: .serif)).lineLimit(1)
                    if let progress = entry.progress {
                        readingProgress(progress, lastRead: entry.lastRead)
                    } else {
                        Text(entry.count == 1 ? "1 page" : "\(entry.count) pages")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                Image(systemName: "arrow.right.circle.fill").font(.title2)
                    .foregroundStyle(ReleaseAppearance.accent)
            }
            .padding(10)
            .frame(width: 280)
            .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((space == .reading ? "Continue reading " : "Continue writing in ") + entry.title
                            + (entry.progress.map { ", " + BookProgress.label($0) } ?? ""))
        .accessibilityAddTraits(.isButton)
    }

    /// One-tap starts: a work log, a book to read, a moon journal; in a space, just that space's.
    private var quickStarts: some View {
        let shown = currentSpace.map { [$0] } ?? LibrarySpace.allCases
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let onQuickStart {
                    ForEach(shown) { space in
                        quickStartButton(Self.quickStartTitle(space), symbol: space.symbol) { onQuickStart(space) }
                    }
                }
                if let space = currentSpace, let onNewIn {
                    quickStartButton("New \(space.rawValue.lowercased()) notebook", symbol: "plus") { onNewIn(space) }
                }
            }
        }
    }

    static func quickStartTitle(_ space: LibrarySpace) -> String {
        switch space {
        case .work: return "Daily log"
        case .reading: return "Read a book"
        case .grimoire: return "Moon journal"
        }
    }

    private func quickStartButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .padding(.horizontal, 12).frame(minHeight: 40)
                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border))
        }
        .buttonStyle(.plain)
    }

    /// Passages from inside the books (E10), a few per book, for searches of three letters or more.
    private func searchBooks() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3, onBookHit != nil else { bookResults = []; searchedBooks = nil; return }
        do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
        let library = BookLibrary(notebooks: model.root)
        let known = searchedBooks
        let (books, results) = await Task.detached(priority: .userInitiated) { () -> ([ReflowBook], [LibraryBookResult]) in
            let books = known ?? library.ids().compactMap { library.load($0) }
            return (books, BookSearch.library(books, for: text))
        }.value
        guard !Task.isCancelled else { return }
        searchedBooks = books
        bookResults = results
    }

    private var bookSearchResults: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("In books", systemImage: "text.book.closed").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(bookResults) { result in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(result.title).font(.subheadline.weight(.semibold))
                                + Text(result.total > result.hits.count ? "  · \(result.total) places" : "").font(.caption).foregroundColor(.secondary)
                            ForEach(result.hits) { hit in
                                Button {
                                    let notebook = entries.first { $0.bookID == result.bookID }?.id
                                    onBookHit?(notebook, BookLink(bookID: result.bookID, start: hit.start, end: hit.end))
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        (Text("…" + hit.before) + Text(hit.match).bold() + Text(hit.after + "…"))
                                            .font(.system(.callout, design: .serif)).lineLimit(2)
                                            .foregroundStyle(Color.primary)
                                        Text(hit.chapterTitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(12)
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
        guard ids == model.books else { return }
        // A notebook restored from a backup or export brings its space with it.
        var stored: [UUID: String] = [:]
        for id in ids { if let space = (open[id] ?? read[id])?.space { stored[id] = space } }
        let adopted = LibrarySpace.adopting(spaceData, from: stored)
        if adopted != spaceData { spaceData = adopted }
        let books = BookLibrary(notebooks: model.root)
        let bookIDs = ids.compactMap { (open[$0] ?? read[$0])?.bookID }
        let reading = await Task.detached(priority: .utility) { () -> [UUID: GalleryReading] in
            var result: [UUID: GalleryReading] = [:]
            for id in bookIDs {
                let state = books.state(id)
                if state.progress != nil || state.lastRead != nil { result[id] = GalleryReading(progress: state.progress, lastRead: state.lastRead) }
            }
            return result
        }.value
        guard ids == model.books else { return }
        entries = ids.map { id in
            let summary = open[id] ?? read[id]
            return GalleryEntry(id: id, title: summary?.title ?? model.title(id), count: summary?.pageCount ?? 0,
                                tags: summary?.tags ?? [], hasCustomCover: summary?.hasCustomCover ?? false,
                                bookID: summary?.bookID, progress: summary?.bookID.flatMap { reading[$0]?.progress },
                                lastRead: summary?.bookID.flatMap { reading[$0]?.lastRead })
        }
    }
}
struct GalleryEntry:Identifiable {let id:UUID;let title:String;let count:Int;let tags:[String];let hasCustomCover:Bool;var bookID:UUID? = nil
    /// How far through its book the reader is (E12), for a reading notebook.
    var progress: Double? = nil
    /// When its book was last read (E13).
    var lastRead: Date? = nil
}

/// How far through a book and when it was last read, for the Library's cards.
struct GalleryReading {
    var progress: Double?
    var lastRead: Date?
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
            else {Image(systemName:"book.closed").font(.largeTitle).foregroundStyle(ReleaseAppearance.accent).frame(maxWidth:.infinity,maxHeight:.infinity)}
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
