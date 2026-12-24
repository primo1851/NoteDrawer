import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Pages and layers panels, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var pageRail:some View {
        VStack(spacing:8){
            HStack(spacing: 0) {
                Button { overview = true } label: {
                    Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                }.accessibilityLabel("Page overview").grimoireTip("Page overview")
                Button { showPageRail = false } label: {
                    Image(systemName: "sidebar.right").frame(width: 44, height: 44)
                }.grimoireTip("Hide page thumbnails")
            }.buttonStyle(.plain)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing:10){
                        ForEach(Array(model.document.pages.enumerated()), id: \.element.id) { index, entry in
                            Button{selectPage(entry.id)}label:{
                                VStack(spacing:4){
                                    PagePreview23(page:entry,maxWidth:78,maxDimension:160).overlay(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small).strokeBorder(entry.id==page.id ? ReleaseAppearance.accent:Color.clear,lineWidth:2))
                                    HStack(spacing:4){Text("\(index + 1)");if entry.hasBookmark{Image(systemName:"bookmark.fill")}}.manuscriptText(.caption)
                                }.padding(ReleaseAppearance.Spacing.small).background(entry.id == page.id ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Page \(index + 1), \(entry.name)")
                                .accessibilityValue(entry.hasBookmark ? "Bookmarked" : "")
                                .accessibilityAddTraits(entry.id == page.id ? .isSelected : []).id(entry.id)
                        }
                        Button(action: newPage) {
                            Image(systemName: "plus")
                                .frame(width: 70, height: 48)
                                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                                .overlay {
                                    RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                                        .strokeBorder(ReleaseAppearance.border, style: StrokeStyle(dash: [4, 3]))
                                }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).grimoireTip("Add page")
                    }.padding(.bottom,ReleaseAppearance.Spacing.control)
                }.onAppear{reader.scrollTo(page.id)}.onChange(of:page.id){_,id in reader.scrollTo(id)}
            }
        }.frame(width: 96).background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .padding(ReleaseAppearance.Spacing.small).background(Color(uiColor: ReleaseAppearance.desk)) // content color
    }
    var overviewPanel:some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView { LazyVGrid(columns:[GridItem(.adaptive(minimum:140,maximum:240),spacing:18)],spacing:20) {
                    ForEach(model.document.pages){entry in
                        VStack(spacing:8){
                            Button{
                                if sortingPages {
                                    if sortingSelection.contains(entry.id) { sortingSelection.remove(entry.id) } else { sortingSelection.insert(entry.id) }
                                    Haptics.selection()
                                } else { selectPage(entry.id);overview=false }
                            }label:{
                                PagePreview23(page:entry,maxWidth:220,maxDimension:280)
                                    .overlay(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small).strokeBorder(overviewRing(entry.id),lineWidth:3))
                                    .overlay(alignment:.topTrailing){ if sortingPages { overviewCheck(sortingSelection.contains(entry.id)) } }
                            }.buttonStyle(.plain)
                            .accessibilityLabel("Page \((model.document.pages.firstIndex(where:{$0.id==entry.id}) ?? 0)+1), \(entry.name)")
                            .accessibilityAddTraits(sortingSelection.contains(entry.id) ? .isSelected : [])
                            HStack{Text("\((model.document.pages.firstIndex(where:{$0.id==entry.id}) ?? 0)+1) · \(entry.name)").lineLimit(1);Spacer();if entry.hasBookmark{Image(systemName:"bookmark.fill")}}
                                .manuscriptText(.caption)
                        }.padding(ReleaseAppearance.Spacing.control).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control)).id(entry.id)
                        .draggable(entry.id.uuidString).dropDestination(for:String.self){items,_ in
                            guard let raw=items.first,let source=UUID(uuidString:raw),source != entry.id,model.document.pages.contains(where:{$0.id==source}) else{return false}
                            // Dragging one of several chosen pages takes them all along.
                            if sortingPages, sortingSelection.contains(source), sortingSelection.count > 1 {
                                movePages(sortingSelection, before: entry.id); return true
                            }
                            model.execute([.reorderPages(source,entry.id)]);return true
                        }
                    }
                    Button{newPage()}label:{VStack{Image(systemName:"plus").manuscriptText(.title);Text("Add page")}.frame(maxWidth:.infinity,minHeight:160).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))}.buttonStyle(.plain)
                }.padding(ReleaseAppearance.Spacing.inset)}.onAppear{proxy.scrollTo(page.id,anchor:.top)}
            }.grimoireSheetSurface().navigationTitle(sortingPages ? "Choose pages" : "Page overview")
            .toolbar{
                ToolbarItem(placement:.topBarLeading){
                    Button(sortingPages ? "Cancel" : "Select"){ sortingPages.toggle(); sortingSelection = [] }
                        .accessibilityHint("Choose several pages to move together")
                }
                ToolbarItem(placement:.confirmationAction){ Button("Done"){overview=false;sortingPages=false;sortingSelection=[]}.fontWeight(.semibold) }
            }
            .safeAreaInset(edge:.bottom){ if sortingPages { sortingBar } }
            .sheet(isPresented:$choosingNotebookInOverview){ sendPagesSheet }
        }
    }

    private func overviewRing(_ id: UUID) -> Color {
        if sortingPages { return sortingSelection.contains(id) ? ReleaseAppearance.accent : Color.clear }
        return id == page.id ? ReleaseAppearance.accent : Color.clear
    }

    private func overviewCheck(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .manuscriptText(.title2)
            .symbolRenderingMode(.palette)
            .foregroundStyle(on ? ReleaseAppearance.onPrimary : ReleaseAppearance.inkMuted, on ? ReleaseAppearance.primaryFill : ReleaseAppearance.panel.opacity(0.85))
            .padding(ReleaseAppearance.Spacing.control)
            .accessibilityHidden(true)
    }
    var filteredPageEntries: [DomainPage] {
        model.document.pages.filter { !bookmarksOnly || $0.hasBookmark }
    }

    var pagePanel: some View {
        NavigationStack {
            VStack(spacing: 8) {
                pageBrowserControls
                if filteredPageEntries.isEmpty {
                    ManuscriptEmptyState("No bookmarked pages", symbol: "bookmark")
                } else {
                    pageBrowserGrid
                }
            }
            .grimoireSheetSurface()
            .navigationTitle("Pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { closePanels(); overview = true } label: {
                        Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                    }.accessibilityLabel("Page overview").grimoireTip("Page overview")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { closePanels() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.grimoireTip("Close pages")
                }
            }
        }
        .tint(ReleaseAppearance.accent)
        .task { refreshPaperPresets() }
    }

    var pageBrowserControls: some View {
        VStack(spacing: 4) {
            Picker("Page filter", selection: $bookmarksOnly) {
                Text("All Pages").tag(false)
                Text("Bookmarks").tag(true)
            }.pickerStyle(.segmented)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    addPageButton
                    addPageTemplateMenu
                }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) {
                    addPageButton
                    addPageTemplateMenu
                }
            }.manuscriptText(.subheadline)
        }.padding(.horizontal, ReleaseAppearance.Spacing.panel)
    }

    var addPageButton: some View {
        Button("Add page", systemImage: "plus") { newPage() }
            .grimoirePrimaryButton().frame(minHeight: 44)
    }

    var addPageTemplateMenu: some View {
        Menu {
            Button("Page template…", systemImage: "doc.richtext") { closePanels(); choosingPageTemplate = true }
            Button("Index page…", systemImage: "list.bullet.rectangle") { closePanels(); editingIndex = IndexEdit(pageID: nil) }
            Button("Swatch book", systemImage: "swatchpalette") { openSwatchBook() }
            Button("Paper…", systemImage: "doc.on.doc") {
                refreshPaperPresets()
                closePanels()
                choosingPaper = true
            }
        } label: {
            Label("From template", systemImage: "doc.on.doc")
        }.buttonStyle(.bordered).frame(minHeight: 44)
    }

    var pageBrowserGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 12)], spacing: 12) {
                ForEach(filteredPageEntries) { entry in pageBrowserCard(entry) }
            }.padding(.horizontal, ReleaseAppearance.Spacing.panel)
        }
    }

    func pageBrowserCard(_ entry: DomainPage) -> some View {
        let index = model.document.pages.firstIndex { $0.id == entry.id } ?? 0
        let selected = entry.id == page.id
        let count = model.document.pages.count
        return VStack(spacing: 4) {
            Button {
                selectPage(entry.id)
                closePanels()
            } label: {
                PagePreview23(page: entry, maxWidth: 108, maxDimension: 220)
                    .overlay(alignment: .bottomLeading) {
                        // The page number sits on the page, as in a printed book's margin.
                        Text("\(index + 1)")
                            .manuscriptText(.caption).fontWeight(.semibold).monospacedDigit()
                            .foregroundStyle(selected ? ReleaseAppearance.onPrimary : ReleaseAppearance.ink)
                            .padding(.horizontal, ReleaseAppearance.Spacing.small).padding(.vertical, ReleaseAppearance.Spacing.small)
                            .background(selected ? ReleaseAppearance.primaryFill : ReleaseAppearance.panel.opacity(0.92), in: Capsule())
                            .padding(ReleaseAppearance.Spacing.small)
                    }
                    .overlay(alignment: .topTrailing) {
                        if entry.hasBookmark {
                            Image(systemName: "bookmark.fill")
                                .manuscriptText(.caption)
                                .foregroundStyle(ReleaseAppearance.accent)
                                .padding(.trailing, ReleaseAppearance.Spacing.small)
                                .offset(y: -1)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        // The ribbon lies across the page it marks, as on the canvas.
                        if model.document.ribbonPageID == entry.id {
                            Rectangle()
                                .fill(Color(red: 0.55, green: 0.12, blue: 0.17)) // content color
                                .frame(width: 5, height: 30)
                                .padding(.trailing, ReleaseAppearance.Spacing.section)
                                .accessibilityLabel("Ribbon bookmark")
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
                            .strokeBorder(selected ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                          lineWidth: selected ? 2 : 1)
                    }
                    .shadow(color: ReleaseAppearance.ink.opacity(0.10), radius: 3, y: 2)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onDrag { NotebookDrag.provider(page: entry) }
            .accessibilityLabel("Page \(index + 1), \(entry.name)")
            .accessibilityValue(entry.hasBookmark ? "Bookmarked" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(spacing: 0) {
                Text(entry.name).manuscriptText(.caption).lineLimit(1)
                    .foregroundStyle(selected ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                    .accessibilityHidden(true)
                Spacer(minLength: 2)
                Menu {
                    Button("Add space below", systemImage: "arrow.down.to.line") { extendPage(entry.id) }
                        .disabled(entry.pdfBackground != nil)
                    Button("Properties…", systemImage: "list.bullet.rectangle") { editingProperties = entry }
                    Button("Save as template…", systemImage: "doc.badge.plus") { savingTemplatePage = entry }
                        .disabled(entry.pdfBackground != nil)
                    Menu("In contents", systemImage: "list.bullet.indent") {
                        Picker("In contents", selection: Binding(get: { entry.headingLevel ?? 0 }, set: { level in
                            var updated = entry
                            updated.heading = level == 0 ? nil : level
                            model.execute([.replacePage(updated)])
                        })) {
                            Text("Not listed").tag(0)
                            Text("Chapter").tag(1)
                            Text("Section").tag(2)
                        }
                    }
                    Button(entry.hasBookmark ? "Remove bookmark" : "Bookmark page",
                           systemImage: entry.hasBookmark ? "bookmark.slash" : "bookmark") {
                        var updated = entry
                        updated.bookmarked = !entry.hasBookmark
                        model.execute([.replacePage(updated)])
                    }
                    Divider()
                    Button("Move earlier", systemImage: "arrow.left") { model.execute([.movePage(entry.id, -1)]) }
                        .disabled(index == 0)
                    Button("Move later", systemImage: "arrow.right") { model.execute([.movePage(entry.id, 1)]) }
                        .disabled(index + 1 >= count)
                    Button("Move to the start", systemImage: "arrow.up.to.line") { movePagesToStart([entry.id]) }
                        .disabled(index == 0)
                    Button("Move to the end", systemImage: "arrow.down.to.line") { movePagesToEnd([entry.id]) }
                        .disabled(index + 1 >= count)
                    Button("Move to a notebook…", systemImage: "tray.and.arrow.up") { askWhereToSend([entry.id], fromOverview: false) }
                        .disabled(count < 2)
                    Button("Choose several pages…", systemImage: "checkmark.circle") {
                        closePanels(); sortingPages = true; sortingSelection = [entry.id]; overview = true
                    }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        let copy = entry.duplicated()
                        model.execute([.insertPage(copy, after: entry.id)])
                    }
                    Divider()
                    Button("Page settings", systemImage: "slider.horizontal.3") {
                        selectPage(entry.id)
                        closePanels()
                        editingPageSettings = true
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .grimoireTip("Page options", detail: entry.name)
            }
        }
        .padding(ReleaseAppearance.Spacing.small)
        .background(selected ? ReleaseAppearance.selection : Color.clear,
                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    var paperStyleBinding: Binding<NotebookPaperStyle> {
        Binding(get: { NotebookPaperStyle(stored: page.paperStyle) },
                set: { style in edit { $0.paperStyle = style.rawValue } })
    }

    enum PageSettingsScope: String, CaseIterable, Identifiable {
        case page = "This page", newPages = "New pages", view = "View"
        var id: Self { self }
        var explanation: String {
            switch self {
            case .page: "Changes affect this page. Existing marks keep their coordinates."
            case .newPages: "Defaults for pages you create next. Applying a finish to existing pages requires confirmation."
            case .view: "Layout and zoom for your workspace. These controls do not edit the paper."
            }
        }
    }

    enum PageSettingsDestination {
        case templates, saveTemplate, setups, guides, notebook, preferences
    }

    func leavePageSettings(for destination: PageSettingsDestination) {
        afterPageSettings = destination
        editingPageSettings = false
    }

    func finishPageSettings() {
        pageSettingsScope = .page
        pendingPageFormat = nil
        confirmNotebookFinish = false
        let destination = afterPageSettings
        afterPageSettings = nil
        switch destination {
        case .templates: choosingPageTemplate = true
        case .saveTemplate: savingTemplatePage = page
        case .setups: showingSetups = true
        case .guides: editingRuling = true
        case .notebook: notebookTools = true
        case .preferences: settingsCategory = .appearance; settingsOpen = true
        case nil: break
        }
    }

    private func changeDefaults(_ change: (inout DomainDocument) -> Void) {
        var document = model.document
        change(&document)
        model.execute([.restoreDocument(document)])
    }

    private var pageScopePicker: some View {
        Picker("Page settings category", selection: $pageSettingsScope) {
            ForEach(PageSettingsScope.allCases) { scope in Text(scope.rawValue).tag(scope) }
        }
        .accessibilityIdentifier("page.settings.scope")
    }

    var pageSettingsPanel: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        pageScopePicker.pickerStyle(.menu)
                    } else {
                        pageScopePicker.pickerStyle(.segmented)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, ReleaseAppearance.Spacing.control)
                Form {
                    Section {
                        Text(pageSettingsScope.explanation).manuscriptText(.subheadline).foregroundStyle(ReleaseAppearance.inkMuted)
                    }.listRowBackground(Color.clear)
                    switch pageSettingsScope {
                    case .page: currentPageControls
                    case .newPages: notebookDefaultsControls
                    case .view: pageViewControls
                    }
                }
                .id(pageSettingsScope)
                .scrollContentBackground(.hidden)
            }
            .grimoireSheetSurface()
            .navigationTitle("Page settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { editingPageSettings = false } }
            .confirmationDialog("Resize this page?", isPresented: Binding(
                get: { pendingPageFormat != nil }, set: { if !$0 { pendingPageFormat = nil } }),
                titleVisibility: .visible, presenting: pendingPageFormat) { format in
                Button("Resize page") { edit { target in format.apply(to: &target) } }
                Button("Cancel", role: .cancel) {}
            } message: { format in
                Text("Resize to \(format.size.rawValue) \(format.landscape ? "landscape" : "portrait")? Writing keeps its coordinates. A smaller page may hide content at the edges. Backgrounds can stretch. Undo restores the previous size.")
            }
        }
    }

    @ViewBuilder private var pageViewControls: some View {
        Section("Zoom") { notesZoomRow }
        if readingBookID != nil {
            Section("Book and notebook") { readingLayoutControls }
        }
        Section {
            Button("Interface and tool preferences", systemImage: "slider.horizontal.3") {
                leavePageSettings(for: .preferences)
            }
        } header: { Text("Personal preferences") } footer: {
            Text("Theme, floating tools and control placement are shared across your notebooks.")
        }
    }

    @ViewBuilder private var currentPageControls: some View {
        Section("This page") {
            TextField("Page name", text: Binding(get: { page.name }, set: { name in edit { $0.name = name } }))
            pageSizeMenu
                .disabled(page.pdfBackground != nil)
            if page.pdfBackground != nil {
                Text(page.scan != nil ? "Scanned pages keep the size of the scan." : "Imported PDF pages keep their original size.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            Toggle("Endless page", isOn: Binding(get: { page.kind == .infinite },
                set: { on in edit { $0.kind = on ? .infinite : .fixed } }))
                .disabled(page.pdfBackground != nil)
            Button("Calligraphy guides", systemImage: "ruler") { leavePageSettings(for: .guides) }
        }
        Section("Paper") {
            PaperStylePicker(selection: paperStyleBinding, spacing: page.guideSpacing, previewHeight: 84)
            if paperStyleBinding.wrappedValue != .blank { notesLineRow }
            PhotosPicker(selection: $pageTextureItem, matching: .images) {
                Label("Choose paper image", systemImage: "photo")
            }
            .disabled(page.scan != nil)
            .onChange(of: pageTextureItem) { _, item in
                guard let item else { return }
                pageTextureItem = nil
                loadNotebookImage(item, reference: false)
            }
            if page.paperBackground != nil {
                Button("Remove paper image", role: .destructive) { edit { $0.paperBackground = nil } }
            }
        }
        Section("Paper finish") {
            PaperFinishPicker(selection: PaperFinish(stored: page.paperFinish),
                              strength: GrainStrength(stored: page.grainPercent),
                              changeGrain: { strength in edit { $0.grainPercent = strength.rawValue } }) { finish in
                edit { $0.paperFinish = finish == .smooth ? nil : finish.rawValue }
                Haptics.selection()
            }
            if page.pdfBackground != nil || page.paperBackground != nil {
                Text("The PDF or paper image sits above the texture and may cover it.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
        Section("Templates and setups") {
            Button("New page from template", systemImage: "doc.richtext") { leavePageSettings(for: .templates) }
            Button("Save this page as a template", systemImage: "doc.badge.plus") { leavePageSettings(for: .saveTemplate) }
            DisclosureGroup("Paper templates") {
                paperTemplateControls
            }.onAppear { refreshPaperPresets() }
            setupLibraryButton
        }
        Section("More options") {
            Button("Reference, tracing and notebook tools", systemImage: "square.on.square") {
                leavePageSettings(for: .notebook)
            }
        }
        Section("Resolution") {
            Picker("PNG output profile", selection: Binding(get: { page.exportProfile ?? .sRGB },
                set: { profile in edit { $0.exportProfile = profile } })) {
                ForEach(PageExportProfile.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("DPI", selection: Binding(get: { page.effectiveDPI }, set: setPageDPI)) {
                ForEach(RasterLimits.supportedDPI, id: \.self) { Text("\($0)").tag($0) }
            }
            Text(page.rasterPixels.map { "\($0.width) × \($0.height) px" } ?? "Too large")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
        Section("Page order") {
            Button("Move page earlier") { movePage(-1) }.disabled(pageIndex == 0)
            Button("Move page later") { movePage(1) }.disabled(pageIndex + 1 == model.document.pages.count)
            Button("Duplicate page", action: duplicateCurrentPage)
            Button("Delete page", role: .destructive) { deleteCurrentPage() }.disabled(model.document.pages.count < 2)
        }
    }

    private var setupLibraryButton: some View {
        Button("Saved paper, guides and pens", systemImage: "books.vertical") { leavePageSettings(for: .setups) }
    }

    private var pageSizeMenu: some View {
        let current: NotebookPageFormat? = editingPageDefaults ? (model.document.newPageFormat ?? NotebookPageFormat()) : NotebookPageFormat.matching(page)
        let width = current?.dimensions.width ?? page.width
        let height = current?.dimensions.height ?? page.height
        return Menu {
            ForEach([false, true], id: \.self) { landscape in
                Section(landscape ? "Landscape" : "Portrait") {
                    ForEach(NotebookPageFormat.Size.allCases, id: \.self) { size in
                        let choice = NotebookPageFormat(size: size, landscape: landscape)
                        Button {
                            if editingPageDefaults {
                                changeDefaults { $0.newPageFormat = choice }
                            } else {
                                pendingPageFormat = choice
                            }
                        } label: {
                            if choice == current { Label(size.rawValue, systemImage: "checkmark") }
                            else { Text(size.rawValue) }
                        }.disabled(choice == current)
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Size and orientation", value: (current?.size.rawValue ?? "Custom") + (width > height ? " · Landscape" : " · Portrait"))
                Text("\(width / 72 * 25.4, specifier: "%.1f") × \(height / 72 * 25.4, specifier: "%.1f") mm")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }.frame(minHeight: 44)
        }
    }

    @ViewBuilder private var notebookDefaultsControls: some View {
        Section {
            TextField("Notebook name", text: Binding(get: { model.document.title },
                set: { model.execute([.renameDocument($0)]) }))
            pageSizeMenu
        } header: { Text("New pages") } footer: {
            Text("Add page uses these settings. Existing pages keep their size and paper. A template supplies its own layout.")
        }
        Section("Paper for new pages") {
            defaultPaperMenu
            if model.document.defaultSetup != nil {
                Text("New pages use the saved paper, guides and pen.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            } else if model.document.newPagePaper == nil {
                Text("New pages inherit the previous page’s pattern, spacing, image and guides.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            if let paper = model.document.newPagePaper, model.document.defaultSetup == nil {
                PaperStylePicker(selection: Binding(get: { NotebookPaperStyle(stored: paper.style) },
                    set: { style in changeDefaults { $0.newPagePaper = PaperPreset(style: style.rawValue, spacing: paper.spacing) } }),
                    spacing: paper.spacing ?? 32, previewHeight: 84)
                if NotebookPaperStyle(stored: paper.style) != .blank {
                    PaperSpacingPicker(spacing: Binding(get: { paper.spacing },
                        set: { value in changeDefaults { $0.newPagePaper = PaperPreset(style: paper.style, spacing: value) } }))
                }
            }
            setupLibraryButton
        }
        Section("Finish for new pages") {
            PaperFinishPicker(selection: PaperFinish(stored: model.document.paperFinish),
                              strength: GrainStrength(stored: model.document.grainPercent),
                              changeGrain: { strength in changeDefaults { $0.grainPercent = strength.rawValue } }) { finish in
                changeDefaults { $0.paperFinish = finish == .smooth ? nil : finish.rawValue }
                Haptics.selection()
            }
            Button("Apply finish and grain to all existing pages…") { confirmNotebookFinish = true }
                .confirmationDialog("Replace finish and grain on all \(model.document.pages.count) pages?",
                                    isPresented: $confirmNotebookFinish, titleVisibility: .visible) {
                    Button("Apply to all pages") { model.execute([.setPaperFinish(model.document.paperFinish)]) }
                    Button("Cancel", role: .cancel) {}
                }
        }
        bothSidesControls
    }

    private var bothSidesControls: some View {
        Section {
            Toggle("Writing shows through", isOn: Binding(
                get: { model.document.showsThrough == true },
                set: { on in changeDefaults { $0.showsThrough = on ? true : nil } }))
        } header: { Text("Both sides of the paper") } footer: {
            Text("For every page of this notebook. What is on the back of a leaf shows faintly and mirrored: pages 1 and 2 share a leaf, then 3 and 4. It shows less on Cotton and Kraft, never in Calm mode or with Increase Contrast, and in an export only if you ask for it.")
        }
    }

    private var defaultPaperMenu: some View {
        let document = model.document
        let source = document.defaultSetup?.name ?? (document.newPagePaper == nil ? "Previous page" : "Custom paper")
        return Menu {
            Button("Previous page") {
                changeDefaults { $0.defaultSetupID = nil; $0.newPagePaper = nil }
            }
            Button("Custom paper") {
                changeDefaults {
                    $0.defaultSetupID = nil
                    $0.newPagePaper = $0.newPagePaper ?? PaperPreset(style: page.paperStyle, spacing: page.guideSpacing)
                }
            }
            ForEach(document.setups ?? []) { setup in
                Button(setup.name) {
                    changeDefaults { $0.defaultSetupID = setup.id; $0.newPagePaper = nil }
                }
            }
        } label: {
            LabeledContent("Paper source", value: source).frame(minHeight: 44)
        }
    }

    /// Deletes at once and offers Undo, rather than asking first.
    func deleteCurrentPage() {
        guard model.document.pages.count > 1 else { return }
        let number = pageIndex + 1
        model.execute([.removePage(page.id)])
        editingPageSettings = false
        Haptics.tap()
        showToast("Page \(number) deleted", symbol: "trash") { model.undo() }
    }

    func deleteLayer(_ id: UUID) {
        let name = LayerTree.find(page.layers, id)?.name ?? "Layer"
        model.execute([.removeLayer(page.id, id)])
        if selected == id { selected = nil }
        soloLayer = nil
        Haptics.tap()
        showToast("“" + name + "” deleted", symbol: "trash") { model.undo() }
    }

    func setPageDPI(_ value: Int) {
        var candidate = page
        candidate.printDPI = value
        if candidate.rasterPixels != nil {
            model.execute([.replacePage(candidate)])
        } else {
            model.status = "Page exceeds raster resolution limit."
        }
    }

    func duplicateCurrentPage() {
        let copy = page.duplicated()
        model.execute([.insertPage(copy, after: page.id), .selectPage(copy.id)])
        editingPageSettings = false
    }

    func refreshPaperPresets() {
        do {
            paperPresets = try AssetLibrary(notebooks: model.root).load().filter { $0.paperPreset != nil }
        } catch {
            paperMessage = error.localizedDescription
        }
    }

    func movePage(_ delta:Int){model.execute([.movePage(page.id,delta)])}
    func cloneLayer(_ layer:DomainLayer)->DomainLayer{layer.cloned()}
    func layerIcon(_ kind:DomainLayerKind)->String {
        switch kind {case .vectorInk:return "pencil.line";case .raster:return "paintbrush.pointed";case .ink:return "pencil.line";case .image:return "photo";case .text:return "textformat";case .geometry:return "square.on.circle";case .vector:return "scribble";case .group:return "folder"}
    }
    /// Image layers are adjusted in place; ink and vector layers are flattened first, at page resolution.
    func adjustColours(_ layer: DomainLayer) {
        adjustmentOriginal = layer
        if layer.kind == .image { adjustmentLayer = layer; return }
        guard let flat = LayerEffectRendering.flatten(layer, page: page) else {
            layerActionMessage = "This layer could not be prepared for color adjustment."
            return
        }
        adjustmentLayer = flat
    }
    func flattenLayer(_ id:UUID){
        guard let original=LayerTree.find(page.layers,id),original.assetID == nil,let flat=LayerEffectRendering.flatten(original,page:page) else{layerActionMessage="Flattening failed. Original artwork was not changed.";return}
        edit{p in LayerTree.edit(&p.layers,id){$0=flat}};selected=id;soloLayer=nil;clearLasso()
    }
    func updateLayer(_ id: UUID, _ change: (inout DomainLayer) -> Void) {
        edit { page in
            LayerTree.edit(&page.layers, id) { original in
                var updated = original
                change(&updated)
                if original.assetID != nil, updated.assetID != nil,
                   updated.payload != original.payload || updated.kind != original.kind {
                    model.status = "Make this linked asset independent to edit its content."
                    return
                }
                original = updated
            }
        }
    }
    func reorderLayer(_ id:UUID,_ delta:Int){edit{p in LayerTree.reorder(&p.layers,id:id,delta:delta)}}
    func duplicateLayer(_ id:UUID){guard let l=LayerTree.find(page.layers,id) else{return};var copy=cloneLayer(l);copy.name += " copy";edit{p in LayerTree.siblings(&p.layers,id){$0.insert(copy,at:$1+1)}};selected=copy.id}
    func toggleLayerSelection(_ id:UUID){if !selectedLayers.insert(id).inserted{selectedLayers.remove(id)}}
    func bulkVisibility(_ visible:Bool){let ids=selectedLayers;edit{p in for id in ids{LayerTree.edit(&p.layers,id){$0.visible=visible}}}}
    func groupSelected(){var p=page;let id=UUID();guard LayerTree.group(&p.layers,ids:selectedLayers,id:id) else{layerActionMessage="Select adjacent layers in the same group, including complete clipping chains, to preserve stacking order.";return};model.execute([.replacePage(p)]);selectingLayers=false;selectedLayers=[];selected=id}
    func ungroup(_ id:UUID){var p=page;guard LayerTree.ungroup(&p.layers,id:id) else{layerActionMessage="Ungroup requires a visible group at 100% opacity, with no mask, transform, blend mode or layer clipped to it.";return};model.execute([.replacePage(p)]);selected=nil}
    func mergeDown(_ id:UUID){var p=page;do{let result=try LayerTree.mergeDown(&p.layers,id:id);model.execute([.replacePage(p)]);selected=result}catch{layerActionMessage="Merge down requires two adjacent layers of the same vector type with no masks, transforms, linked assets or dependent clipping layers."}}
    func moveLayerBetweenGroups(_ id: UUID, destination: LayerTree.GroupMove) -> Bool {
        var updated = page
        guard LayerTree.moveBetweenGroups(&updated.layers, id: id, destination: destination) else {
            layerActionMessage = "This move would change a clipping base or place a group inside its own clipping chain."
            return false
        }
        model.execute([.replacePage(updated)])
        if case .into(let groupID) = destination {
            collapsedGroups = collapsedGroups.filter { id in
                guard id != groupID else { return false }
                return !LayerTree.contains(LayerTree.find(updated.layers, id)?.children ?? [], groupID)
            }
        }
        return true
    }

    func dropLayer(_ items: [String], onto target: DomainLayer) -> Bool {
        guard let raw = items.first, let id = UUID(uuidString: raw), id != target.id,
              LayerTree.contains(page.layers, id) else { return false }
        var updated = page
        if LayerTree.move(&updated.layers, from: id, to: target.id) {
            model.execute([.replacePage(updated)])
            return true
        }
        guard target.kind == .group else { return false }
        return moveLayerBetweenGroups(id, destination: .into(target.id))
    }

    @ViewBuilder
    func groupMoveActions(_ row: LayerTree.Row, groups: [LayerTree.Row]) -> some View {
        let destinations = groups.filter { group in
            group.id != row.id && group.id != row.parent && !LayerTree.contains(row.layer.children, group.id)
        }
        if !destinations.isEmpty {
            Menu {
                ForEach(destinations) { group in
                    Button(group.layer.name) {
                        _ = moveLayerBetweenGroups(row.id, destination: .into(group.id))
                    }
                }
            } label: {
                Label("Move into group", systemImage: "folder.badge.plus")
            }
        }
        if let parent = row.parent {
            Button("Move out of group", systemImage: "arrow.up.left") {
                _ = moveLayerBetweenGroups(row.id, destination: .outOf(parent))
            }
        }
    }

    /// Small status badges, as in a painting app's layer docker: blend mode, clipping, masks,
    /// locked transparency, linked asset and isolation. Only what applies is shown.
    @ViewBuilder
    func layerBadges(_ layer: DomainLayer) -> some View {
        let blend = LayerBlend.resolve(layer.blendMode)
        let showsBlend = blend != nil && blend != .normal
        let masked = layer.maskPNG != nil || layer.vectorMask != nil
        if showsBlend || layer.clippedToBelow == true || masked || layer.alphaLocked == true
            || layer.assetID != nil || soloLayer == layer.id {
            HStack(spacing: 4) {
                if let blend, showsBlend { layerBadge(blend.title, symbol: "circle.lefthalf.filled") }
                if layer.clippedToBelow == true { layerBadge("Clipped", symbol: "arrow.turn.down.right") }
                if masked { layerBadge("Mask", symbol: "rectangle.inset.filled") }
                if layer.alphaLocked == true { layerBadge("Alpha lock", symbol: "lock.fill") }
                if layer.assetID != nil { layerBadge("Linked", symbol: "link") }
                if soloLayer == layer.id { layerBadge("Isolated", symbol: "eye.circle") }
            }
        }
    }

    func layerBadge(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .manuscriptText(.caption).fontWeight(.medium)
            .foregroundStyle(ReleaseAppearance.accent)
            .padding(.horizontal, ReleaseAppearance.Spacing.small).padding(.vertical, ReleaseAppearance.Spacing.small)
            .background(ReleaseAppearance.selection, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }

    func layerRow(_ row: LayerTree.Row, groups: [LayerTree.Row]) -> some View {
        let layer = row.layer
        let highlighted = selectingLayers ? selectedLayers.contains(layer.id) : active == layer.id
        let collapsed = collapsedGroups.contains(layer.id)

        return HStack(spacing: 2) {
            if layer.kind == .group {
                Button {
                    if !collapsedGroups.insert(layer.id).inserted { collapsedGroups.remove(layer.id) }
                } label: {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down").manuscriptText(.caption)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).grimoireTip(collapsed ? "Expand group" : "Collapse group", detail: layer.name)
            }
            Button { updateLayer(layer.id) { $0.visible.toggle() } } label: {
                Image(systemName: layer.visible ? "eye" : "eye.slash")
                    .foregroundStyle(layer.visible ? ReleaseAppearance.ink : ReleaseAppearance.inkMuted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .grimoireTip(layer.visible ? "Hide layer" : "Show layer", detail: layer.name)
                .accessibilityValue(layer.visible ? "Visible" : "Hidden")
                .onLongPressGesture { soloLayer = soloLayer == layer.id ? nil : layer.id }
                // The long press has a named VoiceOver and Switch Control equivalent.
                .accessibilityAction(named: soloLayer == layer.id ? "Show all layers" : "Show only this layer") {
                    soloLayer = soloLayer == layer.id ? nil : layer.id
                }
            Button {
                if selectingLayers {
                    toggleLayerSelection(layer.id)
                } else {
                    selected = layer.id
                    if layer.brushDefinition == nil { smudgeInk = false }
                }
            } label: {
                HStack(spacing: 6) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        ReleaseLayerThumbnail(page: page, layer: layer)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(layer.name).manuscriptText(.subheadline).fontWeight(highlighted ? .semibold : .regular)
                            .lineLimit(3)
                        let detail = layer.opacity < 0.995
                            ? layer.representation + " · \(Int((layer.opacity * 100).rounded()))%" : layer.representation
                        Text(detail).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                        layerBadges(layer)
                    }
                    // Hidden layers read as hidden at a glance.
                    .opacity(layer.visible ? 1 : 0.5)
                    Spacer(minLength: 0)
                    if highlighted {
                        Image(systemName: selectingLayers ? "checkmark.circle.fill" : "checkmark")
                            .foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(highlighted ? .isSelected : [])

            Menu {
                Button("Properties", systemImage: "slider.horizontal.3") {
                    selected = layer.id
                    layerDetails = true
                }
                if layer.assetID == nil && layer.kind != .group && layer.kind != .text {
                    Button("Adjust colors…", systemImage: "camera.filters") { adjustColours(layer) }
                }
                Divider()
                Button("Fill…", systemImage: "drop.fill") {
                    fillReference = layer
                }.disabled(!layer.visible || layer.clippedToBelow == true || layer.kind == .group)
                Button("Paint mask", systemImage: "rectangle.inset.filled") {
                    selected = layer.id
                    maskEditor = layer
                }
                Button(layer.clippedToBelow == true ? "Release clipping mask" : "Clip to layer below",
                       systemImage: "arrow.turn.down.right") {
                    updateLayer(layer.id) { $0.clippedToBelow = layer.clippedToBelow != true }
                }.disabled(layer.clippedToBelow != true && !LayerEffects.canClip(page.layers, id: layer.id))
                Divider()
                Button("Duplicate", systemImage: "plus.square.on.square") { duplicateLayer(layer.id) }
                Button(soloLayer == layer.id ? "Exit isolation" : "Isolate", systemImage: "eye.circle") {
                    soloLayer = soloLayer == layer.id ? nil : layer.id
                }
                if layer.kind == .group { Button("Ungroup", systemImage: "folder") { ungroup(layer.id) } }
                if layer.kind == .vectorInk || layer.kind == .vector {
                    Button("Merge down (vector)", systemImage: "square.stack") { mergeDown(layer.id) }
                }
                if layer.assetID != nil {
                    Button("Make independent", systemImage: "link.badge.minus") { updateLayer(layer.id) { $0.detachAsset() } }
                }
                Divider()
                groupMoveActions(row, groups: groups)
                Button("Move up", systemImage: "arrow.up") { reorderLayer(layer.id, 1) }
                Button("Move down", systemImage: "arrow.down") { reorderLayer(layer.id, -1) }
                Divider()
                Button("Flatten to image", systemImage: "square.stack.3d.down.right", role: .destructive) {
                    flatteningLayer = layer.id
                }.disabled(layer.assetID != nil)
                Button("Delete", systemImage: "trash", role: .destructive) { deleteLayer(layer.id) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
            }.grimoireTip("Layer actions", detail: layer.name)
        }.padding(.vertical, ReleaseAppearance.Spacing.small)
            .padding(.leading, CGFloat(min(row.depth, 3)) * 12)
            .background(highlighted ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .overlay(alignment: .leading) {
                // Layers inside a group hang from a thin guide, like a folder tree.
                if row.depth > 0 {
                    RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                        .fill(ReleaseAppearance.accent.opacity(0.35))
                        .frame(width: 2)
                        .padding(.vertical, ReleaseAppearance.Spacing.small)
                        .padding(.leading, CGFloat(min(row.depth, 3)) * 12 - 6)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if highlighted {
                    RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.accent.opacity(0.6), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .onDrag { layerDragProvider(layer) }
            .dropDestination(for: String.self) { items, _ in dropLayer(items, onto: layer) }
    }

    var paletteLayersButton: some View {
        tool("square.stack", layers ? "Hide layers" : "Show layers", active: layers, action: toggleLayers)
            .accessibilityValue(currentLayer?.name ?? "No active layer")
    }

    var layerPanelHeader: some View {
        HStack(spacing: 2) {
            ReleasePanelTitle(title: "Layers", symbol: "square.stack")
            Spacer(minLength: 4)
            Button {
                selectingLayers.toggle()
                selectedLayers = []
            } label: {
                Text(selectingLayers ? "Cancel" : "Select").manuscriptText(.subheadline).frame(minWidth: 44, minHeight: 44)
            }
            layerAddMenu
            tool("xmark", "Close layers") { closePanels() }
                .keyboardShortcut(.cancelAction)
        }.buttonStyle(.plain).padding(.horizontal, ReleaseAppearance.Spacing.panel)
    }

    var layerAddMenu: some View {
        Menu {
            Section("Add layer") {
            Button("Drawing", systemImage: "paintbrush") { add(.raster) }
            Button("Vector ink", systemImage: "pencil.line") { add(.vectorInk) }
            Button("PencilKit handwriting", systemImage: "scribble") { add(.ink) }
            Button("Image", systemImage: "photo") { add(.image); layerDetails = true }
            Button("Text", systemImage: "textformat") { add(.text) }
            Button("Geometry", systemImage: "square.on.circle") { add(.geometry); layerDetails = true }
            Button("Group", systemImage: "folder.badge.plus") { add(.group) }
            }
            Section("Panel") {
                Toggle("Dock on wide screens", isOn: $dockLayersInLandscape)
            }
        } label: {
            Image(systemName: "plus").frame(width: 44, height: 44)
        }.grimoireTip("Add layer")
    }

    var layerPanel:some View {
        let groups = LayerTree.rows(page.layers).filter { $0.layer.kind == .group }
        return VStack(alignment:.leading,spacing:0){
            layerPanelHeader
            Divider()
            if soloLayer != nil {Button("Exit layer isolation",systemImage:"eye.circle"){soloLayer=nil}.manuscriptText(.caption).padding(ReleaseAppearance.Spacing.control)}
            ScrollView {VStack(spacing:4){
                ForEach(LayerTree.rows(page.layers, collapsed: collapsedGroups)) { row in
                    layerRow(row, groups: groups)
                }
                HStack{Image(systemName:"doc");Text("Paper");Spacer();Image(systemName:"lock.fill").manuscriptText(.caption)}.manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted).padding(ReleaseAppearance.Spacing.panel)
            }.padding(ReleaseAppearance.Spacing.control)}
            if selectingLayers {
                Divider();HStack{Text("\(selectedLayers.count) selected").manuscriptText(.caption);Spacer();Button("Group"){groupSelected()}.disabled(selectedLayers.count<2);Button("Show"){bulkVisibility(true)};Button("Hide"){bulkVisibility(false)}}.manuscriptText(.subheadline).padding(ReleaseAppearance.Spacing.panel).disabled(selectedLayers.isEmpty)
            }else if let l=currentLayer {
                Divider()
                DisclosureGroup("Layer properties",isExpanded:$layerDetails){ScrollView{VStack(alignment:.leading,spacing:10){
                    linkedAssetStatus(l); TextField("Layer name",text:Binding(get:{currentLayer?.name ?? l.name},set:{v in updateLayer(l.id){$0.name=v}})).textFieldStyle(.roundedBorder)
                    HStack{Text("Opacity");Spacer();Text("\(Int(l.opacity*100))%").monospacedDigit()}.manuscriptText(.caption)
                    Slider(value:Binding(get:{currentLayer?.opacity ?? l.opacity},set:{v in updateLayer(l.id){$0.opacity=v}}),in:0...1).accessibilityLabel(Text("Opacity"))
                    Picker("Blend mode",selection:Binding(get:{LayerBlend.resolve(currentLayer?.blendMode) ?? .normal},set:{mode in updateLayer(l.id){$0.blendMode=mode.rawValue}})){ForEach(LayerBlend.allCases,id:\.self){mode in Text(mode.title).tag(mode)}}
                    Toggle("Clip to layer below",isOn:Binding(get:{currentLayer?.clippedToBelow == true},set:{v in updateLayer(l.id){$0.clippedToBelow=v}})).disabled(l.clippedToBelow != true && !LayerEffects.canClip(page.layers,id:l.id))
                    if LayerEffects.needsComposite(page.layers){Text("Blend and clipping preview settles after Pencil lift. Drawing remains responsive.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)}
                    if l.kind == .raster && l.brushDefinition != nil {Toggle("Alpha lock",isOn:Binding(get:{currentLayer?.alphaLocked == true},set:{v in updateLayer(l.id){$0.alphaLocked=v}}));if l.alphaLocked == true {Text("Paint and smudge preserve existing transparency. Erasing is disabled.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)}}
                    if l.kind == .group {Text("Group changes affect all child layers. Select a child to draw, or use + to add to this group.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)}
                    Group {Button("Paint mask"){maskEditor=l};PhotosPicker(l.maskPNG == nil ? "Import grayscale mask" : "Replace grayscale mask",selection:$maskPhoto,matching:.images);if l.maskPNG != nil {Button("Remove mask",role:.destructive){updateLayer(l.id){$0.maskPNG=nil}}};Text("White reveals, black hides; mask fills the layer.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)}
                    VectorMaskControls(mask:l.vectorMask,onChange:{mask in updateLayer(l.id){$0.vectorMask=mask}})
                    if l.kind == .text {
                        Button(l.textBox == nil ? "Make a text box…" : "Edit text box…", systemImage: "textformat") {
                            editingTextBox = TextBoxEditTarget(pageID: page.id, layerID: l.id)
                        }
                        .buttonStyle(.bordered)
                    }
                    if l.kind == .geometry {geometryControls(l)}
                    if l.kind == .image {PhotosPicker("Choose image",selection:$photo,matching:.images)}
                }.padding(.vertical,ReleaseAppearance.Spacing.control)}.frame(maxHeight:300)}.padding(ReleaseAppearance.Spacing.panel)
            }
        }
        .accessibilityAction(.escape) { closePanels() }
        .alert("Layer action",isPresented:Binding(get:{layerActionMessage != nil},set:{if !$0{layerActionMessage=nil}})){Button("OK",role:.cancel){layerActionMessage=nil}}message:{Text(layerActionMessage ?? "")}
        .confirmationDialog("Flatten to image?",isPresented:Binding(get:{flatteningLayer != nil},set:{if !$0{flatteningLayer=nil}}),titleVisibility:.visible){Button("Flatten at page DPI",role:.destructive){if let id=flatteningLayer{flattenLayer(id)};flatteningLayer=nil};Button("Cancel",role:.cancel){flatteningLayer=nil}}message:{Text("Replaces this layer or group with a transparent bitmap at the page resolution. Vector and brush editability will be lost in this layer. Content outside the local page bounds is cropped. Undo restores the original.")}
        .onChange(of:maskPhoto){_,item in guard let item,let lid=active else{return};let pid=page.id,did=model.document.id;Task{if let data=try? await item.loadTransferable(type:Data.self),let mask=LayerMaskImage.make(data),model.document.id==did,let source=model.document.pages.first(where:{$0.id==pid}),LayerTree.contains(source.layers,lid){var updated=source;LayerTree.edit(&updated.layers,lid){$0.maskPNG=mask};model.execute([.replacePage(updated)])}else{model.status="Mask import failed or the source page changed"};maskPhoto=nil}}
        .onChange(of:photo){_,item in let pid=page.id;let lid=active;Task{if let d=try? await item?.loadTransferable(type:Data.self),let image=UIImage(data:d),let data=image.pngData(),page.id==pid{if let lid{updateLayer(lid){$0.payload=data}}}}}
    }
}
