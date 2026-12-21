import CoreImage
import SwiftUI
import UIKit

/// Colour and tone adjustments for one layer, applied to its pixels. Transparent areas stay
/// transparent: every result is masked by the layer's own alpha.
@MainActor struct ImageAdjustmentPanel: View {
    let layer: DomainLayer
    /// True when applying will turn an ink or vector layer into an image layer.
    var convertsLayer = false
    let apply: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var values = ColorAdjustment()
    @State private var gradientStart = Color(red: 0.12, green: 0.08, blue: 0.3) // content color
    @State private var gradientEnd = Color(red: 1, green: 0.86, blue: 0.55) // content color
    @State private var source: CIImage?
    @State private var preview: UIImage?
    @State private var failed = false
    private static let context = CIContext()

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: .infinity)
                        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)) // content color
                        .accessibilityLabel("Adjusted preview")
                }
                ScrollView {
                    VStack(spacing: 8) {
                        group("Color") {
                            adjustment("Hue", $values.hue, -180...180, format: "%.0f°")
                            adjustment("Saturation", $values.saturation, 0...2)
                            adjustment("Brightness", $values.brightness, -1...1)
                            adjustment("Contrast", $values.contrast, 0.25...2)
                            adjustment("Exposure", $values.exposure, -2...2)
                        }
                        group("Curves") {
                            adjustment("Shadows", $values.shadows, -0.5...0.5)
                            adjustment("Midtones", $values.midtones, -0.5...0.5)
                            adjustment("Highlights", $values.highlights, -0.5...0.5)
                        }
                        group("Gradient map") {
                            Toggle("Map tones to a gradient", isOn: $values.gradientMap)
                                .onChange(of: values.gradientMap) { _, _ in updatePreview() }
                            if values.gradientMap {
                                HStack {
                                    ColorPicker("Shadows", selection: $gradientStart, supportsOpacity: false)
                                    ColorPicker("Lights", selection: $gradientEnd, supportsOpacity: false)
                                }.onChange(of: gradientStart) { _, _ in updatePreview() }
                                    .onChange(of: gradientEnd) { _, _ in updatePreview() }
                                adjustment("Strength", $values.gradientStrength, 0...1)
                            }
                        }
                        group("Detail") {
                            adjustment("Blur", $values.blur, 0...30)
                            adjustment("Sharpen", $values.sharpness, 0...2)
                        }
                    }
                }.frame(maxHeight: 360)
                if convertsLayer {
                    Text("Applying turns this layer into an image at page resolution. Undo restores it.")
                        .manuscriptNote(.caption)
                }
                if failed { Text("This layer could not be processed.").foregroundStyle(ReleaseAppearance.accent) }
                Button("Reset adjustments") {
                    values = ColorAdjustment()
                    updatePreview()
                }.disabled(!values.changed)
            }.padding(ReleaseAppearance.Spacing.inset)
                .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent)
                .navigationTitle("Adjust colors")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            guard let image = render(fullSize: true), let data = image.pngData() else { failed = true; return }
                            apply(data)
                            dismiss()
                        }.disabled(!values.changed || source == nil)
                    }
                }
        }.onAppear {
            if let data = layer.payload { source = CIImage(data: data, options: [.applyOrientationProperty: true]) }
            updatePreview()
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).rubricHeading()
            content()
        }.padding(.vertical, ReleaseAppearance.Spacing.small)
    }

    private func adjustment(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, format: String = "%.2f") -> some View {
        HStack {
            Text(title).frame(width: 96, alignment: .leading)
            Slider(value: value, in: range, onEditingChanged: { editing in if !editing { updatePreview() } })
                .accessibilityLabel(title)
            Text(String(format: format, value.wrappedValue)).monospacedDigit().frame(width: 52, alignment: .trailing)
        }
    }

    private func updatePreview() {
        preview = render(fullSize: false)
        failed = preview == nil
    }

    private func vector(_ color: Color) -> CIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return CIColor(red: r, green: g, blue: b)
    }

    private func render(fullSize: Bool) -> UIImage? {
        guard var image = source, image.extent.width > 0, image.extent.height > 0 else { return nil }
        let scale = fullSize ? 1 : min(1, 768 / max(image.extent.width, image.extent.height))
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let bounds = image.extent
        let original = image
        let v = values
        if v.exposure != 0 { image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": v.exposure]) }
        if v.saturation != 1 || v.brightness != 0 || v.contrast != 1 {
            image = image.applyingFilter("CIColorControls", parameters: [
                "inputSaturation": v.saturation, "inputBrightness": v.brightness, "inputContrast": v.contrast])
        }
        if v.hue != 0 { image = image.applyingFilter("CIHueAdjust", parameters: ["inputAngle": v.hue * .pi / 180]) }
        if v.curved {
            let points = v.curvePoints
            var parameters: [String: Any] = [:]
            for (i, p) in points.enumerated() { parameters["inputPoint\(i)"] = CIVector(x: CGFloat(p.x), y: CGFloat(p.y)) }
            image = image.applyingFilter("CIToneCurve", parameters: parameters)
        }
        if v.gradientMap && v.gradientStrength > 0 {
            let mapped = image.applyingFilter("CIFalseColor", parameters: [
                "inputColor0": vector(gradientStart), "inputColor1": vector(gradientEnd)])
            image = v.gradientStrength >= 1 ? mapped
                : image.applyingFilter("CIDissolveTransition", parameters: [
                    kCIInputTargetImageKey: mapped, kCIInputTimeKey: v.gradientStrength])
        }
        if v.blur > 0 {
            image = image.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": v.blur * Double(scale)]).cropped(to: bounds)
        }
        if v.sharpness > 0 { image = image.applyingFilter("CISharpenLuminance", parameters: ["inputSharpness": v.sharpness]) }
        // Keep the layer's own transparency; blur is the one adjustment allowed to soften edges.
        if v.blur == 0 {
            image = image.cropped(to: bounds).unpremultiplyingAlpha().applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
            image = image.applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty().cropped(to: bounds), kCIInputMaskImageKey: original])
        }
        guard let cg = Self.context.createCGImage(image, from: bounds) else { return nil }
        return UIImage(cgImage: cg)
    }
}
