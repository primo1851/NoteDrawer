import SwiftUI

/// A compact map above a complete list. VoiceOver and accessibility text sizes
/// get one control for each destination, in the same order as the map.
@MainActor struct LocalConnectionsView: View {
    let graph: KnowledgeGraph
    let address: PageAddress
    let page: DomainPage
    let onOpen: (LocalConnections.Target) -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var focus: UUID?
    @State private var connections: LocalConnections?

    private struct Input: Equatable {
        let pages: [KnowledgePage]
        let address: PageAddress
        let page: DomainPage
        let focus: UUID?
    }

    var body: some View {
        let input = Input(pages: graph.pages, address: address, page: page, focus: focus)
        Section {
            if let connections {
                if !connections.materials.isEmpty {
                    Picker("Center on", selection: $focus) {
                        Text("This page").tag(nil as UUID?)
                        ForEach(connections.materials) { item in
                            Label(item.title, systemImage: item.source == nil ? "scribble" : "text.quote")
                                .tag(Optional(item.id))
                        }
                    }
                    .pickerStyle(.menu)
                }
                if voiceOver || typeSize.isAccessibilitySize || connections.rows.isEmpty {
                    destination(connections.center)
                } else {
                    map(connections)
                }
            } else {
                ProgressView("Finding connections")
            }
        }
        .listRowBackground(ReleaseAppearance.panel)
        .task(id: input) {
            let result = await Task.detached(priority: .userInitiated) {
                LocalConnections(graph: KnowledgeGraph(pages: input.pages), address: input.address,
                                 page: input.page, focus: input.focus)
            }.value
            guard !Task.isCancelled else { return }
            connections = result
        }

        if let connections {
            Section {
                if connections.rows.isEmpty {
                    Text("Add a link, a quote or a drawing to see it here.").foregroundStyle(ReleaseAppearance.inkMuted)
                }
                ForEach(connections.rows) { row in destination(row) }
            } header: {
                Text("All connections (\(connections.rows.count))").rubricHeading()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

    private func map(_ connections: LocalConnections) -> some View {
        let preview = connections.preview
        return VStack(spacing: 0) {
            branch(preview.prefix(2))
            destination(connections.center, compact: true)
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                    .strokeBorder(ReleaseAppearance.accent, lineWidth: 1.5))
                .padding(.horizontal, ReleaseAppearance.Spacing.section)
            if preview.count > 2 { branch(preview.dropFirst(2), below: true) }
        }
    }

    private func branch(_ rows: ArraySlice<LocalConnections.Row>, below: Bool = false) -> some View {
        VStack(spacing: 0) {
            if below { lines(pair: rows.count == 2, below: true) }
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                ForEach(rows) { row in destination(row, compact: true) }
            }
            if !below { lines(pair: rows.count == 2, below: false) }
        }
    }

    private func lines(pair: Bool, below: Bool) -> some View {
        Canvas { context, size in
            var path = Path()
            for x in (pair ? [size.width / 4, size.width * 0.75] : [size.width / 2]) {
                path.move(to: CGPoint(x: x, y: below ? size.height : 0))
                path.addLine(to: CGPoint(x: x, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width / 2, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width / 2, y: below ? 0 : size.height))
            }
            context.stroke(path, with: .color(ReleaseAppearance.accent.opacity(0.6)), lineWidth: 1.5)
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }

    private func destination(_ row: LocalConnections.Row, compact: Bool = false) -> some View {
        Button { onOpen(row.target) } label: {
            VStack(alignment: compact ? .center : .leading, spacing: 3) {
                Text(row.title).manuscriptText(.subheadline).fontWeight(.medium).lineLimit(compact ? 2 : nil)
                Text(row.detail).manuscriptNote(.caption).lineLimit(compact ? 1 : nil)
            }
            .multilineTextAlignment(compact ? .center : .leading)
            .padding(compact ? ReleaseAppearance.Spacing.control : 0)
            .frame(maxWidth: .infinity, minHeight: compact ? 72 : ReleaseAppearance.touchTarget, alignment: compact ? .center : .leading)
            .background(compact ? ReleaseAppearance.tile : Color.clear,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.title + ", " + row.detail)
    }
}
