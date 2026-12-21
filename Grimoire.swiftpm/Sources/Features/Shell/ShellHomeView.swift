import os
import SwiftUI

/// Home (KAN-130): the date, today's sky, the notebook to continue, recent and pinned notebooks.
/// Everything on the first frame comes from memory and settings; titles, books and covers load
/// after it, off the main thread.
@MainActor struct ShellHomeView: View {
    @ObservedObject var model: WorkspaceModel
    let space: LibrarySpace?
    let onOpen: (UUID) -> Void
    /// Reopens a notebook beside its book at the same passage (Resume study, KAN-104).
    let onStudy: (UUID) -> Void
    let onNew: () -> Void
    let onSearch: () -> Void
    let onSeeAll: () -> Void
    let onTheme: (String?) -> Void
    let onBackup: () -> Void

    @AppStorage(BackupReminder.storageKey) private var lastBackup = 0.0
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    private var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    /// The Library's pinned notebooks; the key predates the name Pinned.
    @AppStorage("grimoire.gallery.favorites") private var pinnedStorage = ""
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage(NotebookJacket.storageKey) private var coverData = "{}"
    @State private var coverStyles: [String: String] = [:]
    @State private var loaded: [UUID: HomeNotebook] = [:]
    @State private var now = Date()
    @State private var signpost: OSSignpostIntervalState?

    private static let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Grimoire", category: "Home")

    private var recentIDs: [String] { UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [] }

    var body: some View {
        let shown = ShellHome.recent(recent: recentIDs, available: model.books,
                                     spaces: LibrarySpace.decode(spaceData, in: spaceList), in: space)
        let pinned = HomePinned.ids(stored: pinnedStorage, recent: recentIDs, available: model.books)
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
                            SkyCard()
                            continueSection(shown.continuing).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.section) {
                            recentSection(shown.continuing, shown.others)
                            pinnedSection(pinned).frame(width: 280)
                        }
                    } else {
                        SkyCard()
                        continueSection(shown.continuing)
                        recentSection(shown.continuing, shown.others)
                        pinnedSection(pinned)
                    }
                }
                .padding(ReleaseAppearance.Spacing.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(ReleaseAppearance.shelf)
        .onAppear {
            Self.signposter.emitEvent("first frame")
            if signpost == nil { signpost = Self.signposter.beginInterval("Home") }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            now = Date()
        }
        .onChange(of: coverData, initial: true) { _, data in
            coverStyles = (try? JSONDecoder().decode([String: String].self, from: Data(data.utf8))) ?? [:]
        }
        .task(id: ids) {
            let found = await HomeLoader.load(model: model, ids: ids, featured: shown.continuing)
            guard !Task.isCancelled else { return }
            loaded = found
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
                action().padding(.top, ReleaseAppearance.Spacing.control)
            }
            Spacer(minLength: 0)
        }
        .manuscriptCard()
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
        .accessibilityLabel("\(item.title), \(HomeTile.subtitle(item))")
    }

    // MARK: Pinned

    private func pinnedSection(_ pinned: [UUID]) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text("Pinned").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
                    .accessibilityAddTraits(.isHeader)
                if pinned.isEmpty {
                    Text("Pin a notebook from its menu in the Library.").manuscriptText(.callout)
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
                    .accessibilityLabel("\(notebook(id).title), pinned")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .manuscriptCard(framed: true)
            if space == nil {
                ThemeGraphCard(model: model, onTheme: onTheme)
            }
        }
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
