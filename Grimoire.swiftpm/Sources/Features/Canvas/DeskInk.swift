import Combine
import UIKit

/// Why a sheet could not be written on, and what would let it.
struct DeskRefusal: Equatable {
    enum Help { case tryAgain, openPage, editHere, closeNotebook }
    let reason: String
    var help = Help.tryAgain
}

/// One Pencil reading over the desk, with the key the Pencil will correct it under.
struct DeskReading {
    let sample: DeskSample
    var key: NSNumber? = nil
    var pending: UITouch.Properties = []
}

/// Carries strokes that began on the desk to the one live canvas. The readings wait here while the
/// page opens, go in through the path a touch on that canvas takes, and stay until the notebook has
/// them. Nothing else on the desk writes.
@MainActor final class DeskInk: ObservableObject {
    /// A sheet that could not be written on. Its ink, if it has any, stays on screen over it.
    struct Problem: Identifiable, Equatable {
        let id = UUID()
        let address: PageAddress
        let title: String
        let refusal: DeskRefusal
    }
    /// What the ink needs from the workspace.
    struct Workspace {
        /// The sheet that has the live canvas and may be edited here.
        let sheet: () -> PageAddress?
        let activate: (_ address: PageAddress, _ takingOver: Bool) -> DeskRefusal?
        let revision: () -> Int
        /// A layer's ink on the open page, as the notebook has it.
        let payload: (UUID) -> Data
        let title: (UUID) -> String
        let contact: (Bool) -> Void
        /// Whether the Pencil is on a page, here or on the live canvas itself.
        let penDown: () -> Bool
        let status: () -> String
    }
    /// The pen a stroke is drawn with, fixed when the Pencil lands.
    struct Look {
        let color: UIColor
        let width: CGFloat
    }
    private struct Forwarding {
        let stroke: UUID
        let ink: VectorInkView
        /// The canvas's own setting, put back afterwards.
        let erasing: Bool
        /// How many of the stroke's readings the canvas has.
        var count: Int
    }

    @Published private(set) var problems: [Problem] = []
    /// The contact layer draws the strokes the canvas does not have.
    var waitingChanged: (() -> Void)?

    private var workspace: Workspace?
    private weak var surface: DynamicSurface?
    private var mounted: PageAddress?
    private var queue = DeskInkQueue()
    private var looks: [UUID: Look] = [:]
    /// The stroke going in now.
    private var forwarding: Forwarding?
    private var attempt: (stroke: UUID, refusal: DeskRefusal?)?
    /// Readings of the stroke being drawn that the Pencil will still correct, by their place in it.
    private var pending: [Int: (key: NSNumber, properties: UITouch.Properties)] = [:]
    private var link: CADisplayLink?
    private var openBy: TimeInterval = 0
    /// How long a page may take to appear before the ink is set aside with a message.
    private static let patience: TimeInterval = 5

    func connect(_ workspace: Workspace) {
        self.workspace = workspace
        advance()
    }

    /// The live canvas, and the sheet it shows. A copy of a notebook has the same page IDs, so the
    /// page alone would not tell them apart.
    func mount(_ surface: DynamicSurface, at address: PageAddress) {
        self.surface = surface
        mounted = address
    }

    /// The canvas as it looks now, to stay over its sheet until the sheet's picture has caught up.
    func still(of address: PageAddress) -> UIView? {
        mounted == address ? surface?.snapshotView(afterScreenUpdates: false) : nil
    }

    private func canvas(for address: PageAddress) -> (layer: UUID, view: VectorInkView)? {
        guard let workspace, workspace.sheet() == address, mounted == address else { return nil }
        return surface?.deskInk(on: address.pageID, showing: workspace.payload)
    }

    /// Whether the live canvas takes the Pencil itself. Until earlier strokes are in, later ones
    /// queue behind them.
    func canvasTakesPencil(on address: PageAddress) -> Bool {
        queue.first == nil && canvas(for: address) != nil
    }

    /// The strokes the live canvas does not show, and how to draw them meanwhile.
    var waiting: [(stroke: DeskStroke, look: Look)] {
        (queue.held + queue.strokes.filter { $0.id != forwarding?.stroke }).compactMap { stroke in
            looks[stroke.id].map { (stroke, $0) }
        }
    }

    // MARK: From the Pencil

    func begin(_ contact: Int, on address: PageAddress, erasing: Bool, look: Look, _ reading: DeskReading) -> Bool {
        guard workspace != nil, queue.current == nil else { return false }
        // Writing on a sheet again is another try for the ink it would not take before.
        if queue.held.contains(where: { $0.address == address }) { retry(address) }
        guard queue.begin(contact, on: address, erasing: erasing), let stroke = queue.current else { return false }
        looks[stroke.id] = look
        pending = [:]
        workspace?.contact(true)
        add(contact, [reading], predicted: [])
        return true
    }

    func add(_ contact: Int, _ readings: [DeskReading], predicted: [DeskReading]) {
        let real = readings.filter { $0.sample.valid }
        let start = queue.current?.samples.count ?? 0
        for (offset, reading) in real.enumerated() {
            if let key = reading.key, !reading.pending.isEmpty { pending[start + offset] = (key, reading.pending) }
        }
        queue.add(contact, real.map(\.sample), predicted: predicted.map(\.sample))
        advance()
    }

    func correct(_ contact: Int, _ touches: Set<UITouch>, force: (UITouch) -> Double, roll: (UITouch) -> Double?) {
        for touch in touches {
            guard let key = touch.estimationUpdateIndex,
                  let index = pending.first(where: { $0.value.key == key })?.key else { continue }
            queue.correct(contact, sample: index, force: force(touch), roll: roll(touch))
            if touch.estimatedPropertiesExpectingUpdates.isEmpty { pending[index] = nil }
        }
        // Readings already on the page are corrected there, by the key they went in with.
        if let forwarding, forwarding.stroke == queue.current?.id {
            forwarding.ink.touchesEstimatedPropertiesUpdated(touches)
        }
        waitingChanged?()
    }

    func lift(_ contact: Int) {
        queue.lift(contact)
        openBy = ProcessInfo.processInfo.systemUptime + Self.patience
        workspace?.contact(false)
        advance()
    }

    func cancel(_ contact: Int) {
        if let forwarding, forwarding.stroke == queue.current?.id { stop(forwarding) }
        queue.cancel(contact)
        workspace?.contact(false)
        advance()
    }

    // MARK: To the page

    /// Moves the ink along as far as it can go now, and looks again next frame while a page is opening.
    private func advance() {
        while writeFirst() {}
        if queue.first == nil {
            attempt = nil
            let held = Set(queue.held.map(\.id))
            looks = looks.filter { held.contains($0.key) }
        }
        waitingChanged?()
        if queue.first != nil, forwarding == nil, workspace != nil {
            guard link == nil else { return }
            let link = CADisplayLink(target: FrameTarget(self), selector: #selector(FrameTarget.step))
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            link?.invalidate()
            link = nil
        }
    }

    /// A display link keeps its target alive, so it holds the ink through this.
    private final class FrameTarget: NSObject {
        private weak var ink: DeskInk?
        init(_ ink: DeskInk) { self.ink = ink }
        @MainActor @objc func step() { ink?.advance() }
    }

    /// True when the first stroke has left the queue, or can be tried again, and there may be more to do now.
    private func writeFirst() -> Bool {
        guard let workspace, let stroke = queue.first else { return false }
        let address = stroke.address
        if workspace.sheet() != address, attempt?.stroke != stroke.id {
            // A stroke going straight onto the live canvas is finished before the canvas moves.
            guard queue.current != nil || !workspace.penDown() else { return false }
            if let forwarding { stop(forwarding) }
            queue.reopen()
            attempt = (stroke.id, workspace.activate(address, false))
            openBy = ProcessInfo.processInfo.systemUptime + Self.patience
        }
        if attempt?.stroke == stroke.id, let refusal = attempt?.refusal {
            // The hand is still on the page until it lifts, so the message waits for that.
            return stroke.lifted && setAside(address, refusal)
        }
        if forwarding == nil {
            guard let first = stroke.samples.first else {
                // Nothing in it could be read. There is nothing to write or to keep.
                guard stroke.lifted else { return false }
                queue.hold()
                return true
            }
            guard let (layer, ink) = canvas(for: address) else {
                let late = stroke.lifted && ProcessInfo.processInfo.systemUptime > openBy
                return late && setAside(address, DeskRefusal(reason: "The page did not open in time."))
            }
            let before = ink.erasing
            ink.erasing = stroke.erasing
            if let look = looks[stroke.id] { ink.color = look.color }
            guard ink.beginRouted(input(first, 0, of: stroke, in: ink)) else {
                ink.erasing = before
                let late = stroke.lifted && ProcessInfo.processInfo.systemUptime > openBy
                return late && setAside(address, DeskRefusal(reason: "The page is not taking ink."))
            }
            queue.open(layer: layer, revision: workspace.revision())
            forwarding = Forwarding(stroke: stroke.id, ink: ink, erasing: before, count: 1)
        }
        guard let current = forwarding, current.stroke == stroke.id else { return false }
        guard workspace.sheet() == address, current.ink.window != nil else {
            // The sheet went to another window, or its canvas was taken down. Start the stroke over.
            stop(current)
            queue.reopen()
            attempt = nil
            return true
        }
        current.ink.erasing = stroke.erasing
        let fresh = stroke.samples.indices.dropFirst(current.count).map {
            input(stroke.samples[$0], $0, of: stroke, in: current.ink)
        }
        guard stroke.lifted else {
            if !fresh.isEmpty {
                current.ink.moveRouted(fresh, predicted: stroke.predicted.map { input($0, nil, of: stroke, in: current.ink) })
                forwarding?.count = stroke.samples.count
            }
            return false
        }
        guard let samples = try? queue.finishFirst(on: address, revision: workspace.revision()), let last = samples.last else {
            // The page changed under the stroke. It goes in again, whole, once the canvas shows the change.
            stop(current)
            queue.reopen()
            return false
        }
        let before = workspace.revision()
        let changed = current.ink.endRouted(fresh, last: input(last, nil, of: stroke, in: current.ink))
        current.ink.erasing = current.erasing
        forwarding = nil
        guard !changed || workspace.revision() != before else {
            return setAside(address, DeskRefusal(reason: workspace.status()))
        }
        queue.wrote()
        // Before the canvas moves on, the stroke it has just taken gets a frame on screen, for the still.
        return queue.first?.address == address
    }

    private func stop(_ current: Forwarding) {
        current.ink.cancelRouted()
        current.ink.erasing = current.erasing
        forwarding = nil
    }

    private func input(_ sample: DeskSample, _ index: Int?, of stroke: DeskStroke, in ink: VectorInkView) -> VectorInkView.PenInput {
        let point = CGPoint(x: sample.x, y: sample.y)
        let place = surface?.onLayer(point, azimuth: sample.azimuth, of: ink) ?? (point: point, azimuth: sample.azimuth)
        // Only the stroke being drawn is still corrected.
        let mark = stroke.id == queue.current?.id ? index.flatMap { pending[$0] } : nil
        return VectorInkView.PenInput(location: place.point, force: sample.force, altitude: sample.altitude,
                                      azimuth: place.azimuth, roll: sample.roll, timestamp: sample.time,
                                      pending: mark?.properties ?? [], updateIndex: mark?.key)
    }

    // MARK: Ink that waits

    /// Keeps the first stroke, says why, and lets the strokes behind it go on.
    private func setAside(_ address: PageAddress, _ refusal: DeskRefusal) -> Bool {
        queue.hold()
        attempt = nil
        note(address, refusal)
        return true
    }

    private func note(_ address: PageAddress, _ refusal: DeskRefusal) {
        let title = workspace?.title(address.notebookID) ?? ""
        problems.removeAll { $0.address == address }
        problems.append(Problem(address: address, title: title, refusal: refusal))
        UIAccessibility.post(notification: .announcement, argument: "\(title). \(refusal.reason)")
    }

    func holdsInk(for address: PageAddress) -> Bool { queue.held.contains { $0.address == address } }

    /// Gives a sheet the live canvas without a stroke, from its menu.
    func write(on address: PageAddress) {
        guard let workspace, queue.first == nil, !workspace.penDown(), workspace.sheet() != address else { return }
        if holdsInk(for: address) { retry(address); return }
        if let refusal = workspace.activate(address, false) { note(address, refusal) }
    }

    func retry(_ address: PageAddress, takingOver: Bool = false) {
        guard workspace?.penDown() == false else { return }
        problems.removeAll { $0.address == address }
        if takingOver || !holdsInk(for: address), let refusal = workspace?.activate(address, takingOver) {
            note(address, refusal)
            return
        }
        queue.retry(on: address)
        openBy = ProcessInfo.processInfo.systemUptime + Self.patience
        advance()
    }

    func discard(_ address: PageAddress) {
        problems.removeAll { $0.address == address }
        queue.discard(on: address)
        advance()
    }

    /// The desk is going away. Ink still on its way is set aside for when it comes back.
    func close() {
        if let forwarding {
            stop(forwarding)
            queue.reopen()
        }
        if queue.current != nil {
            queue.interrupt()
            workspace?.contact(false)
        }
        while let stroke = queue.first, stroke.lifted {
            _ = setAside(stroke.address, DeskRefusal(reason: "The desk closed before this ink was on its page."))
        }
        workspace = nil
        advance()
    }
}
