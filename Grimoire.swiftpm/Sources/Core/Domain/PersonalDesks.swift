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

    mutating func removeCurrent() {
        guard desks.count > 1 else { return }
        desks.remove(at: selected)
        selected = min(selected, desks.count - 1)
    }
}

struct PersonalDesk: Identifiable, Codable, Equatable {
    struct Item: Identifiable, Codable, Equatable {
        let id: PageAddress
        var center: CGPoint
        var size: CGFloat = 1
        var angle: Double = 0
    }

    var id = UUID()
    var name: String
    var infinite = false
    var sideBySide = false
    var zoom: CGFloat = 1
    var offset: CGPoint = .zero
    var items: [Item] = []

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
        if items.contains(where: { $0.id == new }) { items.remove(at: index) }
        else { items[index] = Item(id: new, center: item.center, size: item.size, angle: item.angle) }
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
        if !infinite {
            item.center.x = min(1, max(0, item.center.x))
            item.center.y = min(1, max(0, item.center.y))
        }
        items.append(item)
    }

    mutating func drag(_ address: PageAddress, translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0,
              let index = items.firstIndex(where: { $0.id == address }) else { return }
        // Start at the visible center even if a resize has pushed the page against an edge.
        let rect = frame(for: items[index], in: size)
        items[index].center = CGPoint(x: 0.5 + (rect.midX / size.width - 0.5) / zoom - offset.x,
                                      y: 0.5 + (rect.midY / size.height - 0.5) / zoom - offset.y)
        move(address, by: CGSize(width: translation.width / size.width / zoom,
                                 height: translation.height / size.height / zoom))
    }

    func frame(for item: Item, in size: CGSize) -> CGRect {
        let width = min(size.width, max(164, min(size.width * 0.44, size.height * 0.53) * zoom * item.size))
        let height = min(size.height, width * 1.25 + 48)
        func origin(_ value: CGFloat, _ available: CGFloat, _ extent: CGFloat) -> CGFloat {
            let raw = (0.5 + (value - 0.5) * zoom) * available - extent / 2
            return infinite ? raw : min(available - extent, max(0, raw))
        }
        return CGRect(x: origin(item.center.x + offset.x, size.width, width),
                      y: origin(item.center.y + offset.y, size.height, height), width: width, height: height)
    }
}
