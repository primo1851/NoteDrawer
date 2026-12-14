import CoreImage
import SwiftUI
import UIKit

@MainActor struct ImageAdjustmentPanel: View {
    let layer: DomainLayer
    let apply: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var exposure = 0.0
    @State private var saturation = 1.0
    @State private var blur = 0.0
    @State private var sharpness = 0.0
    @State private var source: CIImage?
    @State private var preview: UIImage?
    @State private var failed = false
    private static let context = CIContext()
    private var changed: Bool { exposure != 0 || saturation != 1 || blur != 0 || sharpness != 0 }

    var body: some View {
        NavigationStack {
            VStack {
                if let preview { Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: .infinity) }
                adjustment("Exposure", $exposure, -2...2)
                adjustment("Saturation", $saturation, 0...2)
                adjustment("Blur", $blur, 0...30)
                adjustment("Sharpen", $sharpness, 0...2)
                if failed { Text("This image could not be processed.").foregroundStyle(.red) }
                Button("Reset adjustments") {
                    exposure = 0; saturation = 1; blur = 0; sharpness = 0
                    updatePreview()
                }.disabled(!changed)
            }.padding().navigationTitle("Adjust image")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            guard let image = render(fullSize: true), let data = image.pngData() else { failed = true; return }
                            apply(data)
                            dismiss()
                        }.disabled(!changed || source == nil)
                    }
                }
        }.onAppear {
            if let data = layer.payload { source = CIImage(data: data, options: [.applyOrientationProperty: true]) }
            updatePreview()
        }
    }

    private func adjustment(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).frame(width: 88, alignment: .leading)
            Slider(value: value, in: range, onEditingChanged: { editing in if !editing { updatePreview() } })
                .accessibilityLabel(title)
            Text(value.wrappedValue, format: .number.precision(.fractionLength(2))).monospacedDigit()
        }
    }

    private func updatePreview() {
        preview = render(fullSize: false)
        failed = preview == nil
    }

    private func render(fullSize: Bool) -> UIImage? {
        guard var image = source, image.extent.width > 0, image.extent.height > 0 else { return nil }
        let scale = fullSize ? 1 : min(1, 768 / max(image.extent.width, image.extent.height))
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let bounds = image.extent
        if exposure != 0 { image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": exposure]) }
        if saturation != 1 { image = image.applyingFilter("CIColorControls", parameters: ["inputSaturation": saturation]) }
        if blur > 0 {
            image = image.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": blur * Double(scale)]).cropped(to: bounds)
        }
        if sharpness > 0 { image = image.applyingFilter("CISharpenLuminance", parameters: ["inputSharpness": sharpness]) }
        guard let cg = Self.context.createCGImage(image, from: bounds) else { return nil }
        return UIImage(cgImage: cg)
    }
}
