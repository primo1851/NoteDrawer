import Foundation

/// What an imported Procreate brush uses that Grimoire does not reproduce, so the
/// person knows why a stroke may differ from the original. Each item names a
/// setting group the way Procreate's Brush Studio does, and says what Grimoire does instead.
enum BrushImportReport {
    struct Item: Equatable, Hashable {
        let title: String
        let detail: String
    }

    static func procreate(_ properties: [String: String]) -> [Item] {
        func number(_ key: String) -> Double {
            guard let value = properties[key].flatMap(Double.init), value.isFinite else { return 0 }
            return value
        }
        func flag(_ key: String) -> Bool { ["true", "1", "yes"].contains(properties[key]?.lowercased() ?? "") }
        func set(_ key: String) -> Bool { abs(number(key)) > 0.005 }
        var items: [Item] = []
        if set("blendMode") {
            items.append(Item(title: "Blend mode",
                              detail: "The brush paints in Normal. Put the stroke on its own layer and set the layer's blend mode instead."))
        }
        if set("dynamicsMix") || number("dynamicsLoad") > 0.05 {
            items.append(Item(title: "Wet mixing",
                              detail: "Off by default. Brush Studio › Wet mixing can load an approximation."))
        }
        if set("dynamicsPressureBleed") {
            items.append(Item(title: "Pressure bleed", detail: "Not reproduced; light pressure paints at full strength."))
        }
        if set("textureBrightness") || set("textureContrast") {
            items.append(Item(title: "Grain brightness and contrast",
                              detail: "The grain is used as drawn in the archive, without these adjustments."))
        }
        if let mode = properties["grainBlendMode"].flatMap(Int.init), mode != 1 {
            items.append(Item(title: "Grain blend mode", detail: "Grain is multiplied into the stroke."))
        }
        if set("textureApplication") || flag("textureOffsetJitter") {
            items.append(Item(title: "Grain application", detail: "Texturized grain and grain offset jitter are not reproduced."))
        }
        // Intense glaze (max transfer) is reproduced by the Intense ink accumulation (KAN-84).
        if !flag("renderingMaxTransfer") && flag("renderingModulatedTransfer") {
            items.append(Item(title: "Rendering mode",
                              detail: "Intense blending draws as a light glaze."))
        }
        if set("dynamicsPressureSmoothing") {
            items.append(Item(title: "Pressure smoothing",
                              detail: "Grimoire's own pressure smoothing applies; set it in Brush Studio › Pressure."))
        }
        if set("dynamicsPressureOpacityTransfer") {
            items.append(Item(title: "Pressure flow", detail: "Pressure changes size and opacity, not flow."))
        }
        if set("taperStartLength") || set("taperEndLength") {
            items.append(Item(title: "Touch tapers",
                              detail: "Apple Pencil tapers are carried over; finger strokes are not tapered."))
        }
        if set("plotJitterLongitudinal") || set("plotSpacingJitter") {
            items.append(Item(title: "Jitter along the stroke",
                              detail: "Sideways jitter is kept; spacing and lengthwise jitter are not."))
        }
        if procreateStampCount(properties) > 1 && !stacksInPlace(properties) {
            items.append(Item(title: "Shape count", detail: "One shape is stamped at each point; scattered copies are not drawn."))
        }
        let colour = properties.keys.filter { key in
            (key.hasPrefix("dynamicsColor") || key.hasPrefix("dynamicsStamp")
                || (key.hasPrefix("dynamicsJitter") && !["dynamicsJitterSize", "dynamicsJitterOpacity"].contains(key))
                || ["dynamicsPressureHue", "dynamicsPressureSaturation", "dynamicsPressureBrightness",
                    "dynamicsPressureSecondaryColor", "dynamicsTiltHue", "dynamicsTiltSaturation",
                    "dynamicsTiltBrightness", "dynamicsTiltSecondaryColor"].contains(key)) && set(key)
        }
        if !colour.isEmpty {
            items.append(Item(title: "Colour dynamics", detail: "Strokes use the chosen colour without hue or brightness jitter."))
        }
        return items
    }

    /// One line for a whole set: the groups most brushes lose come first.
    static func summary(_ reports: [[Item]]) -> String? {
        var counts: [String: Int] = [:]
        for report in reports { for title in Set(report.map(\.title)) { counts[title, default: 0] += 1 } }
        guard !counts.isEmpty else { return nil }
        let affected = reports.filter { !$0.isEmpty }.count
        let groups = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { "\($0.key.lowercased()) (\($0.value))" }
        let brushes = affected == 1 ? "1 brush uses" : "\(affected) brushes use"
        return "\(brushes) settings Grimoire does not reproduce yet: " + groups.joined(separator: ", ")
            + ". Open a brush in Brush Studio › Properties for details."
    }

    /// Procreate keeps the opacity slider inside the brush's minimum and maximum, as it does for size.
    static func procreateOpacity(_ properties: [String: String]) -> Double {
        func number(_ key: String, _ fallback: Double) -> Double {
            guard let value = properties[key].flatMap(Double.init), value.isFinite else { return fallback }
            return value
        }
        let low = min(1, max(0, number("minOpacity", 0)))
        let high = min(1, max(low, number("maxOpacity", 1)))
        let fraction = min(1, max(0, number("paintOpacity", 1)))
        return min(1, max(0.05, low + (high - low) * fraction))
    }

    /// Current archives write the flow as dynamicsGlazedFlow; older ones as dynamicsGlazeFlow.
    static func procreateFlow(_ properties: [String: String]) -> Double {
        let raw = (properties["dynamicsGlazedFlow"] ?? properties["dynamicsGlazeFlow"]).flatMap(Double.init) ?? 1
        return raw.isFinite ? min(1, max(0.05, raw)) : 1
    }

    /// Procreate stores Shape › Count (1 to 16) as a fraction of 16.
    static func procreateStampCount(_ properties: [String: String]) -> Int {
        guard let value = properties["shapeCount"].flatMap(Double.init), value.isFinite else { return 1 }
        return max(1, min(16, Int((value * 16).rounded())))
    }

    /// Several shapes stamped at the same spot, with no scatter or random rotation between
    /// them, build up like one shape at a higher flow. Parallel pens rely on this to paint
    /// solid black through a thin nib.
    static func stacksInPlace(_ properties: [String: String]) -> Bool {
        func number(_ key: String) -> Double { properties[key].flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? 0 }
        let random = ["true", "1"].contains(properties["shapeRandomise"]?.lowercased() ?? "")
        return abs(number("shapeScatter")) < 0.005 && abs(number("shapeCountJitter")) < 0.005 && !random
    }

    static func stackedFlow(_ flow: Double, count: Int) -> Double {
        let f = min(1, max(0, flow.isFinite ? flow : 1))
        return min(1, max(0.05, 1 - pow(1 - f, Double(max(1, min(16, count))))))
    }

    /// Grain depth moved from textureDepth to grainDepth in later archives.
    static func procreateGrainDepth(_ properties: [String: String]) -> String? {
        properties["textureDepth"] ?? properties["grainDepth"]
    }
}
