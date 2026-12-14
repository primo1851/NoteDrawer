import Foundation

enum ReferenceFill {
    // Pixels use premultiplied RGBA. Only edge-connected matching pixels belong to the fill.
    static func mask(rgba: [UInt8], width: Int, height: Int, x: Int, y: Int,
                     tolerance: UInt8) -> [UInt8]? {
        guard width > 0, height > 0, width <= 8192, height <= 8192,
              width * height <= 16_000_000, rgba.count == width * height * 4,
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
}
