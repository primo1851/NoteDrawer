import Foundation

/// How much memory decoded book pictures may hold (KAN-75). A count limit alone let 60 large
/// pictures take over a gigabyte; this caps the bytes instead, as KOReader and Krita do.
enum ImageCacheBudget {
    static let floor = 48 * 1024 * 1024
    static let ceiling = 384 * 1024 * 1024

    /// A tenth of the device's memory, between 48 MB and 384 MB.
    static func bytes(physicalMemory: UInt64) -> Int {
        let tenth = physicalMemory / 10
        return Int(min(UInt64(ceiling), max(UInt64(floor), tenth)))
    }

    /// The decoded size of a picture: four bytes a pixel, at its scale.
    static func cost(width: Double, height: Double, scale: Double) -> Int {
        guard width.isFinite, height.isFinite, scale.isFinite, width > 0, height > 0 else { return 0 }
        let pixels = (width * max(1, scale)) * (height * max(1, scale))
        return Int(min(Double(Int.max / 8), pixels * 4))
    }
}
