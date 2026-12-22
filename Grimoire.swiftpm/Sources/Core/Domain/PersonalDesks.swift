import Foundation

/// Desks own references and presentation only. Pinning never copies or deletes notebook content.
struct PersonalDesks: Codable, Equatable {
    private var version = 1
    private(set) var desks = [PersonalDesk(name: "My desk")]
    private(set) var selected = 0
    var current: PersonalDesk {
        get { desks[selected] }
        set { desks[selected] = newValue }
    }

    static let storageKey = "grimoire.personalDesks.v1"
    static let setAsideKey = "grimoire.personalDesks.setAside"

    /// Makes room for a fresh desk after a layout could not be read, keeping the unreadable copy.
    static func setAside(in defaults: UserDefaults) {
        guard let stored = defaults.object(forKey: storageKey) else { return }
        defaults.set(stored, forKey: setAsideKey)
        defaults.removeObject(forKey: storageKey)
    }

    static func read(_ data: Data) throws -> Self {
        let state = try JSONDecoder().decode(Self.self, from: data)
        guard state.version == 1, state.desks.indices.contains(state.selected),
              Set(state.desks.map(\.id)).count == state.desks.count,
              state.desks.allSatisfy({ desk in
                  !desk.name.isEmpty && (0.4...2).contains(desk.zoom) &&
                  desk.items.allSatisfy { (0.5...2).contains($0.size) && (-10...10).contains($0.angle) } &&
                  Set(desk.items.map(\.id)).count == desk.items.count
              }) else { throw DomainError.invalid }
        return state
    }

    mutating func select(_ id: UUID) {
        if let index = desks.firstIndex(where: { $0.id == id }) { selected = index }
    }

    mutating func add(_ title: String, infinite: Bool) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        desks.append(PersonalDesk(name: name, infinite: infinite))
        selected = desks.count - 1
    }

    /// Points every desk at a page's new place, keeping its position. A desk that already shows
    /// the new place drops the old reference.
    mutating func relocate(_ old: PageAddress, to new: PageAddress) {
        for index in desks.indices { desks[index].relocate(old, to: new) }
    }

    mutating func remember(_ session: PersonalDesk.Session, for address: PageAddress, on deskID: UUID) {
        guard let index = desks.firstIndex(where: { $0.id == deskID }) else { return }
        desks[index].remember(session, for: address)
    }

    mutating func removeCurrent() {
        guard desks.count > 1 else { return }
        desks.remove(at: selected)
        selected = min(selected, desks.count - 1)
    }
}

struct PersonalDesk: Identifiable, Codable, Equatable {
    struct Session: Codable, Equatable {
        var viewport: StoredPassage?
        var layer: UUID?
        var mode: String
        var tool: String
        var ink: String
        var book: UUID?
        var passage: BookPosition?
        var reference: PageAddress?
    }

    struct Item: Identifiable, Codable, Equatable {
        let id: PageAddress
        var center: CGPoint
        var size: CGFloat = 1
        var angle: Double = 0
        var session: Session?
    }

    var id = UUID()
    var name: String
    var infinite = false
    var sideBySide = false
    var zoom: CGFloat = 1
    var offset: CGPoint = .zero
    var items: [Item] = []

    var focused: PageAddress?

    mutating func remember(_ session: Session, for address: PageAddress) {
        guard let index = items.firstIndex(where: { $0.id == address }) else { return }
        items[index].session = session
        focused = address
    }

    mutating func unpin(_ address: PageAddress) {
        items.removeAll { $0.id == address }
        if focused == address { focused = nil }
        for index in items.indices where items[index].session?.reference == address {
            items[index].session?.reference = nil
        }
    }

    /// Fit the existing arrangement without moving any sheets. At the minimum readable
    /// size a widely scattered desk can still overflow, so offer every page in a row.
    mutating func resetView(in size: CGSize) {
        zoom = 1
        offset = .zero
        sideBySide = false
        guard infinite, let first = items.first else { return }
        var low = first.center
        var high = first.center
        for item in items {
            low.x = min(low.x, item.center.x)
            low.y = min(low.y, item.center.y)
            high.x = max(high.x, item.center.x)
            high.y = max(high.y, item.center.y)
        }
        offset = CGPoint(x: 0.5 - (low.x + high.x) / 2, y: 0.5 - (low.y + high.y) / 2)
        let bounds = CGRect(origin: .zero, size: size)
        for step in (4...10).reversed() {
            zoom = CGFloat(step) / 10
            if items.allSatisfy({ item in
                let rect = frame(for: item, in: size)
                let angle = CGFloat(item.angle) * .pi / 180
                let width = rect.width * abs(cos(angle)) + rect.height * abs(sin(angle))
                let height = rect.height * abs(cos(angle)) + rect.width * abs(sin(angle))
                return bounds.contains(CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2,
                                              width: width, height: height))
            }) { return }
        }
        sideBySide = true
    }

    mutating func setInfinite(_ enabled: Bool) {
        infinite = enabled
        if !enabled {
            offset = .zero
            for index in items.indices {
                items[index].center.x = min(1, max(0, items[index].center.x))
                items[index].center.y = min(1, max(0, items[index].center.y))
                items[index].angle = 0
            }
        }
    }

    mutating func pin(_ address: PageAddress) {
        if let index = items.firstIndex(where: { $0.id == address }) {
            let existing = items.remove(at: index)
            items.append(existing)
            reveal(address)
            return
        }
        let index = items.count % 4
        let center = CGPoint(x: index % 2 == 0 ? 0.27 : 0.73, y: index < 2 ? 0.38 : 0.65)
        items.append(Item(id: address, center: center))
        reveal(address)
    }

    mutating func relocate(_ old: PageAddress, to new: PageAddress) {
        guard old != new, let index = items.firstIndex(where: { $0.id == old }) else { return }
        let item = items[index]
        if focused == old { focused = new }
        for other in items.indices where items[other].session?.reference == old {
            items[other].session?.reference = new
        }
        if items.contains(where: { $0.id == new }) { items.remove(at: index) }
        else {
            var session = item.session
            session?.viewport?.pageID = new.pageID
            items[index] = Item(id: new, center: item.center, size: item.size, angle: item.angle, session: session)
        }
    }

    mutating func reveal(_ address: PageAddress) {
        guard infinite, let item = items.first(where: { $0.id == address }) else { return }
        offset = CGPoint(x: 0.5 - item.center.x, y: 0.5 - item.center.y)
    }

    mutating func move(_ address: PageAddress, by delta: CGSize) {
        guard let index = items.firstIndex(where: { $0.id == address }) else { return }
        var item = items.remove(at: index)
        item.center.x += delta.width
        item.center.y += delta.height
        settle(&item)
        items.append(item)
    }

    mutating func drag(_ address: PageAddress, translation: CGSize, in size: CGSize) {
        shift(address, by: translation, in: size)
        move(address, by: .zero)
    }

    /// Moves a sheet by a distance on screen and leaves it where it was in the pile, as while it is carried.
    mutating func shift(_ address: PageAddress, by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0,
              let index = items.firstIndex(where: { $0.id == address }) else { return }
        // Start at the visible center even if a resize has pushed the page against an edge.
        let rect = frame(for: items[index], in: size)
        items[index].center = CGPoint(x: 0.5 + ((rect.midX + translation.width) / size.width - 0.5) / zoom - offset.x,
                                      y: 0.5 + ((rect.midY + translation.height) / size.height - 0.5) / zoom - offset.y)
        settle(&items[index])
    }

    /// A bounded desk keeps every sheet on it.
    private func settle(_ item: inout Item) {
        guard !infinite else { return }
        item.center.x = min(1, max(0, item.center.x))
        item.center.y = min(1, max(0, item.center.y))
    }

    /// The row above each page on its card, fixed so that contacts and drawing agree on where the paper starts.
    static let headerHeight: CGFloat = 48

    func frame(for item: Item, in size: CGSize) -> CGRect {
        let width = min(size.width, max(164, min(size.width * 0.44, size.height * 0.53) * zoom * item.size))
        let height = min(size.height, width * 1.25 + Self.headerHeight)
        func origin(_ value: CGFloat, _ available: CGFloat, _ extent: CGFloat) -> CGFloat {
            let raw = (0.5 + (value - 0.5) * zoom) * available - extent / 2
            return infinite ? raw : min(available - extent, max(0, raw))
        }
        return CGRect(x: origin(item.center.x + offset.x, size.width, width),
                      y: origin(item.center.y + offset.y, size.height, height), width: width, height: height)
    }
}
