import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Settings, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var releaseSettings: some View {
        NavigationStack {
            GeometryReader { geometry in
                let sidebar = geometry.size.width >= 630 && !dynamicTypeSize.isAccessibilitySize
                HStack(spacing: 0) {
                    if sidebar {
                        settingsSidebar
                        Divider().overlay(ReleaseAppearance.border)
                    }
                    VStack(spacing: 0) {
                        if !sidebar {
                            Picker("Settings category", selection: $settingsCategory) {
                                ForEach(SettingsCategory.allCases) { item in
                                    Label(item.rawValue, systemImage: item.symbol).tag(item)
                                }
                            }
                            .accessibilityIdentifier("Settings category")
                            .padding(ReleaseAppearance.Spacing.control)
                        }
                        settingsForm
                    }
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface()
            .tint(ReleaseAppearance.accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { settingsOpen = false }.fontWeight(.semibold) }
        }
    }

    var settingsSidebar: some View {
        ScrollView {
            VStack(spacing: ReleaseAppearance.Spacing.control) {
                ForEach(SettingsCategory.allCases) { category in
                    Button { settingsCategory = category } label: {
                        Label {
                            Text(category.rawValue)
                        } icon: {
                            Image(systemName: category.symbol)
                                .foregroundStyle(settingsCategory == category ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                                .frame(width: 24)
                        }
                            .manuscriptText(.subheadline).fontWeight(settingsCategory == category ? .semibold : .regular)
                            .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
                            .background(settingsCategory == category ? ReleaseAppearance.selection : Color.clear,
                                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    }.buttonStyle(.plain).accessibilityAddTraits(settingsCategory == category ? .isSelected : [])
                }
            }.padding(ReleaseAppearance.Spacing.panel)
        }.frame(width: 211).background(ReleaseAppearance.chrome)
    }

    var settingsForm: some View {
        Form {
            Text(settingsCategory.rawValue).manuscriptText(.display)
                .accessibilityAddTraits(.isHeader).listRowBackground(Color.clear)
            switch settingsCategory {
            case .appearance: appearanceSettings
            case .drawing: drawingSettings.listRowBackground(ReleaseAppearance.panel)
            case .pencil: pencilSettings
            case .organising: organisingSettings
            case .notebook: notebookSettings
            case .storage: storageSettings
            case .about: aboutSettings
            case .help: helpSettings
            }
        }.scrollContentBackground(.hidden)
            .frame(maxWidth: 830)
            .frame(maxWidth: .infinity)
    }

    /// The guide to where everything is and how it works (E17), searchable by the words on screen.
    @ViewBuilder var helpSettings: some View {
        Section {
            TextField("Search help", text: $helpQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Search help")
        } footer: {
            Text("Type what you are looking for, such as eraser, backup or page number.").manuscriptNote()
        }
        .listRowBackground(ReleaseAppearance.panel)
        if helpQuery.trimmingCharacters(in: .whitespaces).isEmpty {
            // First in Help, so a newcomer finds it without scrolling past the topics (KAN-7).
            Section {
                Button {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingTour = true }
                } label: {
                    Label("Take the tour", systemImage: "signpost.right")
                }
            } footer: {
                Text("A step-by-step walk through the main features. It picks up where you left it.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                ForEach(HelpGuide.topics) { topic in
                    NavigationLink {
                        HelpTopicView(topic: topic)
                    } label: {
                        Label(topic.title, systemImage: topic.symbol)
                    }
                }
                NavigationLink {
                    GestureCheatSheet()
                } label: {
                    Label("Gesture cheat sheet", systemImage: "list.bullet.rectangle")
                }
                NavigationLink {
                    WhatsNewList()
                } label: {
                    Label("What's new", systemImage: "sparkles")
                }
            }
            .listRowBackground(ReleaseAppearance.panel)
        } else {
            let found = HelpGuide.matches(helpQuery)
            Section {
                if found.isEmpty {
                    Text("Nothing matches. Try another word, or browse the topics.").foregroundStyle(ReleaseAppearance.inkMuted)
                }
                ForEach(found, id: \.item.id) { hit in
                    HelpItemRow(item: hit.item)
                }
            } header: {
                Text(found.count == 1 ? "1 result" : "\(found.count) results").rubricHeading()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

    var appearanceSettings: some View {
        Group {
            ManuscriptSection("Theme") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: ReleaseAppearance.Spacing.panel) {
                        themeTile("System", limited: true)
                        themeTile("Light", limited: true)
                        themeTile("Dark", limited: true)
                    }
                    VStack(spacing: ReleaseAppearance.Spacing.control) {
                        themeTile("System")
                        themeTile("Light")
                        themeTile("Dark")
                    }
                }
            }.listRowBackground(ReleaseAppearance.panel)
            ManuscriptSection("Workspace") {
                Toggle("Floating tools", isOn: $floatingTools)
                Toggle("Hide tools while writing", isOn: $hideToolsWhileWriting)
                Toggle("Vertical drawing controls", isOn: $showSidebar)
                Toggle("Right-hand sidebar", isOn: $rightControls)
                Toggle("Haptic feedback", isOn: $hapticsEnabled)
                Button("Center the drawing sidebar") { sidebarPosition = 0.5 }
                Toggle("Hover descriptions", isOn: $hoverHelpEnabled)
                LabeledContent("Menu opacity", value: effectiveMenuOpacity.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
                Slider(value: menuOpacityBinding, in: ToolInteraction.minimumMenuOpacity...1, step: 0.01)
                    .grimoireTip("Menu opacity").disabled(reduceTransparency)
                Button("Reset menu opacity") { menuOpacity = ToolInteraction.defaultMenuOpacity }
                    .disabled(reduceTransparency)
                if reduceTransparency {
                    Text("Reduce Transparency is enabled in iPad settings.").manuscriptNote(.caption)
                }
            }.listRowBackground(ReleaseAppearance.panel)
        }
    }

    func themeTile(_ label: String, limited: Bool = false) -> some View {
        Button { appearance = label } label: {
            VStack(spacing: ReleaseAppearance.Spacing.control) {
                HStack(spacing: 0) {
                    Rectangle().fill(label == "Dark" ? Color(white: 0.19) : ReleaseAppearance.paper) // content color
                    if label == "System" { Rectangle().fill(Color(white: 0.19)) } // content color
                }
                .frame(height: 36)
                .overlay(alignment: .topLeading) {
                    Capsule().fill(ReleaseAppearance.accent)
                        .frame(width: 20, height: 7).padding(ReleaseAppearance.Spacing.control)
                }
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .accessibilityHidden(true)
                Text(label).manuscriptText(.subheadline).fontWeight(.medium)
            }.padding(ReleaseAppearance.Spacing.control)
                .frame(minWidth: limited ? 90 : 0, maxWidth: .infinity)
                .background(appearance == label ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                            in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                .overlay {
                    if appearance == label {
                        RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                            .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                    }
                }
        }.buttonStyle(.plain).accessibilityAddTraits(appearance == label ? .isSelected : [])
    }

    var pencilSettings: some View {
        Group {
            Section {
                Picker("Pressure", selection: $globalPressure) {
                    Text("Very light").tag(0.65)
                    Text("Light").tag(0.8)
                    Text("Neutral").tag(1.0)
                    Text("Firm").tag(1.3)
                    Text("Very firm").tag(1.6)
                    if !PressureCalibration.choices.contains(where: { abs($0.gamma - globalPressure) < 0.001 }) {
                        Text("My hand").tag(globalPressure)
                    }
                }
                NavigationLink("Find my pressure") {
                    PressureCalibrationView(current: globalPressure) { globalPressure = $0 }
                }
                Picker("Squeeze", selection: $squeezeAction) {
                    ForEach(["Colors", "Brushes", "Eraser", "Undo", "Quick actions"], id: \.self) { Text($0) }
                }
                Toggle("Pencil cursor (hover and contact)", isOn: $hoverOutline)
                Toggle("Circle and hold to select", isOn: $circleSelect)
            } header: {
                Text("Apple Pencil").rubricHeading()
            } footer: {
                Text("Pressure sets how hard you press for a full-width line; Find my pressure sets it from your own writing. The cursor shows the brush size under the tip. Circle and hold: draw a large closed loop with the pen, lift, then hold the Pencil inside it to select what it encloses. Not with the broad nib.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Picker("Menu for", selection: $editingPencilContext) {
                    ForEach(PencilContext.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                ForEach(0..<PencilQuickMenu.defaults.count, id: \.self) { index in
                    Picker("Slot \(index + 1)", selection: slotBinding(index)) {
                        ForEach(PencilShortcut.allCases) { action in
                            Label(action.rawValue, systemImage: action.symbol).tag(action)
                        }
                    }
                }
                Button("Reset \(editingPencilContext.rawValue.lowercased()) shortcuts") {
                    setSqueezeSlots(editingPencilContext, PencilQuickMenu.encode(editingPencilContext.defaults))
                }
            } header: {
                Text("Squeeze shortcuts").rubricHeading()
            } footer: {
                Text("Squeeze while hovering over the canvas to open quick actions at the Pencil tip. Writing, drawing and reading a book each have their own six.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Picker("Roll while squeezing", selection: $squeezeDial) {
                    ForEach(["Brush size", "Undo history", "Off"], id: \.self) { Text($0) }
                }
                Toggle("Sweep sideways while squeezing to turn the page", isOn: $squeezeFlick)
            } header: {
                Text("Squeeze and hold").rubricHeading()
            } footer: {
                Text("Keep squeezing and roll the Pencil to step through the choice, or sweep sideways to turn the page.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Hold the Pencil flat to see the guides", isOn: $flatPencilGuides)
                Toggle("Preview quotes and index rows on hover", isOn: $hoverPreviews)
                Toggle("Air gestures held high over the page", isOn: $airGestures)
            } header: {
                Text("Hover").rubricHeading()
            } footer: {
                Text("Hold the Pencil flat to show the guides. Hover over a quote or an index row to preview it. Air gestures work only held high above the page.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                NavigationLink {
                    PencilPracticeView(sigils: SigilLibrary(notebooks: model.root).load())
                } label: {
                    Label("Pencil practice", systemImage: "applepencil.and.scribble")
                }
                NavigationLink {
                    GestureCheatSheet()
                } label: {
                    Label("Gesture cheat sheet", systemImage: "list.bullet.rectangle")
                }
            } header: {
                Text("Practice").rubricHeading()
            } footer: {
                Text("Practice shows what each gesture did, with its sensitivity. The cheat sheet lists them all.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Shortcut strokes and sigils…", systemImage: "scribble.variable") {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { editingSigils = true }
                }
            } header: {
                Text("Draw a command").rubricHeading()
            } footer: {
                Text("In command mode one stroke runs a command, such as a square for a checkbox. Add your own sigils too.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Picker("While writing", selection: $doubleTapWrite) {
                    ForEach(Self.doubleTapChoices, id: \.self) { Text($0) }
                }
                Picker("While drawing", selection: $doubleTapDraw) {
                    ForEach(Self.doubleTapChoices, id: \.self) { Text($0) }
                }
            } header: {
                Text("Double-tap").rubricHeading()
            }.listRowBackground(ReleaseAppearance.panel)
        }
    }

    var notebookSettings: some View {
        Section {
            Toggle("Page thumbnail rail", isOn: $showPageRail)
            Toggle("Continuous scrolling", isOn: Binding(get: { continuous }, set: { value in
                if value != continuous { toggleContinuous() }
            }))
            LabeledContent("New page size", value: "A4")
            LabeledContent("Default resolution", value: "300 DPI")
            Toggle("Ribbon bookmark", isOn: $showRibbon)
            Toggle("Page edges", isOn: $showPageEdges)
            Toggle("Open the cover", isOn: $coverOpening)
        } header: {
            Text("Layout").rubricHeading()
        } footer: {
            Text("Reduce Motion skips the cover.").manuscriptNote()
        }.listRowBackground(ReleaseAppearance.panel)
    }

    @ViewBuilder var storageSettings: some View {
        ManuscriptSection("Backups", footer: "To save a single copy by hand, use the Notebook menu › Backup and restore.") {
            AutomaticBackupLink { model.save() }
        }
        ManuscriptSection("Archive", footer: "Your whole library in one ZIP that other apps can read.") {
            NavigationLink {
                LibraryArchiveView(library: model.root, save: { model.save() })
            } label: {
                Label("Export everything", systemImage: "archivebox")
            }
        }
        Section {
            Text(model.status).foregroundStyle(ReleaseAppearance.inkMuted)
            LabeledContent("Free on this iPad", value: model.availableCapacity.map(StorageGuard.size) ?? "Unknown")
            if let warning = StorageGuard.warning(available: model.availableCapacity, for: .save) {
                Label(warning, systemImage: "externaldrive.badge.exclamationmark").foregroundStyle(ReleaseAppearance.accent)
            }
            NavigationLink {
                StorageView(model: model)
            } label: {
                Label("What takes space", systemImage: "chart.bar.doc.horizontal")
            }
            Button("Save now", systemImage: "checkmark.circle") { model.save() }
            Button("Clean unused page files", systemImage: "internaldrive") { model.cleanStorage() }
        } header: {
            Text("On this iPad").rubricHeading()
        } footer: {
            Text("Export is in the Notebook menu. Grimoire warns before saving, importing or backing up when this iPad is nearly full.").manuscriptNote()
        }.listRowBackground(ReleaseAppearance.panel)
    }

    var diagnosticSummary: DiagnosticSummary {
        let info = Bundle.main.infoDictionary ?? [:]
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let trash = (try? NotebookTrash(notebooks: model.root).titles().count) ?? 0
        return DiagnosticSummary(
            version: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?",
            system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            device: machine.isEmpty ? UIDevice.current.model : machine,
            notebooks: model.books.count, recentlyDeleted: trash,
            libraryBytes: libraryBytes ?? 0)
    }

    var aboutSettings: some View {
        let summary = diagnosticSummary
        return Group {
            Section {
                LabeledContent("Version", value: "\(summary.version) (\(summary.build))")
                LabeledContent("iPadOS", value: summary.system)
                LabeledContent("Library on this iPad", value: libraryBytes.map(DiagnosticSummary.size) ?? "Measuring…")
            } header: {
                Text("Grimoire").rubricHeading()
            } footer: {
                Text("Notebooks, brushes and settings stay on this iPad. Grimoire has no account and sends nothing over the network.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                NavigationLink {
                    DeviceBenchmarkView(header: summary.text)
                } label: {
                    Label("Performance benchmark", systemImage: "stopwatch")
                }
                NavigationLink {
                    SmoothnessCheckView(header: summary.text) { settingsOpen = false }
                } label: {
                    Label("Smoothness check", systemImage: "waveform.path.ecg")
                }
                NavigationLink {
                    PencilCheckView(header: summary.text)
                } label: {
                    Label("Apple Pencil check", systemImage: "applepencil")
                }
            } header: {
                Text("Performance").rubricHeading()
            } footer: {
                Text("Times saving, opening, drawing and reading, and what this iPad's Pencil reports, so builds can be compared.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Copy diagnostic summary", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = summary.text
                    model.status = "Diagnostic summary copied"
                }
            } header: {
                Text("Report a problem").rubricHeading()
            } footer: {
                Text("Take a screenshot and choose Share Beta Feedback. The summary has no titles or notes; paste it into your report.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Create drawing test notebook", systemImage: "testtube.2") {
                    if model.makeValidationNotebook(brush: activeBrush) { settingsOpen = false }
                    else { statusAlert = true }
                }
            } header: {
                Text("Testing").rubricHeading()
            } footer: {
                Text("Adds a notebook of fixed strokes and layers for checking ink and export on this iPad.").manuscriptNote()
            }.listRowBackground(ReleaseAppearance.panel)
        }
        .task {
            let root = model.root
            libraryBytes = await Task.detached(priority: .utility) { DiagnosticSummary.bytes(under: root) }.value
        }
    }

    var drawingSettings: some View {
        Group {
            Section {
                LabeledContent("Steadiness") {
                    Slider(value: $inkSteadiness, in: 0...1, step: 0.05) {
                        Text("Steadiness")
                    } minimumValueLabel: {
                        Text("Light").manuscriptText(.caption)
                    } maximumValueLabel: {
                        Text("Steady").manuscriptText(.caption)
                    }
                    .frame(maxWidth: 260)
                }
                Toggle("Predictive preview", isOn: $predictivePreview)
                Toggle("Responsive stroke tracking", isOn: $limitStrokeLag)
            } header: {
                Text("Stroke").rubricHeading()
            } footer: {
                Text("Steadiness smooths the shake out of slow, careful lines; less of it keeps every small movement. It feels the same at any zoom. Predictive preview draws slightly ahead of the tip to hide latency; the stroke settles to the real path when you lift.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Two- and three-finger tap to undo and redo", isOn: $touchUndo)
                Toggle("Touch and hold to pick a color", isOn: $holdToPickColor)
                Toggle("Ignore my palm while writing", isOn: $palmGuard)
                Toggle("One finger moves and turns pages", isOn: $fingerPages)
            } header: {
                Text("Touch").rubricHeading()
            } footer: {
                Text("Only Apple Pencil writes; your palm and resting fingers are ignored. Gestures are listed in Settings › Help.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Living ink", isOn: $livingInk)
                Picker("Iron gall ink darkens", selection: $ironGallPace) {
                    Text("At once").tag(InkDryingPace.atOnce)
                    ForEach(InkDryingPace.allCases) { pace in
                        Text(pace == .minutes ? "Over minutes" : pace == .hours ? "Over hours" : "Over days").tag(pace.rawValue)
                    }
                }
                .disabled(!livingInk)
            } header: {
                Text("Ink").rubricHeading()
            } footer: {
                Text("Ink is lighter where the pen moved quickly and darker where it slowed. Choose how much for each pen in Pen and brushes. Iron gall ink goes on pale and turns nearly black as it dries: \(InkDryingPace(rawValue: ironGallPace)?.detail ?? "Yours is dark from the start.") Living ink changes how pages look, never what is saved. Calm mode and Increase Contrast always show ink plain and dark.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Ink settles as it dries", isOn: $inkDrying)
                Toggle("Dip pen runs dry", isOn: $dipRunsDry)
                Toggle("Hold to straighten lines", isOn: $holdToStraighten)
                Toggle("Eraser goes back to the pen", isOn: $eraserBackToPen)
                Toggle("Erase whole strokes", isOn: $eraserWhole)
                Toggle("Writing sounds", isOn: $writingSounds)
            } header: {
                Text("Notebook feel").rubricHeading()
            } footer: {
                Text("A dip pen fades as its ink runs low; lift it for two seconds to dip again. Rest the nib at the end of a line to straighten it. After erasing in your writing, lift the Pencil for half a second and the pen comes back; touch and hold the eraser to keep it on. Writing sounds follow the silent switch.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Wide-gamut high-precision preview", isOn: $wideGamut)
                Toggle("Live masks and clipping", isOn: $liveMasks)
            } header: {
                Text("Display").rubricHeading()
            } footer: {
                Text("Live masks and clipping is experimental and uses more power while drawing.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

}
