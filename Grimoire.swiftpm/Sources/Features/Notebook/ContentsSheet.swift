import SwiftUI

/// The notebook's table of contents: pages marked as chapters and sections (E2).
struct ContentsSheet: View {
    let contents: NotebookContents
    let current: UUID
    let open: (UUID) -> Void
    let insertPage: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if contents.entries.isEmpty {
                    ContentUnavailableView {
                        Label("No chapters yet", systemImage: "list.bullet.indent")
                    } description: {
                        Text("In the Pages panel, open a page's menu and choose In contents > Chapter or Section. Page names become the titles.")
                    }
                } else {
                    List(contents.entries, id: \.pageID) { entry in
                        Button { open(entry.pageID) } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(entry.title)
                                    .font(entry.level == 1 ? .headline : .body)
                                    .padding(.leading, entry.level == 1 ? 0 : 20)
                                Spacer()
                                Text("\(entry.pageIndex + 1)")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(entry.pageID == current ? ReleaseAppearance.accent.opacity(0.12) : nil)
                        .accessibilityLabel("\(entry.level == 1 ? "Chapter" : "Section") \(entry.title), page \(entry.pageIndex + 1)")
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Contents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add contents page", systemImage: "doc.badge.plus") { insertPage() }
                        .disabled(contents.entries.isEmpty)
                        .grimoireTip("Add a page at the front listing these chapters and sections")
                }
            }
        }
        .grimoireSheetSurface()
        .presentationDetents([.medium, .large])
    }
}
