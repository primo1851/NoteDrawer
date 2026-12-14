import SwiftUI
import UIKit

@MainActor struct ReferenceFillPanel: View {
    let page: DomainPage
    let reference: DomainLayer
    let ink: Color
    let apply: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var threshold = 0.12
    @State private var point: CGPoint?
    @State private var preview: UIImage?
    @State private var fill: UIImage?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack {
                Text("Tap a region on " + reference.name + " to fill beneath it.")
                GeometryReader { geometry in
                    let scale = min(geometry.size.width / CGFloat(page.width), geometry.size.height / CGFloat(page.height))
                    let size = CGSize(width: CGFloat(page.width) * scale, height: CGFloat(page.height) * scale)
                    ZStack {
                        Color.white
                        if let fill { Image(uiImage: fill).resizable() }
                        if let preview { Image(uiImage: preview).resizable() }
                    }.frame(width: size.width, height: size.height)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            point = CGPoint(x: location.x / size.width, y: location.y / size.height)
                            refresh()
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack {
                    Text("Threshold")
                    Slider(value: $threshold, in: 0...1, onEditingChanged: { editing in if !editing { refresh() } })
                        .accessibilityLabel("Fill threshold")
                    Text(threshold, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
                if failed { Text("The fill could not be rendered at this resolution.").foregroundStyle(.red) }
            }.padding().navigationTitle("Reference fill")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Add fill layer", action: commit).disabled(fill == nil) }
                }
        }.onAppear {
            guard let full = page.rasterPixels else { failed = true; return }
            let ratio = min(1, 768.0 / Double(max(full.width, full.height)))
            let size = PagePixels(width: max(1, Int(Double(full.width) * ratio)), height: max(1, Int(Double(full.height) * ratio)))
            preview = LayerEffectRendering.isolated(reference, page: page, pixels: size)
            failed = preview == nil
        }
    }

    private func refresh() {
        guard let image = preview?.cgImage, let point else { return }
        fill = render(image, at: point)
        failed = fill == nil
    }

    private func commit() {
        guard let point, let pixels = page.rasterPixels,
              let image = LayerEffectRendering.isolated(reference, page: page, pixels: pixels)?.cgImage,
              let data = render(image, at: point)?.pngData() else { failed = true; return }
        apply(data)
        dismiss()
    }

    private func render(_ image: CGImage, at point: CGPoint) -> UIImage? {
        let w = image.width, h = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let read = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard read, let mask = ReferenceFill.mask(rgba: bytes, width: w, height: h,
            x: min(w - 1, max(0, Int(point.x * CGFloat(w)))), y: min(h - 1, max(0, Int(point.y * CGFloat(h)))),
            tolerance: UInt8((threshold * 255).rounded())) else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard let converted = UIColor(ink).cgColor.converted(to: space, intent: .defaultIntent, options: nil),
              UIColor(cgColor: converted).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(1, max(0, v)) * 255).rounded()) }
        let color = (byte(r * a), byte(g * a), byte(b * a), byte(a))
        for i in mask.indices {
            let pixel: (UInt8, UInt8, UInt8, UInt8) = mask[i] == 0 ? (0, 0, 0, 0) : color
            bytes[4*i] = pixel.0
            bytes[4*i+1] = pixel.1
            bytes[4*i+2] = pixel.2
            bytes[4*i+3] = pixel.3
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let result = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4*w,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: result)
    }
}
