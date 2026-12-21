import SwiftUI
import UIKit

@MainActor struct ReferenceFillPanel: View {
    let page: DomainPage
    let reference: DomainLayer
    let ink: Color
    /// The fill image, and whether it goes above the layer rather than beneath it.
    let apply: (Data, Bool) -> Void
    enum Sample: String, CaseIterable { case layer = "This layer", all = "All visible layers" }
    @Environment(\.dismiss) private var dismiss
    @State private var threshold = 0.12
    @State private var point: CGPoint?
    @State private var preview: UIImage?
    @State private var fill: UIImage?
    @State private var failed = false
    @State private var sample = Sample.layer
    @State private var grow = 1.0
    @State private var above = false

    var body: some View {
        NavigationStack {
            VStack {
                Text("Tap an enclosed area to fill it with the current color.")
                Picker("Sample", selection: $sample) {
                    ForEach(Sample.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).onChange(of: sample) { _, _ in loadPreview(); refresh() }
                GeometryReader { geometry in
                    let scale = min(geometry.size.width / CGFloat(page.width), geometry.size.height / CGFloat(page.height))
                    let size = CGSize(width: CGFloat(page.width) * scale, height: CGFloat(page.height) * scale)
                    ZStack {
                        Color.white // content color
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
                HStack {
                    Text("Grow")
                    Slider(value: $grow, in: 0...4, step: 1, onEditingChanged: { editing in if !editing { refresh() } })
                        .accessibilityLabel("Grow fill under line edges")
                    Text("\(Int(grow)) px").monospacedDigit()
                }
                Picker("Place", selection: $above) {
                    Text("Beneath " + reference.name).tag(false)
                    Text("Above " + reference.name).tag(true)
                }.pickerStyle(.segmented)
                if failed { Text("The fill could not be rendered at this resolution.").foregroundStyle(ReleaseAppearance.accent) }
            }.padding(ReleaseAppearance.Spacing.inset)
                .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent)
                .navigationTitle("Fill")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Add fill layer", action: commit).disabled(fill == nil) }
                }
        }.onAppear(perform: loadPreview)
    }

    private func source(_ pixels: PagePixels) -> UIImage? {
        sample == .all ? LayerEffectRendering.visibleLayers(page: page, pixels: pixels)
            : LayerEffectRendering.isolated(reference, page: page, pixels: pixels)
    }

    private func loadPreview() {
        guard let full = page.rasterPixels else { failed = true; return }
        let ratio = min(1, 768.0 / Double(max(full.width, full.height)))
        let size = PagePixels(width: max(1, Int(Double(full.width) * ratio)), height: max(1, Int(Double(full.height) * ratio)))
        preview = source(size)
        failed = preview == nil
    }

    private func refresh() {
        guard let image = preview?.cgImage, let point else { return }
        fill = render(image, at: point)
        failed = fill == nil
    }

    private func commit() {
        guard let point, let pixels = page.rasterPixels,
              let image = source(pixels)?.cgImage,
              let data = render(image, at: point, scale: Double(pixels.width) / Double(max(1, preview?.cgImage?.width ?? pixels.width)))?.pngData() else { failed = true; return }
        apply(data, above)
        dismiss()
    }

    private func render(_ image: CGImage, at point: CGPoint, scale: Double = 1) -> UIImage? {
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
        guard read, let found = ReferenceFill.mask(rgba: bytes, width: w, height: h,
            x: min(w - 1, max(0, Int(point.x * CGFloat(w)))), y: min(h - 1, max(0, Int(point.y * CGFloat(h)))),
            tolerance: UInt8((threshold * 255).rounded())) else { return nil }
        let mask = ReferenceFill.grow(found, width: w, height: h, by: Int((grow * max(1, scale)).rounded()))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard let converted = UIColor(ink).cgColor.converted(to: space, intent: .defaultIntent, options: nil),
              UIColor(cgColor: converted).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        bytes = ReferenceFill.paint(mask, red: Double(r), green: Double(g), blue: Double(b), alpha: Double(a))
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let result = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4*w,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: result)
    }
}
