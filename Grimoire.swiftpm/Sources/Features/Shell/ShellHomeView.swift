import os
import SwiftUI

/// Home (KAN-130): the date, today's sky, the notebook to continue, recent and pinned notebooks
/// and the pages on the current desk. Each part leads to what it shows, and every list keeps to
/// the chosen space. Everything on the first frame comes from memory and settings; titles, books,
/// covers and desk pages load after it, off the main thread.
@MainActor struct ShellHomeView: View {
    @ObservedObject var model: WorkspaceModel
    let space: LibrarySpace?
    let onOpen: (UUID) -> Void
    /// Reopens a notebook beside its book at the same passage (Resume study, KAN-104).
    let onStudy: (UUID) -> Void
    /// Opens a page of the current desk in its notebook.
    let onPage: (PageAddress) -> Void
    let onNew: () -> Void
    let onToday: () -> Void
    let onSearch: () -> Void
    let onCalendar: () -> Void
    let onSeeAll: () -> Void
    let onDesk: () -> Void
    let onTheme: (String?) -> Void
    let onBackup: () -> Void

    @AppStorage(BackupReminder.storageKey) private var lastBackup = 0.0
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    private var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    /// The Library's pinned notebooks; the key predates the name Pinned.
    @AppStorage("grimoire.gallery.favorites") private var pinnedStorage = ""
    @ObservedObject private var desks = DeskStore.shared
    /// Holds the line written on leaving each notebook (E19).
    @ObservedObject private var organiser = Organiser.shared
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage(NotebookJacket.storageKey) private var coverData = "{}"
    @State private var coverStyles: [String: String] = [:]
    @State private var loaded: [UUID: HomeNotebook] = [:]
    /// The current desk's pages with their names, and the references they were read for.
    @State private var deskPages: [HomeDeskPage] = []
    @State private var deskRead: [PageAddress] = []
    @State private var now = Date()
    @State private var signpost: OSSignpostIntervalState?

    private static let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Grimoire", category: "Home")

    /// What to load again for when it changes.
    private struct Request: Equatable {
        let notebooks: [UUID]
        let desk: [PageAddress]
    }

    private var recentIDs: [String] { UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [] }

    var body: some View {
        let spaces = LibrarySpace.decode(spaceData, in: spaceList)
        let shown = ShellHome.recent(recent: recentIDs, available: model.books, spaces: spaces, in: space)
        let pinned = HomePinned.ids(stored: pinnedStorage, recent: recentIDs, available: model.books,
                                    spaces: spaces, in: space)
        let desk = HomeDesk.addresses(desks.state.current, available: model.books, spaces: spaces, in: space)
        let ids = uniqued([shown.continuing].compactMap { $0 } + shown.others + pinned)
        GeometryReader { proxy in
            let wide = proxy.size.width >= 900 && !textSize.isAccessibilitySize
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                    header(wide: wide)
                    ManuscriptDoubleRule()
                    if let line = BackupReminder.homeText(last: BackupReminder.date(stored: lastBackup), now: now,
                                                          notebooks: model.books.count, pages: model.document.pages.count) {
                        backupLine(line)
                    }
                    if wide {
                        HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.section) {
                            SkyCard(onCalendar: onCalendar)
                            continueSection(shown.continuing).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.section) {
                            recentSection(shown.continuing, shown.others)
                            pinnedSection(pinned, desk).frame(width: 280)
                        }
                    } else {
                        SkyCard(onCalendar: onCalendar)
                        continueSection(shown.continuing)
                        recentSection(shown.continuing, shown.others)
                        pinnedSection(pinned, desk)
                    }
                }
                .padding(ReleaseAppearance.Spacing.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(ReleaseAppearance.shelf)
        .onAppear {
            organiser.attach(notebooks: model.root)
            Self.signposter.emitEvent("first frame")
            if signpost == nil { signpost = Self.signposter.beginInterval("Home") }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            now = Date()
        }
        .onChange(of: coverData, initial: true) { _, data in
            coverStyles = (try? JSONDecoder().decode([String: String].self, from: Data(data.utf8))) ?? [:]
        }
        .task(id: Request(notebooks: ids, desk: desk)) {
            let found = await HomeLoader.load(model: model, ids: ids, featured: shown.continuing, desk: desk)
            guard !Task.isCancelled else { return }
            loaded = found.notebooks
            deskPages = found.deskPages
            deskRead = desk
            if let state = signpost {
                Self.signposter.endInterval("Home", state)
                signpost = nil
            }
        }
    }

    // MARK: Header

    @ViewBuilder private func header(wide: Bool) -> some View {
        let title = VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text("Grimoire · \(space.map(spaceList.name) ?? "Home")").manuscriptText(.rubric)
                .foregroundStyle(ReleaseAppearance.inkMuted).textCase(nil)
            ManuscriptDropCapHeading(SkyToday.heading(now, calendar: .current))
            Button("Today's page", systemImage: "calendar", action: onToday).grimoireSecondaryButton()
                .padding(.top, ReleaseAppearance.Spacing.control)
                .accessibilityHint("Opens today's page in your journal, or makes it")
        }
        if wide {
            HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.section) {
                title
                Spacer(minLength: 0)
                searchField.frame(maxWidth: 360)
            }
        } else {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.inset) {
                title
                searchField
            }
        }
    }

    /// A button dressed as a field: search lives in one place, the global search.
    private var searchField: some View {
        Button(action: onSearch) {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Image(systemName: "magnifyingglass").foregroundStyle(ReleaseAppearance.inkMuted)
                Text("Search notebooks, books, pages").manuscriptText(.callout)
                    .foregroundStyle(ReleaseAppearance.inkMuted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
            .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget)
            .background(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).fill(ReleaseAppearance.tile))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                .strokeBorder(ReleaseAppearance.controlBorder, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search notebooks, books, pages")
    }

    // MARK: Backup

    /// Shown only while a backup is due (BackupReminder.homeText); it goes once one is made.
    private func backupLine(_ text: String) -> some View {
        let label = Label(text, systemImage: "externaldrive").manuscriptText(.callout)
            .foregroundStyle(ReleaseAppearance.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
        let button = Button("Back up now", action: onBackup).grimoireSecondaryButton()
            .accessibilityHint("Saves a copy of every notebook to Files")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: ReleaseAppearance.Spacing.inset) {
                label
                Spacer(minLength: 0)
                button
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                label
                button
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    // MARK: Continue

    private func continueSection(_ id: UUID?) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text("Continue").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
                .accessibilityAddTraits(.isHeader)
            switch HomeContinue.make(id.map(notebook)) {
            case let .study(notebook, title, detail, with):
                continueCard(notebook, title: title, lines: [detail, with].compactMap { $0 }) {
                    Button("Continue") { onStudy(notebook) }.grimoirePrimaryButton()
                        .accessibilityLabel("Continue \(title)")
                }
            case let .write(notebook, title, with):
                // ", page 34" reads as its own line: "Page 34".
                let page = with.hasPrefix(", p") ? "P" + String(with.dropFirst(3)) : with
                continueCard(notebook, title: title, lines: page.isEmpty ? [] : [page]) {
                    Button("Continue writing") { onOpen(notebook) }.grimoirePrimaryButton()
                        .accessibilityLabel("Continue writing \(title)\(with)")
                }
            case .none:
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                    Text(space.map { "No notebooks in \(spaceList.name($0)) yet." } ?? "No notebooks yet.")
                        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.inkMuted)
                    Button("New notebook", action: onNew).grimoirePrimaryButton()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .manuscriptCard()
            }
        }
    }

    private func continueCard<Action: View>(_ id: UUID, title: String, lines: [String],
                                            @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.inset) {
            if !textSize.isAccessibilitySize {
                cover(id).frame(width: 72, height: 96)
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(title).manuscriptText(.title2).foregroundStyle(ReleaseAppearance.ink)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(lines, id: \.self) { line in
                    Text(line).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                if let last = HomeContinue.lastTime(organiser.state.stopNotes[id.uuidString]) {
                    Text(last).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink).lineLimit(3)
                }
                action().padding(.top, ReleaseAppearance.Spacing.control)
                    .accessibilityAction(named: Text(pinTitle(id))) { togglePin(id) }
            }
            Spacer(minLength: 0)
        }
        .manuscriptCard()
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .contextMenu { pinButton(id) }
    }

    // MARK: Recent

    @ViewBuilder private func recentSection(_ continuing: UUID?, _ others: [UUID]) -> some View {
        if continuing != nil {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Recent").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: ReleaseAppearance.Spacing.inset)
                    Button("See all", action: onSeeAll)
                        .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.accent)
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                        .accessibilityHint("Opens the Library")
                }
                if others.isEmpty {
                    Text("Nothing else opened lately.").manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 280 : 140),
                                                 spacing: ReleaseAppearance.Spacing.inset)],
                              alignment: .leading, spacing: ReleaseAppearance.Spacing.inset) {
                        ForEach(others, id: \.self) { id in recentTile(id) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func recentTile(_ id: UUID) -> some View {
        let item = notebook(id)
        return Button { onOpen(id) } label: {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                if !textSize.isAccessibilitySize {
                    cover(id).frame(height: 160)
                }
                Text(item.title).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink).lineLimit(2)
                Text(HomeTile.subtitle(item)).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { pinButton(id) }
        .accessibilityLabel("\(item.title), \(HomeTile.subtitle(item))")
        .accessibilityAction(named: Text(pinTitle(id))) { togglePin(id) }
    }

    // MARK: Pinned

    /// Pinned notebooks, then the pages on the current desk. Below them, the space's themes.
    private func pinnedSection(_ pinned: [UUID], _ desk: [PageAddress]) -> some View {
        // Until a new space's pages have been read, the old ones that belong here show, and the
        // card doesn't say that nothing is pinned.
        let pages = deskPages.filter { desk.contains($0.address) }
        let waiting = deskRead != desk
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text("Pinned").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
                    .accessibilityAddTraits(.isHeader)
                if pinned.isEmpty && pages.isEmpty && !waiting {
                    Text(HomePinned.emptyText(space: space.map(spaceList.name))).manuscriptText(.callout)
                        .foregroundStyle(ReleaseAppearance.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(pinned, id: \.self) { id in
                    Button { onOpen(id) } label: {
                        HStack(spacing: ReleaseAppearance.Spacing.control) {
                            Image(systemName: "pin.fill").foregroundStyle(ReleaseAppearance.gilt)
                                .accessibilityHidden(true)
                            Text(notebook(id).title).manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
                                .lineLimit(2)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { pinButton(id) }
                    .accessibilityLabel("\(notebook(id).title), pinned")
                    .accessibilityAction(named: Text(pinTitle(id))) { togglePin(id) }
                }
                if !pages.isEmpty {
                    deskHeading
                    ForEach(pages) { page in deskRow(page) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .manuscriptCard(framed: true)
            ThemeGraphCard(model: model, onTheme: onTheme)
        }
    }

    private var deskHeading: some View {
        let name = Text("On \(desks.state.current.name)").manuscriptText(.headline)
            .foregroundStyle(ReleaseAppearance.inkMuted)
            .accessibilityAddTraits(.isHeader)
        let link = Button("Open desk", action: onDesk)
            .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.accent)
            .frame(minHeight: ReleaseAppearance.touchTarget)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: ReleaseAppearance.Spacing.control) {
                name
                Spacer(minLength: 0)
                link
            }
            VStack(alignment: .leading, spacing: 0) {
                name.fixedSize(horizontal: false, vertical: true)
                link
            }
        }
        .padding(.top, ReleaseAppearance.Spacing.control)
    }

    private func deskRow(_ page: HomeDeskPage) -> some View {
        Button { onPage(page.address) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Image(systemName: "doc.text").foregroundStyle(ReleaseAppearance.gilt)
                    .accessibilityHidden(true)
                Text(page.title).manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(page.title), on \(desks.state.current.name)")
    }

    // Touch and hold pins or unpins a notebook, as its menu in the Library does; VoiceOver gets
    // the same as an action.
    private func pinTitle(_ id: UUID) -> String { HomePinned.contains(id, in: pinnedStorage) ? "Unpin" : "Pin" }

    private func togglePin(_ id: UUID) { pinnedStorage = HomePinned.toggled(id, in: pinnedStorage) }

    private func pinButton(_ id: UUID) -> some View {
        Button(pinTitle(id), systemImage: HomePinned.contains(id, in: pinnedStorage) ? "pin.slash" : "pin") { togglePin(id) }
    }

    // MARK: Data

    private func cover(_ id: UUID) -> some View {
        Group {
            if let item = loaded[id], !item.hasCustomCover,
               let style = coverStyles[id.uuidString], let jacket = NotebookJacket.designed(style) {
                NotebookJacketView(design: jacket, title: item.title)
                    .aspectRatio(0.75, contentMode: .fit)
            } else {
                ReleaseNotebookCover(model: model, id: id, fillsCover: true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .accessibilityHidden(true)
    }

    /// The loaded notebook, or until it loads, a stand-in titled from the open tabs.
    private func notebook(_ id: UUID) -> HomeNotebook {
        loaded[id] ?? HomeNotebook(id: id, title: model.tabTitles[id] ?? "Notebook", pageNumber: nil, pageCount: 0,
                                   bookID: nil, bookTitle: nil, chapter: nil, bookAvailable: false, progress: nil)
    }

    private func uniqued(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }
}
