import Foundation

/// One reading of the Pencil over a sheet on the desk, in that page's own points.
struct DeskSample: Equatable {
    var x: Double
    var y: Double
    /// Seconds on the clock touches carry, which never goes back.
    var time: TimeInterval
    /// 0 to 1.
    var force: Double
    var altitude: Double
    /// Relative to the page, not the screen, so a tilted sheet turns a flat nib with it.
    var azimuth: Double
    var roll: Double?

    var valid: Bool { [x, y, time, force, altitude, azimuth, roll ?? 0].allSatisfy(\.isFinite) }
}

/// Ink that began on the desk, kept until its page has it. It belongs to one sheet from the moment
/// the Pencil lands, and is written only to the revision of the page it was started on.
struct DeskStroke: Identifiable, Equatable {
    enum Refusal: Error, Equatable {
        case underWay, otherSheet, changed, finished
    }

    let id = UUID()
    let address: PageAddress
    let erasing: Bool
    /// Known once the sheet is open.
    private(set) var layer: UUID?
    private(set) var revision: Int?
    private(set) var samples: [DeskSample] = []
    /// Where the Pencil is about to be: shown ahead of the ink and never written.
    private(set) var predicted: [DeskSample] = []
    private(set) var lifted = false
    private(set) var finished = false

    init(on address: PageAddress, erasing: Bool) {
        self.address = address
        self.erasing = erasing
    }

    mutating func open(layer: UUID, revision: Int) {
        guard self.revision == nil else { return }
        self.layer = layer
        self.revision = revision
    }

    /// The stroke was not written. Lets it take the page as it is now.
    mutating func reopen() {
        layer = nil
        revision = nil
        finished = false
    }

    mutating func add(_ real: [DeskSample], predicted: [DeskSample] = []) {
        guard !lifted else { return }
        samples += real.filter(\.valid)
        self.predicted = predicted.filter(\.valid)
    }

    /// The Pencil reports its true pressure and turn a moment after a reading.
    mutating func correct(_ index: Int, force: Double, roll: Double?) {
        guard samples.indices.contains(index), force.isFinite, roll?.isFinite ?? true else { return }
        samples[index].force = force
        if let roll { samples[index].roll = roll }
    }

    mutating func lift() {
        predicted = []
        lifted = true
    }

    /// The readings to write, in the order they were made. Refuses another sheet, a page that has
    /// changed since, and a second time; the stroke is then still whole.
    mutating func finish(on address: PageAddress, revision: Int) throws -> [DeskSample] {
        guard !finished else { throw Refusal.finished }
        guard lifted else { throw Refusal.underWay }
        guard address == self.address else { throw Refusal.otherSheet }
        guard revision == self.revision else { throw Refusal.changed }
        finished = true
        return samples
    }
}

/// The strokes waiting for their pages, in the order they were made. One contact writes at a time.
struct DeskInkQueue: Equatable {
    private(set) var strokes: [DeskStroke] = []
    /// Strokes whose page would not take them, kept until they are tried again or let go.
    private(set) var held: [DeskStroke] = []

    private struct Writer: Equatable {
        let contact: Int
        let stroke: UUID
    }
    private var writer: Writer?

    var first: DeskStroke? { strokes.first }
    /// The stroke being drawn.
    var current: DeskStroke? { writer.flatMap { writer in strokes.first { $0.id == writer.stroke } } }

    /// False while another contact is writing: that one keeps the Pencil until it lifts.
    mutating func begin(_ contact: Int, on address: PageAddress, erasing: Bool) -> Bool {
        guard writer == nil else { return false }
        let stroke = DeskStroke(on: address, erasing: erasing)
        strokes.append(stroke)
        writer = Writer(contact: contact, stroke: stroke.id)
        return true
    }

    private mutating func change(_ contact: Int, _ action: (inout DeskStroke) -> Void) {
        guard let writer, writer.contact == contact,
              let index = strokes.firstIndex(where: { $0.id == writer.stroke }) else { return }
        action(&strokes[index])
    }

    mutating func add(_ contact: Int, _ samples: [DeskSample], predicted: [DeskSample] = []) {
        change(contact) { $0.add(samples, predicted: predicted) }
    }

    mutating func correct(_ contact: Int, sample: Int, force: Double, roll: Double?) {
        change(contact) { $0.correct(sample, force: force, roll: roll) }
    }

    mutating func lift(_ contact: Int) {
        change(contact) { $0.lift() }
        if writer?.contact == contact { writer = nil }
    }

    /// The desk went away under the Pencil. What was drawn is the stroke, whatever that contact does next.
    mutating func interrupt() {
        if let writer { lift(writer.contact) }
    }

    /// The system took the touch away: what it had drawn goes too, as on an open page.
    mutating func cancel(_ contact: Int) {
        guard let writer, writer.contact == contact else { return }
        strokes.removeAll { $0.id == writer.stroke }
        self.writer = nil
    }

    mutating func open(layer: UUID, revision: Int) {
        guard !strokes.isEmpty else { return }
        strokes[0].open(layer: layer, revision: revision)
    }

    mutating func reopen() {
        guard !strokes.isEmpty else { return }
        strokes[0].reopen()
    }

    /// Hands over the first stroke. It stays here until `wrote`, or `reopen` when the page did not take it.
    mutating func finishFirst(on address: PageAddress, revision: Int) throws -> [DeskSample] {
        guard !strokes.isEmpty else { throw DeskStroke.Refusal.finished }
        return try strokes[0].finish(on: address, revision: revision)
    }

    mutating func wrote() {
        if strokes.first?.finished == true { strokes.removeFirst() }
    }

    /// Sets the first stroke aside, so the ones behind it, on other sheets, can go on.
    mutating func hold() {
        guard strokes.first?.lifted == true else { return }
        strokes[0].reopen()
        let stroke = strokes.removeFirst()
        if !stroke.samples.isEmpty { held.append(stroke) }
    }

    mutating func retry(on address: PageAddress) {
        strokes += held.filter { $0.address == address }
        discard(on: address)
    }

    mutating func discard(on address: PageAddress) {
        held.removeAll { $0.address == address }
    }
}

/// Which pages can be written on where they lie. The others are opened in their notebook, where
/// each kind of layer has its own canvas already.
enum DeskPageSupport {
    /// The pen layer ink goes to, or nil when the page has to be opened.
    static func layer(on page: DomainPage) -> UUID? {
        guard page.kind == .fixed, page.pdfBackground == nil, page.indexQuery == nil,
              !LayerEffects.needsComposite(page.layers),
              let id = WorkspaceToolMode.writingLayer(in: page.layers, preferred: nil),
              LayerTree.find(page.layers, id)?.kind == .vectorInk else { return nil }
        return id
    }

    static func refusal(for page: DomainPage) -> String? {
        layer(on: page) == nil ? "Open this page to write on it. The desk takes ink only on plain pages with a vector pen." : nil
    }
}
