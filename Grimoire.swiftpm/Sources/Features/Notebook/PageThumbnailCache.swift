import UIKit

/// Remembers rendered page thumbnails so panels, the Library and link cards reopen
/// without drawing every page again. An entry is reused only while the page is
/// unchanged and its ink is shown the same way; comparing pages is far cheaper than rendering one.
@MainActor enum PageThumbnailCache {
    private final class Entry {
        let page: DomainPage
        let look: InkLook
        let image: UIImage
        init(page: DomainPage, look: InkLook, image: UIImage) { self.page = page; self.look = look; self.image = image }
    }

    private static let images: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 300
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    private static func key(_ page: DomainPage, _ maxDimension: Int, _ variant: String) -> NSString {
        "\(page.id.uuidString)-\(maxDimension)-\(variant)" as NSString
    }

    /// A thumbnail already drawn for exactly this page, or nil.
    static func cached(_ page: DomainPage, maxDimension: Int, variant: String = "") -> UIImage? {
        guard let entry = images.object(forKey: key(page, maxDimension, variant)),
              entry.look == (entry.look.moment.isFinite ? InkLook.current : InkLook.current.settings), entry.page == page else { return nil }
        return entry.image
    }

    /// The cached thumbnail, or a newly drawn one that is then remembered.
    static func image(_ page: DomainPage, maxDimension: Int, variant: String = "") -> UIImage? {
        if let hit = cached(page, maxDimension: maxDimension, variant: variant) { return hit }
        InkLook.drewWetInk = false
        guard let image = ProofExport.thumbnail(page, maxDimension: maxDimension) else { return nil }
        // A page whose ink is still drying is drawn again when its shade changes.
        let look = InkLook.drewWetInk ? InkLook.current : InkLook.current.settings
        let pixels = image.size.width * image.size.height * image.scale * image.scale
        images.setObject(Entry(page: page, look: look, image: image), forKey: key(page, maxDimension, variant), cost: Int(pixels * 4))
        return image
    }

    static func removeAll() { images.removeAllObjects() }
}
