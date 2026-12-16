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
                        Divider()
                    }
                    VStack(spacing: 0) {
                        if !sidebar {
                            Picker("Settings category", selection: $settingsCategory) {
                                ForEach(SettingsCategory.allCases) { item in
                                    Label(item.rawValue, systemImage: item.symbol).tag(item)
                                }
                            }.padding(8)
                        }
                        settingsForm
                    }
                }
            }
            .grimoireSheetSurface()
            .tint(ReleaseAppearance.accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { settingsOpen = false }.fontWeight(.semibold) }
        }
    }

    var settingsSidebar: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(SettingsCategory.allCases) { category in
                    Button { settingsCategory = category } label: {
                        Label {
                            Text(category.rawValue)
                        } icon: {
                            Image(systemName: category.symbol)
                                .foregroundStyle(settingsCategory == category ? ReleaseAppearance.accent : Color.secondary)
                                .frame(width: 24)
                        }
                            .font(.subheadline.weight(settingsCategory == category ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 10)
                            .background(settingsCategory == category ? ReleaseAppearance.selection : Color.clear,
                                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    }.buttonStyle(.plain).accessibilityAddTraits(settingsCategory == category ? .isSelected : [])
                }
            }.padding(12)
        }.frame(width: 211).background(ReleaseAppearance.chrome)
    }

    var settingsForm: some View {
        Form {
            Text(settingsCategory.rawValue).font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader).listRowBackground(Color.clear)
            switch settingsCategory {
            case .appearance: appearanceSettings
            case .drawing: drawingSettings.listRowBackground(ReleaseAppearance.panel)
            case .pencil: pencilSettings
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
            Text("Type what you are looking for, such as eraser, backup or page number.")
        }
        .listRowBackground(ReleaseAppearance.panel)
        if helpQuery.trimmingCharacters(in: .whitespaces).isEmpty {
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
            }
            .listRowBackground(ReleaseAppearance.panel)
        } else {
            let found = HelpGuide.matches(helpQuery)
            Section {
                if found.isEmpty {
                    Text("Nothing matches. Try another word, or browse the topics.").foregroundStyle(.secondary)
                }
                ForEach(found, id: \.item.id) { hit in
                    HelpItemRow(item: hit.item)
                }
            } header: {
                Text(found.count == 1 ? "1 result" : "\(found.count) results")
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

    var appearanceSettings: some View {
        Group {
            Section("Theme") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        themeTile("System", limited: true)
                        themeTile("Light", limited: true)
                        themeTile("Dark", limited: true)
                    }
                    VStack(spacing: 8) {
                        themeTile("System")
                        themeTile("Light")
                        themeTile("Dark")
                    }
                }
            }.listRowBackground(ReleaseAppearance.panel)
            Section("Workspace") {
                Toggle("Floating tools", isOn: $floatingTools)
                Toggle("Vertical drawing controls", isOn: $showSidebar)
                Toggle("Right-hand sidebar", isOn: $rightControls)
                Toggle("Hover descriptions", isOn: $hoverHelpEnabled)
                LabeledContent("Menu opacity", value: effectiveMenuOpacity.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
                Slider(value: menuOpacityBinding, in: ToolInteraction.minimumMenuOpacity...1, step: 0.01)
                    .grimoireTip("Menu opacity").disabled(reduceTransparency)
                Button("Reset menu opacity") { menuOpacity = ToolInteraction.defaultMenuOpacity }
                    .disabled(reduceTransparency)
                if reduceTransparency {
                    Text("Reduce Transparency is enabled in iPad settings.").font(.caption).foregroundStyle(.secondary)
                }
            }.listRowBackground(ReleaseAppearance.panel)
        }
    }

    func themeTile(_ label: String, limited: Bool = false) -> some View {
        Button { appearance = label } label: {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    Rectangle().fill(label == "Dark" ? Color(white: 0.19) : ReleaseAppearance.paper)
                    if label == "System" { Rectangle().fill(Color(white: 0.19)) }
                }
                .frame(height: 36)
                .overlay(alignment: .topLeading) {
                    Capsule().fill(Color(red: 0.73, green: 0.59, blue: 0.78))
                        .frame(width: 20, height: 7).padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .accessibilityHidden(true)
                Text(label).font(.subheadline.weight(.medium))
            }.padding(7)
                .frame(minWidth: limited ? 90 : 0, maxWidth: .infinity)
                .background(appearance == label ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                            in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }.buttonStyle(.plain).accessibilityAddTraits(appearance == label ? .isSelected : [])
    }

    var pencilSettings: some View {
        Group {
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
                Text("Squeeze shortcuts")
            } footer: {
                Text("Squeeze while hovering over the canvas to open quick actions at the Pencil tip. Writing, drawing and reading a book each have their own six.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Picker("Roll while squeezing", selection: $squeezeDial) {
                    ForEach(["Brush size", "Undo history", "Off"], id: \.self) { Text($0) }
                }
                Toggle("Sweep sideways while squeezing to turn the page", isOn: $squeezeFlick)
            } header: {
                Text("Squeeze and hold")
            } footer: {
                Text("Keep squeezing and roll the Pencil like a dial: each small turn is one step, felt as a tick in Apple Pencil Pro. Or sweep it sideways above the page to turn it. Let go without rolling or sweeping to open the usual squeeze action.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Hold the Pencil flat to see the guides", isOn: $flatPencilGuides)
                Toggle("Preview quotes and index rows on hover", isOn: $hoverPreviews)
                Toggle("Air gestures held high over the page", isOn: $airGestures)
            } header: {
                Text("Hover")
            } footer: {
                Text("Lay Apple Pencil almost flat over the page for a moment to show the writing guides; raise it to a writing angle to hide them again. The page is not changed. Hover still over a quote for the passage around it, or over a line of an index page for that page's fields. Held high above the page, a quick sideways sweep turns the page and a small loop opens quick actions; lower hovering, as between words, is ignored. The hover cursor also grows clearer as the tip comes closer, and guided strokes tick when they settle on a snapped length or angle.")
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
                Text("Practice")
            } footer: {
                Text("Practice shows what the Pencil just did and how close a shape came, with a sensitivity for each gesture. The cheat sheet lists every Pencil and finger gesture.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Shortcut strokes and sigils…", systemImage: "scribble.variable") {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { editingSigils = true }
                }
            } header: {
                Text("Draw a command")
            } footer: {
                Text("In command mode one Pencil stroke runs a command: a square adds a checkbox, an arrow links a page, a loop selects, a crescent adds today's moon, a line starts a section, a zigzag undoes. Add your own sigils for templates, pages or shortcuts.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Picker("While writing", selection: $doubleTapWrite) {
                    ForEach(Self.doubleTapChoices, id: \.self) { Text($0) }
                }
                Picker("While drawing", selection: $doubleTapDraw) {
                    ForEach(Self.doubleTapChoices, id: \.self) { Text($0) }
                }
            } header: {
                Text("Double-tap")
            }.listRowBackground(ReleaseAppearance.panel)
        }
    }

    var notebookSettings: some View {
        Section("Layout") {
            Toggle("Page thumbnail rail", isOn: $showPageRail)
            Toggle("Continuous scrolling", isOn: Binding(get: { continuous }, set: { value in
                if value != continuous { toggleContinuous() }
            }))
            LabeledContent("New page size", value: "A4")
            LabeledContent("Default resolution", value: "300 DPI")
        }.listRowBackground(ReleaseAppearance.panel)
    }

    var storageSettings: some View {
        Section {
            Text(model.status).foregroundStyle(.secondary)
            Button("Save now", systemImage: "checkmark.circle") { model.save() }
            Button("Clean unused page files", systemImage: "internaldrive") { model.cleanStorage() }
        } header: {
            Text("On this iPad")
        } footer: {
            Text("Portable backup and export are available in the Notebook menu.")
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
                Text("Grimoire")
            } footer: {
                Text("Notebooks, brushes and settings stay on this iPad. Grimoire has no account and sends nothing over the network.")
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
                NavigationLink {
                    WhatsNewList()
                } label: {
                    Label("What's new", systemImage: "sparkles")
                }
            } header: {
                Text("Performance")
            } footer: {
                Text("The benchmark times saving, opening and drawing test notebooks and a long test book, so speed can be compared across builds. The smoothness check notes how evenly the screen updates while you write, draw or read. The Pencil check lists what this iPad's Pencil reports: pressure, tilt, roll, hover, double-tap and squeeze.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Copy diagnostic summary", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = summary.text
                    model.status = "Diagnostic summary copied"
                }
            } header: {
                Text("Report a problem")
            } footer: {
                Text("In a TestFlight build, take a screenshot and choose Share Beta Feedback, or open TestFlight and tap Send Beta Feedback. The summary lists the version, iPadOS, iPad model, notebook count and library size, never titles or content; paste it into your report. Back up before reinstalling: Notebook menu, Backup and restore.")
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
                Picker("Pressure", selection: $globalPressure) {
                    Text("Very light").tag(0.65)
                    Text("Light").tag(0.8)
                    Text("Neutral").tag(1.0)
                    Text("Firm").tag(1.3)
                    Text("Very firm").tag(1.6)
                }
                Picker("Squeeze", selection: $squeezeAction) {
                    ForEach(["Colors", "Brushes", "Eraser", "Undo", "Quick actions"], id: \.self) { Text($0) }
                }
                Toggle("Pencil cursor (hover and contact)", isOn: $hoverOutline)
            } header: {
                Text("Apple Pencil")
            } footer: {
                Text("Pressure sets how hard you press for a full-width line. The cursor shows the brush size under the tip.")
            }
            Section {
                Toggle("Predictive preview", isOn: $predictivePreview)
                Toggle("Responsive stroke tracking", isOn: $limitStrokeLag)
            } header: {
                Text("Stroke")
            } footer: {
                Text("Predictive preview draws slightly ahead of the tip to hide latency; the stroke settles to the real path when you lift.")
            }
            Section {
                Toggle("Two- and three-finger tap to undo and redo", isOn: $touchUndo)
                Toggle("Touch and hold to pick a color", isOn: $holdToPickColor)
                Toggle("Ignore my palm while writing", isOn: $palmGuard)
                Toggle("One finger moves and turns pages", isOn: $fingerPages)
                Toggle("Haptic feedback", isOn: $hapticsEnabled)
                Button("Center the drawing sidebar") { sidebarPosition = 0.5 }
            } header: {
                Text("Touch")
            } footer: {
                Text("Apple Pencil is the only thing that writes. Rest your hand on the page: large touches, and fingers while the Pencil is writing or just lifted, are ignored. Drag a page corner to turn it, flick to turn quickly, slide a finger down the page's outer edge to riffle through the notebook, or drag with one finger to move a zoomed page. Hold one finger still to see the color under it in a loupe; lift to use it.")
            }
            Section {
                Toggle("Ribbon bookmark", isOn: $showRibbon)
                Toggle("Page edges", isOn: $showPageEdges)
                Toggle("Open the cover", isOn: $coverOpening)
                Toggle("Ink settles as it dries", isOn: $inkDrying)
                Toggle("Writing sounds", isOn: $writingSounds)
            } header: {
                Text("Notebook feel")
            } footer: {
                Text("Page edges show how many sheets lie before and after this one. Opening a notebook lifts its cover, fresh ink looks wet for a moment, and writing sounds follow your speed and pressure. Reduce Motion skips the cover, and sounds respect the silent switch.")
            }
            Section {
                Toggle("Wide-gamut high-precision preview", isOn: $wideGamut)
                Toggle("Live masks and clipping", isOn: $liveMasks)
            } header: {
                Text("Display")
            } footer: {
                Text("Live masks and clipping is experimental and uses more power while drawing.")
            }
            Section {
                Button("Create drawing test notebook", systemImage: "testtube.2") {
                    if model.makeValidationNotebook(brush: activeBrush) { settingsOpen = false }
                    else { statusAlert = true }
                }
            } header: {
                Text("Testing")
            } footer: {
                Text("Adds a notebook of fixed strokes and layers for checking ink and export on this iPad.")
            }
        }
    }

}
