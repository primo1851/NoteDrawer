import Foundation

enum ReferenceFill {
    // Pixels use premultiplied RGBA. Only edge-connected matching pixels belong to the fill.
    static func mask(rgba: [UInt8], width: Int, height: Int, x: Int, y: Int,
                     tolerance: UInt8) -> [UInt8]? {
        guard RasterLimits.allows(width: width, height: height), rgba.count == width * height * 4,
              (0..<width).contains(x), (0..<height).contains(y) else { return nil }
        let seed = (y * width + x) * 4
        let limits = (0..<4).map { channel in
            let value = Int(rgba[seed + channel])
            return UInt8(max(0, value - Int(tolerance)))...UInt8(min(255, value + Int(tolerance)))
        }
        var mask = [UInt8](repeating: 0, count: width * height)
        func available(_ index: Int) -> Bool {
            guard mask[index] == 0 else { return false }
            let offset = index * 4
            return limits[0].contains(rgba[offset]) && limits[1].contains(rgba[offset + 1])
                && limits[2].contains(rgba[offset + 2]) && limits[3].contains(rgba[offset + 3])
        }
        var pending = [y * width + x]
        while let point = pending.popLast() {
            guard available(point) else { continue }
            let row = point / width * width
            var left = point
            while left > row && available(left - 1) { left -= 1 }
            var next = left
            var above = false
            var below = false
            while next < row + width && available(next) {
                mask[next] = 255
                let up = row > 0 && available(next - width)
                let down = row + width < mask.count && available(next + width)
                if up && !above { pending.append(next - width) }
                if down && !below { pending.append(next + width) }
                above = up
                below = down
                next += 1
            }
        }
        return mask
    }

    /// Grows a fill mask by whole pixels so it tucks under anti-aliased line edges.
    static func grow(_ mask: [UInt8], width: Int, height: Int, by radius: Int) -> [UInt8] {
        guard radius > 0, mask.count == width * height else { return mask }
        var current = mask
        for _ in 0..<min(radius, 16) {
            var next = current
            for y in 0..<height {
                for x in 0..<width where current[y * width + x] == 0 {
                    let near = (x > 0 && current[y * width + x - 1] != 0) || (x + 1 < width && current[y * width + x + 1] != 0)
                        || (y > 0 && current[(y - 1) * width + x] != 0) || (y + 1 < height && current[(y + 1) * width + x] != 0)
                    if near { next[y * width + x] = 255 }
                }
            }
            current = next
        }
        return current
    }

    /// Premultiplied RGBA pixels of one colour wherever the mask is set; colour channels are 0...1.
    static func paint(_ mask: [UInt8], red: Double, green: Double, blue: Double, alpha: Double) -> [UInt8] {
        func byte(_ v: Double) -> UInt8 { UInt8((min(1, max(0, v.isFinite ? v : 0)) * 255).rounded()) }
        let a = min(1, max(0, alpha))
        let colour = [byte(red * a), byte(green * a), byte(blue * a), byte(a)]
        var out = [UInt8](repeating: 0, count: mask.count * 4)
        for i in mask.indices where mask[i] != 0 {
            let m = Double(mask[i]) / 255
            for c in 0..<4 { out[4 * i + c] = UInt8((Double(colour[c]) * m).rounded()) }
        }
        return out
    }

    /// Source-over compositing of premultiplied RGBA buffers of the same size.
    static func over(_ top: [UInt8], _ bottom: [UInt8]) -> [UInt8]? {
        guard top.count == bottom.count, top.count % 4 == 0 else { return nil }
        var out = bottom
        for p in stride(from: 0, to: top.count, by: 4) {
            let keep = 255 - Int(top[p + 3])
            for c in 0..<4 { out[p + c] = UInt8(min(255, Int(top[p + c]) + (Int(bottom[p + c]) * keep + 127) / 255)) }
        }
        return out
    }
}
