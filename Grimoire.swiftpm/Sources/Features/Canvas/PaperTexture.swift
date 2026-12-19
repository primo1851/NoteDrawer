import UIKit

/// Turns a PaperFinish into pixels: a seamless tile of the tinted grain, 128 points
/// across, shared by the canvas, thumbnails and exports so they all match.
@MainActor enum PaperTexture {
    static let tilePoints: CGFloat = 128
    private static var tiles: [PaperFinish: [GrainStrength: UIImage]] = [:]

    static func base(_ finish: PaperFinish) -> UIColor {
        let tint = finish.tint
        return UIColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: 1)
    }

    static func tile(_ finish: PaperFinish, strength: GrainStrength) -> UIImage {
        if let cached = tiles[finish]?[strength] { return cached }
        let size = PaperGrain.tileSize
        let grain = PaperGrain.tile(finish, size: size, strength: strength)
        let tint = finish.tint
        var bytes = [UInt8](repeating: 255, count: size * size * 4)
        for index in 0..<(size * size) {
            let value = Double(grain[index])
            bytes[index * 4] = UInt8(max(0, min(255, (tint.red * value * 255).rounded())))
            bytes[index * 4 + 1] = UInt8(max(0, min(255, (tint.green * value * 255).rounded())))
            bytes[index * 4 + 2] = UInt8(max(0, min(255, (tint.blue * value * 255).rounded())))
        }
        let image: UIImage
        if let provider = CGDataProvider(data: Data(bytes) as CFData),
           let space = CGColorSpace(name: CGColorSpace.sRGB),
           let cg = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
            image = UIImage(cgImage: cg, scale: CGFloat(size) / tilePoints, orientation: .up)
        } else {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2), format: format).image { context in
                base(finish).setFill(); context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            }
        }
        tiles[finish, default: [:]][strength] = image
        return image
    }

    /// For a view's background: tiles in the view's own coordinates, so it zooms with the page.
    static func patternColor(_ finish: PaperFinish, strength: GrainStrength) -> UIColor {
        UIColor(patternImage: tile(finish, strength: strength))
    }

    /// Fills a page rectangle in page coordinates, at any export or thumbnail scale.
    static func fill(_ finish: PaperFinish, strength: GrainStrength, in rect: CGRect, context: CGContext) {
        context.saveGState()
        base(finish).setFill()
        context.fill(rect)
        context.clip(to: rect)
        if let cg = tile(finish, strength: strength).cgImage {
            context.draw(cg, in: CGRect(x: rect.minX, y: rect.minY, width: tilePoints, height: tilePoints), byTiling: true)
        }
        context.restoreGState()
    }
}
