import SwiftUI

/// An action the palette can run, with what it needs to show.
struct PaletteCommand: Identifiable {
    var entry: CommandEntry
    var symbol: String
    var shortcut: String? = nil
    var enabled = true
    var run: () -> Void
    var id: String { entry.id }

    init(_ id: String, _ title: String, section: String, symbol: String, shortcut: String? = nil,
         keywords: [String] = [], enabled: Bool = true, run: @escaping () -> Void) {
        entry = CommandEntry(id: id, title: title, section: section, keywords: keywords)
        self.symbol = symbol
        self.shortcut = shortcut
        self.enabled = enabled
        self.run = run
    }
}

/// Type part of any action and press Return (⌘P).
struct CommandPaletteView: View {
    let commands: [PaletteCommand]
    let onRun: (PaletteCommand) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("grimoire.commands.recent") private var recentJSON = "[]"
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var fieldFocused: Bool

    private var recent: [String] { (try? JSONDecoder().decode([String].self, from: Data(recentJSON.utf8))) ?? [] }

    private var results: [PaletteCommand] {
        let available = commands.filter(\.enabled)
        let byID = Dictionary(available.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return CommandRanking.rank(query, available.map(\.entry), recent: recent).compactMap { byID[$0.id] }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: "command").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
                TextField("Type a command", text: $query)
                    .manuscriptText(.title2)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($fieldFocused)
                    .submitLabel(.go)
                    .onSubmit(runHighlighted)
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onKeyPress(.escape) { dismiss(); return .handled }
                Button("Close") { dismiss() }
            }
            .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            .frame(minHeight: 60)
            Divider().overlay(ReleaseAppearance.border)
            list
            Divider().overlay(ReleaseAppearance.border)
            HStack(spacing: ReleaseAppearance.Spacing.inset) {
                Label("Move", systemImage: "arrow.up.arrow.down")
                Label("Run", systemImage: "return")
                Label("Close", systemImage: "escape")
                Spacer()
            }
            .manuscriptNote(.caption)
            .padding(.horizontal, ReleaseAppearance.Spacing.inset).frame(minHeight: ReleaseAppearance.touchTarget)
        }
        .frame(minWidth: 320, idealWidth: 520, minHeight: 360, idealHeight: 540)
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
        .grimoireSheetSurface()
        .tint(ReleaseAppearance.accent)
        .onAppear { fieldFocused = true }
        .onChange(of: query) { _, _ in highlighted = 0 }
    }

    @ViewBuilder
    private var list: some View {
        let items = results
        if items.isEmpty {
            ManuscriptEmptyState("No command for “\(query)”", symbol: "command",
                                 note: "Try another word, such as page, paper, export or layers.")
        } else {
            ScrollViewReader { proxy in
                List {
                    if query.isEmpty && !recent.isEmpty {
                        Text("Recent commands first").manuscriptNote(.caption).listRowBackground(Color.clear)
                    }
                    ForEach(Array(items.enumerated()), id: \.element.id) { item in
                        row(item.element, active: item.offset == highlighted).id(item.element.id)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onChange(of: highlighted) { _, value in
                    if items.indices.contains(value) { proxy.scrollTo(items[value].id) }
                }
            }
        }
    }

    private func row(_ command: PaletteCommand, active: Bool) -> some View {
        Button { run(command) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: command.symbol)
                    .foregroundStyle(ReleaseAppearance.accent)
                    .frame(width: 28, height: 28)
                    .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(MatchHighlight.fuzzy(command.entry.title, query: query)).lineLimit(1)
                    Text(command.entry.section).manuscriptNote(.caption)
                }
                Spacer(minLength: 4)
                if let shortcut = command.shortcut {
                    Text(shortcut).font(.manuscript(.caption)).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
                        .padding(.horizontal, ReleaseAppearance.Spacing.control).padding(.vertical, ReleaseAppearance.Spacing.small)
                        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                }
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(active ? ReleaseAppearance.selection : Color.clear)
        .accessibilityLabel(command.entry.title)
        .accessibilityValue(command.entry.section)
    }

    private func move(_ step: Int) {
        let count = results.count
        guard count > 0 else { return }
        highlighted = (highlighted + step + count) % count
    }

    private func runHighlighted() {
        let items = results
        guard items.indices.contains(highlighted) else { return }
        run(items[highlighted])
    }

    private func run(_ command: PaletteCommand) {
        let next = CommandRanking.remember(command.id, in: recent)
        if let bytes = try? JSONEncoder().encode(next) { recentJSON = String(decoding: bytes, as: UTF8.self) }
        onRun(command)
    }
}
