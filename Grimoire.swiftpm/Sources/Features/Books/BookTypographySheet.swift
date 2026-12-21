import SwiftUI
import CoreText
import UniformTypeIdentifiers

// MARK: - Typography

struct BookTypographySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var typography: BookTypography
    private var chrome: ReaderChrome { ReaderChrome(typography.theme) }
    let fontsRoot: URL
    @Binding var markColor: String
    let colors: [String]
    /// Whether this book has its own settings rather than following those for all books.
    let ownSettings: Bool
    let apply: (BookTypography, BookTypographyScope) -> Void
    @State private var scope = BookTypographyScope.thisBook
    @State private var families: [String] = []
    @State private var importing = false
    @State private var message = ""
    @AppStorage("grimoire.book.turn") private var turnStyle = "slide"
    @AppStorage("grimoire.book.tapForward") private var tapForward = false
    @AppStorage("grimoire.book.autoHide") private var autoHide = true
    @AppStorage("grimoire.book.cleanPage") private var cleanPage = false

    init(typography: BookTypography, fontsRoot: URL, markColor: Binding<String>, colors: [String], ownSettings: Bool,
         apply: @escaping (BookTypography, BookTypographyScope) -> Void) {
        _typography = State(initialValue: typography)
        self.fontsRoot = fontsRoot
        _markColor = markColor
        self.colors = colors
        self.ownSettings = ownSettings
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Apply to", selection: $scope) {
                        Text("This book").tag(BookTypographyScope.thisBook)
                        Text("All books").tag(BookTypographyScope.allBooks)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(ownSettings ? "This book has its own settings." : "This book follows the settings for all books.")
                }
                .listRowBackground(chrome.background)
                Section {
                    Text("The old practitioners kept their books in two hands: one for what was received, one for what was tried.")
                        .font(Font(BookFonts.font(typography.family, size: CGFloat(typography.size)) as CTFont))
                        .lineSpacing(CGFloat(typography.size * (typography.lineSpacing - 1)))
                        .foregroundStyle(chrome.text)
                        .padding(.vertical, ReleaseAppearance.Spacing.panel).padding(.horizontal, CGFloat(min(typography.margin, 40)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .listRowBackground(chrome.background)
                Section("Font") {
                    Picker("Family", selection: $typography.family) {
                        ForEach(families, id: \.self) { Text($0).font(Font(BookFonts.font($0, size: 17) as CTFont)).tag($0) }
                    }.pickerStyle(.navigationLink)
                    Button("Add your own font…", systemImage: "plus") { importing = true }
                    if !message.isEmpty { Text(message).manuscriptText(.caption).foregroundStyle(chrome.secondary) }
                }
                .listRowBackground(chrome.background)
                Section("Text") {
                    LabeledContent("Size \(Int(typography.size))") {
                        Slider(value: $typography.size, in: 12...36, step: 1).frame(maxWidth: 260)
                            .accessibilityLabel("Text size")
                            .accessibilityValue("\(Int(typography.size)) points")
                    }
                    LabeledContent("Line spacing") {
                        Slider(value: $typography.lineSpacing, in: 1.0...2.2, step: 0.05).frame(maxWidth: 260)
                            .accessibilityLabel("Line spacing")
                            .accessibilityValue("\(typography.lineSpacing.formatted()) times")
                    }
                    LabeledContent("Margins") {
                        Slider(value: $typography.margin, in: 8...120, step: 4).frame(maxWidth: 260)
                            .accessibilityLabel("Margins")
                            .accessibilityValue("\(Int(typography.margin)) points")
                    }
                    Toggle("Justify", isOn: $typography.justified)
                }
                .listRowBackground(chrome.background)
                Section("Paragraphs") {
                    Picker("Paragraphs", selection: Binding(get: { typography.indented == true },
                                                            set: { typography.indented = $0 ? true : nil })) {
                        Text("Space between").tag(false)
                        Text("First line indented").tag(true)
                    }
                    LabeledContent("Hyphenation") {
                        Slider(value: Binding(get: { typography.hyphenation ?? (typography.justified ? 0.85 : 0.4) },
                                              set: { typography.hyphenation = $0 }), in: 0...1).frame(maxWidth: 260)
                            .accessibilityLabel("Hyphenation")
                            .accessibilityValue((typography.hyphenation ?? (typography.justified ? 0.85 : 0.4)).formatted(.percent))
                    }
                    Toggle("Large first letter in each chapter", isOn: Binding(get: { typography.largeInitial == true },
                                                                              set: { typography.largeInitial = $0 ? true : nil }))
                    Toggle("Curly quotes and dashes", isOn: Binding(get: { typography.curlyQuotes != false },
                                                                    set: { typography.curlyQuotes = $0 ? nil : false }))
                }
                .listRowBackground(chrome.background)
                Section {
                    Toggle("Limit line length", isOn: Binding(get: { typography.lineLength != nil },
                                                              set: { typography.lineLength = $0 ? 70 : nil }))
                    if let length = typography.lineLength {
                        LabeledContent("About \(Int(length)) letters a line") {
                            Slider(value: Binding(get: { typography.lineLength ?? 70 }, set: { typography.lineLength = $0 }),
                                   in: BookTypography.lineLengths, step: 5).frame(maxWidth: 260)
                            .accessibilityLabel("Line length")
                            .accessibilityValue("\(Int(length)) characters")
                        }
                    }
                } footer: {
                    Text("On a wide screen the margins grow so lines stay easy to follow.")
                }
                .listRowBackground(chrome.background)
                Section("Page") {
                    Picker("Color", selection: $typography.theme) {
                        Text("Paper").tag(BookTypography.Theme.paper)
                        Text("White").tag(BookTypography.Theme.white)
                        Text("Sepia").tag(BookTypography.Theme.sepia)
                        Text("Dusk").tag(BookTypography.Theme.dusk)
                        Text("Graphite").tag(BookTypography.Theme.graphite)
                        Text("Midnight").tag(BookTypography.Theme.midnight)
                        Text("Night").tag(BookTypography.Theme.night)
                        Text("Black").tag(BookTypography.Theme.black)
                        Text("System").tag(BookTypography.Theme.system)
                        Text("Old paper").tag(BookTypography.Theme.vellum)
                    }.pickerStyle(.segmented)
                    Toggle("Old book details", isOn: Binding(get: { typography.oldBook == true },
                                                             set: { typography.oldBook = $0 ? true : nil }))
                    Button("Set like an old book", systemImage: "book.closed") { typography = typography.asOldBook() }
                    Picker("Pages side by side", selection: Binding(get: { typography.columns ?? 0 },
                                                                    set: { typography.columns = $0 == 0 ? nil : $0 })) {
                        Text("Automatic").tag(0)
                        Text("One page").tag(1)
                        Text("Two pages").tag(2)
                    }
                    Text("In landscape, the reader shows two pages when your text size and margins allow.")
                        .manuscriptText(.caption)
                        .foregroundStyle(chrome.secondary)
                }
                .listRowBackground(chrome.background)
                Section {
                    Picker("Page turn", selection: $turnStyle) {
                        Text("Slide").tag("slide")
                        Text("Curl").tag("curl")
                        Text("Instant").tag("none")
                    }
                    Toggle("Tap anywhere to go forward", isOn: $tapForward)
                    Toggle("Hide controls while reading", isOn: $autoHide)
                    Toggle("Hide progress and ribbon with controls", isOn: $cleanPage)
                } header: {
                    Text("Turning pages")
                } footer: {
                    Text("Tap the middle of the page to show or hide the controls. When taps go forward, tap the left edge to go back and the top of the page for the controls. Arrow keys, the space bar and Page Up and Down turn pages with a keyboard. The volume buttons cannot turn pages: iPadOS keeps them for the volume.")
                }
                .listRowBackground(chrome.background)
                Section("Highlighter") {
                    HStack(spacing: 14) {
                        ForEach(colors, id: \.self) { hex in
                            Button { markColor = hex } label: {
                                Circle().fill(Color(uiColor: BookTheme.color(hex: hex))) // content color
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(markColor == hex ? chrome.text : chrome.secondary.opacity(0.35), lineWidth: markColor == hex ? 2 : 1))
                            }.buttonStyle(.plain).accessibilityLabel("Highlight color \(BookMarkColors.name(hex))")
                            .accessibilityAddTraits(markColor == hex ? .isSelected : [])
                        }
                    }
                }
                .listRowBackground(chrome.background)
                Section {
                    if ownSettings {
                        Button("Use the settings for all books") { apply(typography, .followAllBooks); dismiss() }
                    }
                } footer: {
                    Text(scope == .thisBook
                         ? "Done keeps these settings for this book only. Other books are unchanged."
                         : "Done uses these settings for every book that has no settings of its own, this one included.")
                }
                .listRowBackground(chrome.background)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Text and font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { apply(typography, scope); dismiss() } }
            }
            .onAppear { BookFonts.registerAll(fontsRoot); families = BookFonts.available(fontsRoot) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.font]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let added = try BookFonts.importFont(url, root: fontsRoot)
                    families = BookFonts.available(fontsRoot)
                    if let first = added.first { typography.family = first }
                    message = "Added \(added.joined(separator: ", "))."
                } catch {
                    message = "That file is not a font Grimoire can use. Choose a .ttf or .otf file."
                }
            }
        }
        .readerSheet(chrome)
    }
}

/// Whom typography settings are for: this book alone, every book without its own, or this
/// book going back to the settings for all books.
enum BookTypographyScope: Hashable { case thisBook, allBooks, followAllBooks }
