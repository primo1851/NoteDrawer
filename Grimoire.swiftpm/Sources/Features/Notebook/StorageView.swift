import SwiftUI

/// Settings › Storage › What takes space: sizes by category, and clean-up with confirmation (KAN-27).
struct StorageView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var usage: StorageUsage?
    @State private var confirmingHistory = false
    @State private var confirmingTrash = false
    @State private var working = false
    @State private var result: String?

    var body: some View {
        List {
            Section {
                row("Notebooks", "book.closed", usage?.notebooks, "The current version of every notebook.")
                row("Version history", "clock.arrow.circlepath", usage?.history, "Earlier versions kept for Version history.")
                row("Books", "books.vertical", usage?.books, "Converted books, their pictures and original files.")
                row("Recently Deleted", "trash", usage?.recentlyDeleted, "Notebooks you deleted, kept until you empty it.")
                row("Other", "folder", usage?.other, "Brushes, indexes and settings files.")
                LabeledContent("Total", value: usage.map { StorageGuard.size($0.total) } ?? "Measuring…")
                    .manuscriptText(.headline)
                LabeledContent("Free on this iPad", value: model.availableCapacity.map(StorageGuard.size) ?? "Unknown")
            } header: {
                Text("What takes space").rubricHeading()
            }.listRowBackground(ReleaseAppearance.panel)

            Section {
                Button("Clear version history…", systemImage: "clock.badge.xmark", role: .destructive) { confirmingHistory = true }
                    .disabled(working || (usage?.history ?? 0) == 0)
                Button("Empty Recently Deleted…", systemImage: "trash.slash", role: .destructive) { confirmingTrash = true }
                    .disabled(working || (usage?.recentlyDeleted ?? 0) == 0)
                Button("Clean unused page files", systemImage: "internaldrive") { model.cleanStorage(); measure() }
                    .disabled(working)
                if let result { Text(result).foregroundStyle(ReleaseAppearance.inkMuted) }
            } header: {
                Text("Clean up").rubricHeading()
            } footer: {
                Text("Clearing version history keeps the current version of every notebook. Changes from the last five minutes are kept.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
        }
        .manuscriptList()
        .navigationTitle("Storage")
        .task { measure() }
        .confirmationDialog("Clear version history?", isPresented: $confirmingHistory, titleVisibility: .visible) {
            Button("Clear \(usage.map { StorageGuard.size($0.history) } ?? "history")", role: .destructive) { clearHistory() }
        } message: {
            Text("Every notebook keeps its current version. Earlier versions can no longer be restored from Version history.")
        }
        .confirmationDialog("Empty Recently Deleted?", isPresented: $confirmingTrash, titleVisibility: .visible) {
            Button("Delete for good", role: .destructive) { emptyTrash() }
        } message: {
            Text("The notebooks in Recently Deleted are removed from this iPad and cannot be restored.")
        }
    }

    private func row(_ title: String, _ symbol: String, _ bytes: Int64?, _ detail: String) -> some View {
        LabeledContent {
            Text(bytes.map(StorageGuard.size) ?? "Measuring…")
        } label: {
            Label {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(title)
                    Text(detail).manuscriptNote()
                }
            } icon: { Image(systemName: symbol) }
        }
        .accessibilityElement(children: .combine)
    }

    private func measure() {
        let root = model.root
        Task {
            usage = await Task.detached(priority: .utility) { StorageUsage.measure(library: root) }.value
        }
    }

    private func clearHistory() {
        guard model.save() else { result = model.status; return }
        working = true
        let root = model.root
        Task {
            let cleared = await Task.detached(priority: .userInitiated) { StorageUsage.clearHistory(library: root) }.value
            result = "Freed \(StorageGuard.size(cleared.freed))." + (cleared.skipped > 0 ? " \(cleared.skipped) notebook\(cleared.skipped == 1 ? "" : "s") could not be read and kept all versions." : "")
            working = false
            measure()
        }
    }

    private func emptyTrash() {
        do {
            let removed = try NotebookTrash(notebooks: model.root).empty()
            result = "Removed \(removed) notebook\(removed == 1 ? "" : "s") for good."
        } catch {
            result = StorageGuard.failed("Emptying Recently Deleted", error)
        }
        measure()
    }
}
