import SwiftUI

/// Lightbox: the iPad under a sheet of paper, with calligraphy at the pen's real size to write
/// over. Here the owner chooses what lies under the paper; `LightboxPaper` shows it.
@MainActor struct LightboxView: View {
    @State private var settings: LightboxSettings
    @State private var screen = ScreenReader.Reading()
    @State private var sheet = 0
    @State private var tracing = false
    @State private var checkingSize = false
    @AppStorage(LightboxSettings.correctionKey) private var correction = 0.0
    @AppStorage(LightboxSettings.heldStillKey) private var heldStill = false
    @Environment(\.dynamicTypeSize) private var textSize

    init() {
        let stored = UserDefaults.standard.string(forKey: LightboxSettings.storageKey) ?? ""
        _settings = State(initialValue: LightboxSettings(stored: stored))
    }

    private var iPadScale: Double {
        ScreenScale.pointsPerMillimetre(model: UIDevice.machine, nativeScale: screen.nativeScale)
    }
    private var scale: Double { ScreenScale.corrected(iPadScale, by: correction) }

    var body: some View {
        let layout = LightboxLayout(settings, width: Double(screen.size.width), height: Double(screen.size.height),
                                    pointsPerMillimetre: scale)
        VStack(spacing: 0) {
            header
            Divider().overlay(ReleaseAppearance.border)
            GeometryReader { proxy in
                // Beside the sidebar an upright iPad leaves 580 points or more, enough for both.
                if proxy.size.width >= 560 && !textSize.isAccessibilitySize {
                    HStack(spacing: 0) {
                        Form { choices(layout) }.manuscriptList().frame(width: min(360, proxy.size.width * 0.55))
                        Divider().overlay(ReleaseAppearance.border)
                        ScrollView { preview(layout).padding(ReleaseAppearance.Spacing.inset) }
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    Form {
                        ManuscriptSection("Preview") { preview(layout) }
                        choices(layout)
                    }
                    .manuscriptList()
                }
            }
        }
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
        .background(ReleaseAppearance.shelf)
        .background(ScreenReader(reading: $screen))
        .onChange(of: settings) { old, changed in
            if old.content != changed.content { sheet = 0 }
            UserDefaults.standard.set(changed.stored, forKey: LightboxSettings.storageKey)
        }
        .onChange(of: layout.sheets.count) { _, count in sheet = min(sheet, count - 1) }
        .background(LightboxPaperPresenter(isPresented: tracing) {
            LightboxPaper(settings: settings, sheet: sheet, pointsPerMillimetre: scale) { sheet = $0; tracing = false }
        } closed: { heldStill = $0 })
        .fullScreenCover(isPresented: $checkingSize) {
            LightboxSizeCheck(pointsPerMillimetre: iPadScale, correction: $correction)
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReleaseAppearance.Spacing.inset) {
                title
                Spacer(minLength: ReleaseAppearance.Spacing.inset)
                start
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                title
                start
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.chrome)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Lightbox").manuscriptText(.title2).accessibilityAddTraits(.isHeader)
            Text("Lay paper on the iPad and write over the letters.").manuscriptNote()
        }
    }

    private var start: some View {
        Button("Use with paper") {
            // The keyboard would come back over the sheet when it closes.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            tracing = true
        }
        .grimoirePrimaryButton()
    }

    // MARK: Choices

    @ViewBuilder private func choices(_ layout: LightboxLayout) -> some View {
        ManuscriptSection("What to trace") {
            Picker("What to trace", selection: $settings.content) {
                ForEach(LightboxSettings.Content.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
        switch settings.content {
        case .guides:
            ManuscriptSection("Guide lines", footer: "Only the lines, ruled for the pen, with no letters.") {
                Picker("Hand", selection: $settings.hand) {
                    ForEach(PracticeHand.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
        case .drills:
            ManuscriptSection("Basic strokes") {
                Text("The strokes the letters are made of, each on its own line.").manuscriptNote()
            }
        case .letter:
            ManuscriptSection("Letter", footer: "The first line builds the letter up one stroke at a time.") {
                setPicker
                letterGrid
            }
        case .alphabet:
            ManuscriptSection("Alphabet") { setPicker }
        case .words:
            wordsSection(layout)
        }
        if settings.content != .guides {
            ManuscriptSection("Letters") {
                Picker("Letters", selection: $settings.look) {
                    ForEach(LightboxSettings.Look.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                Toggle("Stroke order", isOn: $settings.strokeOrder)
                    .accessibilityHint("Numbers the strokes and shows which way they go")
                Toggle("Blank lines", isOn: $settings.blankLines)
                    .accessibilityHint("Leaves an empty line under each written one, to write without the model")
                if settings.content == .alphabet || settings.content == .words {
                    Toggle("Repeat", isOn: $settings.repeats)
                        .accessibilityHint("Writes the whole text again until the sheet is full")
                    if layout.cannotRepeat {
                        Text("There isn't room on the sheet to repeat this text.").manuscriptNote()
                    }
                }
                if settings.content != .drills {
                    Toggle("Fade", isOn: $settings.fades)
                        .disabled(layout.copies < 2)
                        .accessibilityHint("Each copy is lighter than the one above, and the last is guide lines alone")
                }
            }
        }
        penSection
        beforeYouStart
    }

    private var setPicker: some View {
        Picker("Letters", selection: Binding(get: { settings.set }, set: { set in
            settings.set = set
            if !set.characters.contains(settings.letter) { settings.letter = String(set.characters.prefix(1)) }
        })) {
            ForEach(LightboxSettings.LetterSet.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }

    private var letterGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: ReleaseAppearance.Spacing.control)],
                  spacing: ReleaseAppearance.Spacing.control) {
            ForEach(Array(settings.set.characters), id: \.self) { character in
                if let letter = TexturaLetters.letter(character) {
                    let chosen = settings.letter == String(character)
                    let shape = RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                    Button { settings.letter = String(character) } label: {
                        LetterFigure(letter: letter)
                            .frame(height: 56)
                            .clipShape(shape)
                            .overlay(shape.strokeBorder(chosen ? ReleaseAppearance.accent : ReleaseAppearance.controlBorder,
                                                        lineWidth: chosen ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(character.isUppercase ? "Capital \(character)" : String(character))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
    }

    private func wordsSection(_ layout: LightboxLayout) -> some View {
        ManuscriptSection("My words") {
            TextField("Words to trace", text: $settings.words, axis: .vertical)
                .lineLimit(2...8)
                .accessibilityIdentifier("lightbox.words")
            if !layout.missing.isEmpty {
                Label("No letter yet for \(layout.missing.map(String.init).joined(separator: " "))", systemImage: "exclamationmark.triangle")
                    .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.accent)
                    .accessibilityIdentifier("lightbox.missing")
            }
            Picker("Alignment", selection: $settings.centered) {
                Image(systemName: "text.alignleft").tag(false).accessibilityLabel("Left")
                Image(systemName: "text.aligncenter").tag(true).accessibilityLabel("Center")
            }
            .pickerStyle(.segmented)
        }
    }

    private var penSection: some View {
        let ruling = settings.writtenHand.applying(to: CalligraphyRuling())
        return ManuscriptSection("Pen and size", footer: correction > 0
            ? "Checked with a card. Check again if you change the iPad's display zoom."
            : "Sized for this iPad. Check it once with a bank card to be sure.") {
            LabeledContent("Pen", value: "Pilot Parallel \(millimetres(1))")
            LabeledContent("Hand", value: settings.writtenHand.rawValue)
            LabeledContent("Small letters", value: "\(millimetres(ruling.xHeight)) tall")
            Button("Check the size…") { checkingSize = true }
        }
    }

    /// A length in nib widths, as this pen makes it.
    private func millimetres(_ nibs: Double) -> String {
        (nibs * LightboxSettings.penMillimetres).formatted(.number.precision(.fractionLength(0...2))) + " mm"
    }

    private var beforeYouStart: some View {
        ManuscriptSection("Before you start") {
            Label("Use thin paper, 80 to 90 g/m², and dim the room.", systemImage: "doc")
            Label("Put a clear plastic sheet between the paper and the iPad, so ink that soaks through never reaches the screen. Tape the paper at its corners.",
                  systemImage: "square.on.square")
            Label("Your hand can rest on the paper. To keep the iPad's own gestures out too, turn on Guided Access in Settings › Accessibility, then triple-click the top button once the sheet is showing.",
                  systemImage: "hand.raised")
            if !heldStill {
                Label("Turn on Rotation Lock in Control Center, so the sheet can't turn under the paper.", systemImage: "lock.rotation")
            }
            Label("Hold the top right corner for two seconds to close the sheet.", systemImage: "xmark.circle")
        }
        .manuscriptText(.callout)
    }

    // MARK: Preview

    @ViewBuilder private func preview(_ layout: LightboxLayout) -> some View {
        VStack(spacing: ReleaseAppearance.Spacing.inset) {
            if settings.content == .letter, let letter = settings.letter.first.flatMap(TexturaLetters.letter) {
                LetterFigure(letter: letter, numbered: true)
                    .frame(maxWidth: 420).frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                    .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
                        .strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                    .accessibilityElement()
                    .accessibilityLabel("\(letter.name), \(letter.strokes.count) \(letter.strokes.count == 1 ? "stroke" : "strokes")")
            }
            // Before the window is known there is nothing to show a size for.
            if screen.size.width > 0, screen.size.height > 0 {
                let shown = min(sheet, layout.sheets.count - 1)
                LightboxSheetView(sheet: layout.sheets[shown], settings: settings)
                    .aspectRatio(screen.size.width / screen.size.height, contentMode: .fit)
                    .overlay(Rectangle().strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                    .frame(maxHeight: 640)
                    .accessibilityElement()
                    .accessibilityLabel("Preview of the sheet")
                if layout.sheets.count > 1 {
                    HStack(spacing: ReleaseAppearance.Spacing.inset) {
                        turn("Previous sheet", symbol: "chevron.left", to: layout.sheet(shown, turnedBy: -1))
                        Text("Sheet \(shown + 1) of \(layout.sheets.count)")
                        turn("Next sheet", symbol: "chevron.right", to: layout.sheet(shown, turnedBy: 1))
                    }
                }
                Text("Smaller than it will be. Under the paper, every stroke is as wide as your pen.")
                    .manuscriptNote().multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func turn(_ name: String, symbol: String, to next: Int?) -> some View {
        Button { if let next { sheet = next } } label: {
            Image(systemName: symbol).frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(ReleaseAppearance.accent)
        .disabled(next == nil)
        .accessibilityLabel(name)
    }
}
