import SwiftUI
import UIKit

/// E19 in the workspace: quick capture and the way back, Now, where-I-stopped notes, the focus
/// timer and Calm mode.
extension DomainWorkspace {
    // MARK: Quick capture

    /// A fresh page in the Inbox notebook, made the first time; Done goes back to where you were.
    func startCapture() {
        closePanels()
        library = false
        let organiser = Organiser.shared
        organiser.attach(notebooks: model.root)
        let from = PageAddress(notebookID: model.document.id, pageID: page.id)
        let fromTitle = model.document.title
        let stamp = Date().formatted(.dateTime.day().month(.abbreviated).hour().minute())
        if let inbox = organiser.state.inboxID, model.books.contains(inbox) {
            if inbox != model.document.id {
                guard model.open(inbox) else { statusAlert = true; return }
            }
            guard let last = model.document.pages.last else { return }
            var created = model.document.newPage(following: last, layers: [.vectorInk()]).page
            created.name = "Capture · " + stamp
            model.execute([.addPage(created), .selectPage(created.id)])
        } else {
            guard model.newBook(title: "Inbox", paper: "Dotted") else { statusAlert = true; return }
            rememberToolMode(.write)
            organiser.change { $0.inboxID = model.document.id }
            var first = model.document.pages[0]
            first.name = "Capture · " + stamp
            model.execute([.replacePage(first)])
        }
        if from.notebookID != model.document.id {
            organiser.captureReturn = from
            organiser.captureReturnTitle = fromTitle
        }
        resumeInking()
        Haptics.tap()
    }

    /// Back to the page the capture started from.
    func returnFromCapture() {
        let organiser = Organiser.shared
        guard let address = organiser.captureReturn else { return }
        guard model.books.contains(address.notebookID) else {
            organiser.captureReturn = nil
            showToast("Saved to the Inbox. The previous notebook is unavailable.", symbol: "tray")
            return
        }
        guard model.open(address.notebookID) else {
            showToast("Couldn’t reopen the notebook. Tap Done to retry.", symbol: "exclamationmark.triangle")
            return
        }
        organiser.captureReturn = nil
        guard model.document.pages.contains(where: { $0.id == address.pageID }) else {
            showToast("Saved to the Inbox. The previous page is unavailable.", symbol: "tray")
            return
        }
        selectPage(address.pageID)
        showToast("Saved to the Inbox", symbol: "tray.and.arrow.down")
    }

    /// "Done · back to …" while on a captured page.
    @ViewBuilder var captureReturnPill: some View {
        if organiser.captureReturn != nil, model.document.id == organiser.state.inboxID, !library {
            Button(action: returnFromCapture) {
                Label("Done · back to " + organiser.captureReturnTitle, systemImage: "arrow.uturn.backward")
                    .font(.headline)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 48)
                    .background(ReleaseAppearance.accent, in: Capsule())
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("Back from capture")
        }
    }

    // MARK: Where I stopped

    /// The Library button: first, if wanted, one line about where you stopped.
    func leaveForLibrary() {
        guard askWhereStopped, !library else { openLibrary(); return }
        Organiser.shared.attach(notebooks: model.root)
        stopNoteDraft = ""
        askingStopNote = true
    }

    func saveStopNote() {
        let text = stopNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let id = model.document.id.uuidString
            let note = StopNote(text: String(text.prefix(200)), date: Date(), pageID: page.id)
            Organiser.shared.change { $0.stopNotes[id] = note }
        }
        stopNoteDraft = ""
        openLibrary()
    }

    /// On coming back to a notebook, its last note, quietly.
    func showStopNote() {
        let organiser = Organiser.shared
        organiser.attach(notebooks: model.root)
        guard let note = organiser.state.stopNotes[model.document.id.uuidString] else { return }
        showToast("Last time: " + note.text, symbol: "bookmark")
    }

    // MARK: Focus timer

    @ViewBuilder var focusTimerLayer: some View {
        if organiser.timerShown && !library && !focus {
            FocusTimerView(organiser: organiser)
                .padding(16)
        }
    }

    // MARK: Sheets, alerts and changes

    /// Attached once behind the workspace: Now, the where-I-stopped question, and the reactions
    /// to a notebook changing.
    var organiserLayer: some View {
        Color.clear
            .allowsHitTesting(false)
            .sheet(isPresented: $showingNow) {
                NowView(model: model, open: { address in _ = followPage(address) }, capture: { startCapture() })
            }
            .alert("Where did you stop?", isPresented: $askingStopNote) {
                TextField("One line for next time", text: $stopNoteDraft)
                Button("Save") { saveStopNote() }
                Button("Skip") { openLibrary() }
                Button("Don't ask again") { askWhereStopped = false; openLibrary() }
            } message: {
                Text("Write where you are and what comes next. It is shown when you come back.")
            }
            .onChange(of: model.document.id) { _, id in
                let organiser = Organiser.shared
                if id != organiser.state.inboxID { organiser.captureReturn = nil }
                if id != organiser.state.inboxID { showStopNote() }
            }
            .onAppear { Organiser.shared.attach(notebooks: model.root) }
    }
}

/// The focus timer (E19): a ring that empties as the time passes, so time can be seen rather
/// than read. Drag round the ring with the Pencil to choose the minutes; silent unless the
/// iPad's notification sound is on.
struct FocusTimerView: View {
    @ObservedObject var organiser: Organiser
    @State private var minutes = 25
    @State private var rang = false
    private let size: CGFloat = 168
    // The digits follow the reader's text size up to a point (64 and 56 pt), so the ring keeps its shape.
    @ScaledMetric(relativeTo: .largeTitle) private var setDigits: CGFloat = 40
    @ScaledMetric(relativeTo: .largeTitle) private var runningDigits: CGFloat = 34

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Focus").font(.headline)
                Spacer()
                Button {
                    organiser.stopTimer()
                    organiser.timerShown = false
                } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the timer")
            }
            if let end = organiser.timerEnd {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    running(end: end, now: context.date)
                }
            } else {
                setting
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(width: size + 40)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet, style: .continuous).strokeBorder(ReleaseAppearance.border.opacity(0.8)))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        .onAppear { minutes = max(1, Int(organiser.timerLength / 60)) }
    }

    private var setting: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(ReleaseAppearance.tile, lineWidth: 18)
                Circle()
                    .trim(from: 0, to: CGFloat(minutes) / CGFloat(FocusTimer.maximumMinutes))
                    .stroke(ReleaseAppearance.accent.opacity(0.75), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(minutes)").font(.system(size: min(setDigits, 64), weight: .semibold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text("minutes").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let dx = value.location.x - size / 2, dy = value.location.y - size / 2
                let next = FocusTimer.minutes(forAngle: atan2(Double(dx), Double(-dy)))
                if next != minutes { minutes = next; Haptics.selection() }
            })
            .accessibilityElement()
            .accessibilityLabel("Minutes")
            .accessibilityValue("\(minutes)")
            .accessibilityAdjustableAction { direction in
                minutes = min(FocusTimer.maximumMinutes, max(1, minutes + (direction == .increment ? 5 : -5)))
            }
            HStack(spacing: 8) {
                ForEach([10, 25, 45], id: \.self) { choice in
                    Button("\(choice)") { minutes = choice }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                }
            }
            Button {
                rang = false
                organiser.startTimer(minutes: minutes)
                Haptics.tap()
            } label: {
                Text("Start").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func running(end: Date, now: Date) -> some View {
        let fraction = FocusTimer.remainingFraction(end: end, length: organiser.timerLength, now: now)
        let finished = end <= now
        return VStack(spacing: 10) {
            ZStack {
                Circle().stroke(ReleaseAppearance.tile, lineWidth: 18)
                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(ReleaseAppearance.accent.opacity(0.75), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    if finished {
                        Image(systemName: "checkmark").font(.system(size: min(runningDigits, 56), weight: .semibold))
                        Text("Done").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(FocusTimer.label(end: end, now: now))
                            .font(.system(size: min(runningDigits, 56), weight: .semibold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text("left").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel(finished ? "Focus time is up" : "Focus time left")
            .accessibilityValue(finished ? "" : FocusTimer.label(end: end, now: now))
            .onChange(of: finished) { _, done in
                if done && !rang { rang = true; Haptics.success() }
            }
            Button {
                organiser.stopTimer()
            } label: {
                Text(finished ? "Again" : "Stop").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
    }
}

// MARK: Settings › Organising and calm

extension DomainWorkspace {
    var organisingSettings: some View {
        Group {
            Section {
                Toggle("Calm mode", isOn: $calmMode)
                Toggle("Lock the layout", isOn: $layoutLocked)
            } header: {
                Text("Calm")
            } footer: {
                Text("Calm mode: no animation, sounds or tips, and fewer buttons (pen, eraser, Capture and ink on the tools; Search and Export move to More). Lock the layout keeps the tools and the companion pad where they are.")
            }
            .listRowBackground(ReleaseAppearance.panel)
            Section {
                Toggle("Ask where I stopped", isOn: $askWhereStopped)
                Button("Open Now", systemImage: "checklist.checked") { settingsOpen = false; showingNow = true }
                Button("Routines", systemImage: "repeat") { settingsOpen = false; showingNow = true }
            } header: {
                Text("Organising")
            } footer: {
                Text("Leaving a notebook for the Library asks for one line about where you stopped; it is shown when you come back. Now lists today's tasks and routines; its Routines button sets them up. Reminders arrive as iPad notifications.")
            }
            .listRowBackground(ReleaseAppearance.panel)
            companionPadSettings
        }
    }
}
