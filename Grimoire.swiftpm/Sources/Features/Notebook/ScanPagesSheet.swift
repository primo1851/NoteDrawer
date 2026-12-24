import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// Scan paper pages (ADR 015): pages come in by camera, photo or file, are put in order and sent each
/// to the notebook of its topic. Nothing is asked for before Add except a notebook when none is open.
@MainActor struct ScanPagesSheet: View {
    @ObservedObject var model: WorkspaceModel
    /// The page the scans go after; nil over Home or the Library.
    let open: PageAddress?
    /// Every page went in: close, and say where they are.
    let finished: (ScanOutcome) -> Void

    @ObservedObject private var session = ScanSession.shared
    @AppStorage("grimoire.scan.paper") private var paperName = ScanPaper.a5.rawValue
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var chosen: Set<UUID> = []
    @State private var titles: [UUID: String] = [:]
    @State private var sending: Sending?
    @State private var leaving = false
    @State private var usingCamera = false
    /// What the scanner gave, taken in once its screen has closed.
    @State private var taken: VNDocumentCameraScan?
    @State private var cameraRefused = false
    @State private var choosingPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var choosingFiles = false
    @State private var toast: GrimoireToast?

    /// The pages whose notebook is being chosen.
    private struct Sending: Identifiable {
        let id = UUID()
        let pages: Set<UUID>
    }

    private var items: [ScanItem] { session.batch.items }
    private var all: Set<UUID> { Set(items.map(\.id)) }
    private var selection: Set<UUID> { chosen.intersection(all) }
    private var homeless: Set<UUID> { Set(items.filter { $0.destination == nil }.map(\.id)) }
    private var storedPaper: ScanPaper { ScanPaper(rawValue: paperName) ?? .a5 }
    private var setup: ScanSession.Setup {
        .init(destination: open.map { .notebook($0.notebookID) }, paper: storedPaper == .file ? .a5 : storedPaper)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                waysIn
                Divider().overlay(ReleaseAppearance.border)
                messages
                if items.isEmpty {
                    ManuscriptEmptyState("No pages yet", symbol: "doc.viewfinder",
                                         note: "Scan the pages of a paper notebook, or choose photos or a PDF of them. They become pages you can write on.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    pages
                    Divider().overlay(ReleaseAppearance.border)
                    selectionBar
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).tint(ReleaseAppearance.accent)
            .grimoireSheetSurface()
            .navigationTitle("Scan paper pages")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancelButton }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addTitle, action: add)
                        .disabled(session.working != nil || items.isEmpty || !homeless.isEmpty)
                }
            }
        }
        .grimoireHoverHost()
        .grimoireToast($toast)
        .onAppear(perform: arrive)
        .task(id: model.books) { await readTitles() }
        .sheet(item: $sending) { request in
            ScanDestinationSheet(count: request.pages.count, notebooks: notebooks, newNames: newNames,
                                 current: destination(of: request.pages)) { destination in
                edit { $0.send(request.pages, to: destination) }
                sending = nil
            }
        }
        .fullScreenCover(isPresented: $usingCamera, onDismiss: takeScan) {
            ScanCamera { result in
                switch result {
                case .success(let scan): taken = scan
                case .failure(let error): session.notices = ["The camera stopped. " + error.localizedDescription]
                }
                usingCamera = false
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $choosingPhotos, selection: $photos, maxSelectionCount: max(1, session.batch.room),
                      selectionBehavior: .ordered, matching: .images)
        .onChange(of: photos) { _, picked in
            guard !picked.isEmpty else { return }
            photos = []
            session.take(picked, setup)
        }
        .fileImporter(isPresented: $choosingFiles, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let files): if !files.isEmpty { session.take(files, setup) }
            case .failure(let error): session.notices = ["The files could not be opened. " + error.localizedDescription]
            }
        }
        .alert("The camera is off for Grimoire", isPresented: $cameraRefused) {
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Allow the camera in Settings to scan here. Photos and Files work without it.")
        }
    }

    // MARK: The bar

    private var addTitle: String { items.isEmpty ? "Add" : "Add " + Self.count(items.count) }

    private static func count(_ pages: Int) -> String { pages == 1 ? "1 page" : "\(pages) pages" }

    private var cancelButton: some View {
        Button("Cancel") { if items.isEmpty { dismiss() } else { leaving = true } }
            .disabled(session.working != nil)
            .confirmationDialog("Discard \(Self.count(items.count))?", isPresented: $leaving, titleVisibility: .visible) {
                Button("Discard", role: .destructive) {
                    session.change { $0.items = [] }
                    dismiss()
                }
                Button("Keep for later") { dismiss() }
            } message: {
                Text("Pages kept for later are here the next time you open Scan paper pages.")
            }
    }

    // MARK: Ways in

    private var waysIn: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                wayButtons
                Spacer(minLength: ReleaseAppearance.Spacing.inset)
                paperMenu
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                HStack(spacing: ReleaseAppearance.Spacing.control) { wayButtons }
                paperMenu
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                wayButtons
                paperMenu
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.panel)
    }

    @ViewBuilder private var wayButtons: some View {
        Group {
            if ScanCamera.available { Button("Camera", systemImage: "camera", action: openCamera) }
            Button("Photos", systemImage: "photo.on.rectangle") { choosingPhotos = true }
            Button("Files", systemImage: "folder") { choosingFiles = true }
        }
        .grimoireSecondaryButton()
        .disabled(session.working != nil || session.batch.room == 0)
    }

    /// Acts on the chosen pages, or on all of them when none is chosen.
    private var paperMenu: some View {
        let targets = selection.isEmpty ? all : selection
        let paper = items.isEmpty ? setup.paper : session.batch.paper(of: targets)
        let sizes = ScanPaper.allCases.filter { $0 != .file || session.batch.hasPDF(in: targets) }
        return Menu {
            Picker("Paper size", selection: Binding(get: { paper }, set: { if let size = $0 { choose(size, for: targets) } })) {
                ForEach(sizes, id: \.self) { size in Text(size.rawValue).tag(Optional(size)) }
            }
        } label: {
            HStack(spacing: ReleaseAppearance.Spacing.small) {
                Text("Paper size: \(paper?.rawValue ?? "Mixed")").fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.up.chevron.down").font(.grimoireSymbol(.caption)).accessibilityHidden(true)
            }
            .manuscriptText(.callout)
            .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
        }
        .disabled(session.adding)
    }

    // MARK: Messages

    @ViewBuilder private var messages: some View {
        if let working = session.working {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                ProgressView()
                Text(working)
                Spacer(minLength: 0)
                if !session.adding { Button("Stop") { session.stop() }.grimoireSecondaryButton() }
            }
            .modifier(ScanBand())
        }
        if !session.notices.isEmpty || (session.batch.room == 0 && session.working == nil) {
            HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    if session.batch.room == 0, !session.notices.contains(ScanBatch.fullNote) {
                        Text("\(items.count) pages are waiting. Add these first, then scan more.")
                    }
                    ForEach(session.notices, id: \.self) { Text($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !session.notices.isEmpty {
                    Button { session.notices = [] } label: {
                        Image(systemName: "xmark").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).grimoireTip("Dismiss message")
                }
            }
            .modifier(ScanBand())
        }
        if !homeless.isEmpty && !session.adding {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: ReleaseAppearance.Spacing.panel) {
                    Text(question)
                    Spacer(minLength: 0)
                    questionButton
                }
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                    Text(question).fixedSize(horizontal: false, vertical: true)
                    questionButton
                }
            }
            .modifier(ScanBand())
        }
    }

    private var question: String {
        guard homeless.count < items.count else { return "Which notebook are these for?" }
        return ScanFiling.pageList(session.batch.numbers(of: homeless)) + (homeless.count == 1 ? " needs a notebook." : " need a notebook.")
    }

    private var questionButton: some View {
        Button("Choose a notebook") { sending = Sending(pages: homeless) }.grimoirePrimaryButton()
    }

    // MARK: The pages

    private var pages: some View {
        ScrollView {
            LazyVGrid(columns: textSize.isAccessibilitySize ? [GridItem(.flexible())]
                          : [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: ReleaseAppearance.Spacing.inset, alignment: .top)],
                      spacing: ReleaseAppearance.Spacing.section) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in cell(item, number: index + 1) }
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .disabled(session.adding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cell(_ item: ScanItem, number: Int) -> some View {
        let isChosen = selection.contains(item.id)
        let place = item.destination.map { name(of: $0) }
        return Button { toggle(item.id) } label: {
            VStack(spacing: ReleaseAppearance.Spacing.control) {
                ScanThumbnail(item: item, tray: session.tray)
                    .overlay(alignment: .topTrailing) {
                        if isChosen {
                            Image(systemName: "checkmark.circle.fill").font(.grimoireSymbol(.title2))
                                .foregroundStyle(ReleaseAppearance.onPrimary, ReleaseAppearance.accent)
                                .padding(ReleaseAppearance.Spacing.control)
                        }
                    }
                VStack(spacing: 0) {
                    Text(place ?? "No notebook yet").manuscriptText(.subheadline).lineLimit(2).multilineTextAlignment(.center)
                    Text("Page \(number)").manuscriptNote(.caption)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(ReleaseAppearance.Spacing.control)
            .background(isChosen ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .overlay {
                RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                    .strokeBorder(isChosen ? ReleaseAppearance.accent : ReleaseAppearance.border, lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .dropDestination(for: String.self) { dropped, _ in drop(dropped, on: item.id) }
        .contextMenu {
            if number > 1 { Button("Move earlier", systemImage: "arrow.left") { edit { $0.move(item.id, by: -1) } } }
            if number < items.count { Button("Move later", systemImage: "arrow.right") { edit { $0.move(item.id, by: 1) } } }
            Button("Rotate", systemImage: "rotate.right") { rotate([item.id]) }
            Button("Delete", systemImage: "trash", role: .destructive) { delete([item.id]) }
        }
        .accessibilityLabel("Page \(number) of \(items.count), " + (place.map { "to " + $0 } ?? "no notebook yet"))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityAction(named: "Move earlier") { edit { $0.move(item.id, by: -1) } }
        .accessibilityAction(named: "Move later") { edit { $0.move(item.id, by: 1) } }
        .accessibilityAction(named: "Rotate") { rotate([item.id]) }
        .accessibilityAction(named: "Delete") { delete([item.id]) }
    }

    // MARK: What to do with the chosen pages

    private var selectionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReleaseAppearance.Spacing.control) { selectionStatus; Spacer(minLength: ReleaseAppearance.Spacing.control); actions.labelStyle(.titleAndIcon) }
            HStack(spacing: ReleaseAppearance.Spacing.control) { selectionStatus; Spacer(minLength: ReleaseAppearance.Spacing.control); actions.labelStyle(.iconOnly) }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                selectionStatus
                Menu("Change \(Self.count(selection.count))") { actions }
                    .manuscriptText(.headline)
                    .frame(minHeight: ReleaseAppearance.touchTarget)
                    .disabled(selection.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.panel)
        .disabled(session.adding)
    }

    @ViewBuilder private var selectionStatus: some View {
        Button(selection == all ? "Clear" : "Select all") { chosen = selection == all ? [] : all }
            .grimoireSecondaryButton()
        Text(selection.isEmpty ? "Tap pages to choose them" : "\(selection.count) selected")
            .manuscriptText(.subheadline)
            .foregroundStyle(selection.isEmpty ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink)
    }

    @ViewBuilder private var actions: some View {
        let pages = items.filter { selection.contains($0.id) }
        let photographed = pages.filter { $0.whole != nil }
        Group {
            Button("Send to…", systemImage: "tray.and.arrow.up") { sending = Sending(pages: selection) }
            Button("Rotate", systemImage: "rotate.right") { rotate(selection) }
            if !photographed.isEmpty {
                let usingWhole = photographed.allSatisfy(\.usesWhole)
                Button(usingWhole ? "Use only the page" : "Use the whole photo", systemImage: usingWhole ? "crop" : "photo") {
                    edit { $0.edit(selection) { $0.useWhole(!usingWhole) } }
                }
            }
            if pages.contains(where: \.canSplit) {
                Button("Split", systemImage: "rectangle.split.2x1") {
                    var halves: Set<UUID> = []
                    edit { halves = $0.split(selection) }
                    chosen = halves
                }
            }
            Button("Delete", systemImage: "trash", role: .destructive) { delete(selection) }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(selection.isEmpty)
    }

    // MARK: Changes

    private func arrive() {
        session.attach(notebooks: model.root)
        model.refresh()
        session.change { $0.open(from: open?.notebookID, existing: Set(model.books + [model.document.id])) }
    }

    /// A message speaks of pages as they were, so changing them takes it away.
    private func edit(_ change: (inout ScanBatch) -> Void) {
        if session.working == nil { session.notices = [] }
        session.change(change)
        Haptics.selection()
    }

    private func toggle(_ id: UUID) {
        chosen.formSymmetricDifference([id])
        Haptics.selection()
    }

    private func rotate(_ ids: Set<UUID>) { edit { $0.edit(ids) { $0.turn() } } }

    private func delete(_ ids: Set<UUID>) { edit { $0.remove(ids) } }

    private func choose(_ paper: ScanPaper, for pages: Set<UUID>) {
        if paper != .file { paperName = paper.rawValue }
        edit { $0.setPaper(paper, for: pages) }
    }

    private func drop(_ dropped: [String], on target: UUID) -> Bool {
        guard let id = dropped.first.flatMap(UUID.init(uuidString:)), id != target, all.contains(id) else { return false }
        // Dragging one of several chosen pages takes them all along.
        edit { $0.move(selection.contains(id) ? selection : [id], to: target) }
        return true
    }

    private func openCamera() {
        Task {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: usingCamera = true
            case .notDetermined: if await AVCaptureDevice.requestAccess(for: .video) { usingCamera = true } else { cameraRefused = true }
            default: cameraRefused = true
            }
        }
    }

    private func takeScan() {
        guard let scan = taken else { return }
        taken = nil
        session.take(scan, setup)
    }

    private func add() {
        Task {
            let outcome = await session.add(to: model, after: open)
            guard !outcome.added.isEmpty else { return }
            chosen = []
            if items.isEmpty { finished(outcome); return }
            // Some stayed: say what went in here, and why the others didn't above the pages.
            toast = GrimoireToast(text: outcome.message, symbol: "doc.viewfinder", actionTitle: "Undo",
                                  action: {
                                      guard let note = session.undo(outcome, model: model) else { return }
                                      // A message closes when its button is tapped, so the next one waits for that.
                                      DispatchQueue.main.async { toast = GrimoireToast(text: note, symbol: "exclamationmark.circle") }
                                  })
        }
    }

    // MARK: Notebooks

    private var notebooks: [(id: UUID, title: String)] {
        titles.map { (id: $0.key, title: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Notebooks that will be made when the pages are added.
    private var newNames: [String] {
        var names: [String] = []
        for case let .new(name)? in items.map(\.destination) where !names.contains(name) { names.append(name) }
        return names
    }

    private func name(of destination: ScanDestination) -> String {
        switch destination {
        case .notebook(let id): return titles[id] ?? model.openDocument(id)?.title ?? "Notebook"
        case .new(let name): return name
        }
    }

    private func destination(of ids: Set<UUID>) -> ScanDestination? {
        let destinations = Set(items.filter { ids.contains($0.id) }.map(\.destination))
        return destinations.count == 1 ? destinations.first.flatMap { $0 } : nil
    }

    /// Titles come from the files, so they are read away from the main thread and kept.
    private func readTitles() async {
        let summaries = await model.notebookSummaries()
        guard !Task.isCancelled else { return }
        titles = Dictionary(summaries.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
    }
}

/// A full-width message above the pages.
private struct ScanBand: ViewModifier {
    func body(content: Content) -> some View {
        content
            .manuscriptText(.callout)
            .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
            .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            .padding(.vertical, ReleaseAppearance.Spacing.control)
            .background(ReleaseAppearance.selection)
            .accessibilityElement(children: .contain)
    }
}

/// A waiting page as it will be: straightened, turned and cut.
private struct ScanThumbnail: View {
    let item: ScanItem
    let tray: ScanTray?
    @State private var image: UIImage?

    /// What the picture depends on. Where the page goes and its paper don't change it.
    private struct Look: Equatable {
        var file: String
        var turns: Int
        var crop: ScanItem.Crop
    }

    var body: some View {
        let shown = item.shown
        Rectangle()
            .fill(ReleaseAppearance.shelf)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFit() } }
            .aspectRatio(CGFloat(shown.width / shown.height), contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(height: 220)
            .task(id: Look(file: item.source.file, turns: item.turns, crop: item.crop)) {
                guard let tray, let drawn = await ScanIntake.preview(item, tray: tray, maxPixels: 640), !Task.isCancelled else { return }
                image = drawn
            }
            .onDisappear { image = nil }
            .accessibilityHidden(true)
    }
}

/// Send to…: any notebook, or a new one with a name.
private struct ScanDestinationSheet: View {
    let count: Int
    let notebooks: [(id: UUID, title: String)]
    let newNames: [String]
    let current: ScanDestination?
    let choose: (ScanDestination) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    private var typedName: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                ManuscriptSection("A new notebook", footer: "It is made when you add the pages.") {
                    TextField("Name of the new notebook", text: $newName).onSubmit(makeNew)
                    Button("New notebook", systemImage: "plus.rectangle.on.rectangle", action: makeNew)
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                        .disabled(typedName.isEmpty)
                }
                ManuscriptSection("Your notebooks") {
                    if notebooks.isEmpty && newNames.isEmpty { Text("No notebooks yet").foregroundStyle(ReleaseAppearance.inkMuted) }
                    ForEach(newNames, id: \.self) { name in row(name, detail: "New", symbol: "plus.rectangle.on.rectangle", .new(name)) }
                    ForEach(notebooks, id: \.id) { notebook in row(notebook.title, symbol: "book.closed", .notebook(notebook.id)) }
                }
            }
            .manuscriptList()
            .navigationTitle(count == 1 ? "Send the page to" : "Send \(count) pages to")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func makeNew() {
        guard !typedName.isEmpty else { return }
        choose(.new(String(typedName.prefix(200))))
    }

    private func row(_ title: String, detail: String? = nil, symbol: String, _ destination: ScanDestination) -> some View {
        Button { choose(destination) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Label(title, systemImage: symbol)
                Spacer(minLength: 0)
                if let detail { Text(detail).manuscriptNote() }
                if current == destination { Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true) }
            }
            .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(current == destination ? .isSelected : [])
    }
}

// MARK: - From the workspace

extension DomainWorkspace {
    /// Over Home or the Library no notebook is open, so the screen asks which one.
    func openScans() {
        scanning = ScanRequest(open: shellPlace == nil ? PageAddress(notebookID: model.document.id, pageID: page.id) : nil)
    }

    /// Runs once the screen has closed: shows the pages that went in, and says where, with Undo.
    func showScannedPages() {
        guard let outcome = scanned else { return }
        scanned = nil
        if outcome.open == nil, let first = outcome.added.first, let pageID = first.pages.first {
            openNotebookFromGallery(first.notebook)
            if shellPlace == nil, model.document.id == first.notebook, page.id != pageID {
                readingPosition.pending = nil
                selectPage(pageID)
                if continuous { scrollPage = pageID }
            }
        }
        Haptics.success()
        showToast(outcome.message, symbol: "doc.viewfinder", undo: {
            guard let note = ScanSession.shared.undo(outcome, model: model) else { return }
            // A message closes when its button is tapped, so the next one waits for that.
            DispatchQueue.main.async { showToast(note, symbol: "exclamationmark.circle") }
        })
    }
}
