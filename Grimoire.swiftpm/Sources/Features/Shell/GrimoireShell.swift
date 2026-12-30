import SwiftUI

/// The app outside a notebook (KAN-129): a sidebar with the space switcher, the places every
/// space shares, the chosen space's own places and, at its foot, the way back into the notebook
/// and Settings. Home, Desks, the Library and the Lightbox fill the content area; every other row
/// runs its palette command, which opens that screen over the shell.
@MainActor struct GrimoireShell: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var place: ShellPlace?
    /// The space's key as stored under grimoire.shell.space; "" is All.
    @Binding var spaceName: String
    let library: AnyView
    let run: (String) -> Void
    let openNotebook: (UUID) -> Void
    let openDeskPage: (PageAddress) -> Void
    let newNotebook: (LibrarySpace?) -> Void
    /// Reopens a notebook beside its book (Resume study, KAN-104), from Home's Continue.
    let resumeStudy: (UUID) -> Void
    /// Opens today's page in the journal, from Home.
    let openToday: () -> Void
    let openSearch: () -> Void
    let onTheme: (String?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sidebarShown = false
    /// UI tests force the narrow layout (KAN-129).
    private let forcedCompact = UserDefaults.standard.bool(forKey: "grimoire.test.compactShell")

    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    private var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    private var space: LibrarySpace? { spaceList.space(spaceName) }

    var body: some View {
        GeometryReader { proxy in
            let compact = forcedCompact || proxy.size.width < 680
            HStack(spacing: 0) {
                if !compact { sidebar }
                content(compact: compact)
            }
            .overlay(alignment: .leading) {
                if compact && sidebarShown {
                    ZStack(alignment: .leading) {
                        // A tap beside the sidebar closes it.
                        ReleaseAppearance.ink.opacity(0.2)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { hideSidebar() }
                            .accessibilityHidden(true)
                        sidebar
                            .transition(.move(edge: .leading))
                            .accessibilityAddTraits(.isModal)
                            // VoiceOver's two-finger scrub closes it.
                            .accessibilityAction(.escape) { hideSidebar() }
                    }
                }
            }
        }
        .background(ReleaseAppearance.shelf)
    }

    private func hideSidebar() {
        withAnimation(.calm(ReleaseAppearance.Motion.standard, reduceMotion: reduceMotion)) { sidebarShown = false }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text("Grimoire").manuscriptText(.title2).foregroundStyle(ReleaseAppearance.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            spacePicker
                .padding(.horizontal, ReleaseAppearance.Spacing.control)
                .padding(.bottom, ReleaseAppearance.Spacing.panel)
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    ForEach(rowsWithHeadings) { item in
                        if let heading = item.heading {
                            Text(heading).manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent)
                                .textCase(nil)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.horizontal, ReleaseAppearance.Spacing.inset)
                                .padding(.top, ReleaseAppearance.Spacing.panel)
                        }
                        sidebarRow(item.row)
                    }
                }
            }
            Spacer(minLength: 0)
            ManuscriptDoubleRule().padding(.horizontal, ReleaseAppearance.Spacing.inset)
            ForEach(NavigationMap.footer, id: \.paletteID) { row in sidebarRow(row) }
        }
        .padding(.vertical, ReleaseAppearance.Spacing.inset)
        .frame(width: 240)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ReleaseAppearance.sidebar)
    }

    private struct SidebarItem: Identifiable {
        let heading: String?
        let row: NavigationDestination
        var id: String { row.paletteID }
    }

    /// The sidebar's rows, each with the space heading that starts its group, if any.
    private var rowsWithHeadings: [SidebarItem] {
        var seen: Set<String> = []
        return NavigationMap.sidebar(for: space).map { row in
            var heading: String?
            if case .spacePlace(let owner) = row.placement, seen.insert(owner.key).inserted { heading = spaceList.name(owner) }
            return SidebarItem(heading: heading, row: row)
        }
    }

    private var spacePicker: some View {
        Menu {
            Picker("Space", selection: Binding(get: { space?.key ?? "" }, set: { spaceName = $0 })) {
                Label("All", systemImage: "square.stack").tag("")
                ForEach(spaceList.spaces) { space in
                    Label(spaceList.name(space), systemImage: spaceList.symbol(space)).tag(space.key)
                }
            }
            Divider()
            Button("Edit spaces…", systemImage: "pencil") { run("shell.spaces") }
        } label: {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Image(systemName: space.map(spaceList.symbol) ?? "square.stack").accessibilityHidden(true)
                Text(space.map(spaceList.name) ?? "All").lineLimit(1).manuscriptText(.headline)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }
            .foregroundStyle(ReleaseAppearance.ink)
            .padding(.horizontal, ReleaseAppearance.Spacing.control)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }
        .accessibilityLabel("Space")
        .accessibilityValue(space.map(spaceList.name) ?? "All")
    }

    private func isCurrent(_ row: NavigationDestination) -> Bool {
        switch row.paletteID {
        case "shell.home": return place == .home
        case "shell.desks": return place == .desks
        case "notebook.library": return place == .library
        case "shell.lightbox": return place == .lightbox
        default: return false
        }
    }

    private func sidebarRow(_ row: NavigationDestination) -> some View {
        let current = isCurrent(row)
        return Button { choose(row) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: row.symbol).frame(width: ReleaseAppearance.iconSize).accessibilityHidden(true)
                Text(row.name).manuscriptText(.body)
                Spacer(minLength: 0)
            }
            .foregroundStyle(current ? ReleaseAppearance.accent : ReleaseAppearance.ink)
            .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .background(current ? ReleaseAppearance.selection : ReleaseAppearance.sidebar)
            .overlay(alignment: .leading) { if current { ManuscriptSelectionMark() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.name)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func choose(_ row: NavigationDestination) {
        hideSidebar()
        switch row.paletteID {
        case "shell.home": place = .home
        case "shell.desks": place = .desks
        case "notebook.library": place = .library
        case "shell.lightbox": place = .lightbox
        default: run(row.paletteID)
        }
    }

    // MARK: Content

    private func content(compact: Bool) -> some View {
        VStack(spacing: 0) {
            if compact {
                HStack {
                    Button {
                        withAnimation(.calm(ReleaseAppearance.Motion.standard, reduceMotion: reduceMotion)) { sidebarShown.toggle() }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                    }
                    .accessibilityLabel(sidebarShown ? "Hide sidebar" : "Show sidebar")
                    .foregroundStyle(ReleaseAppearance.accent)
                    Spacer()
                }
                .padding(.horizontal, ReleaseAppearance.Spacing.control)
                .background(ReleaseAppearance.chrome)
            }
            switch place ?? .home {
            case .home:
                ShellHomeView(model: model, space: space, onOpen: openNotebook, onStudy: resumeStudy,
                              onPage: openDeskPage, onNew: { newNotebook(space) }, onToday: openToday,
                              onSearch: openSearch, onCalendar: { run("notebook.calendar") },
                              onSeeAll: { place = .library }, onDesk: { place = .desks }, onTheme: onTheme,
                              onBackup: { run("library.backup") })
            case .desks:
                DeskView(model: model, open: openDeskPage, study: resumeStudy, library: { place = .library })
            case .library:
                library
            case .lightbox:
                LightboxView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
