import Foundation

/// Numeric metadata from the user-supplied HH Parallel Pens archive.
/// The brush archive, shapes, grain and previews are not bundled with the app.
func verifyHalftoneParallelAudit() {
    let cases: [(name: String, pressure: Double, grain: Double, grainMode: String)] = [
        ("Parallel Clean Tilt", 0.050000011920928955, 0, "1"),
        ("Parallel Real Tilt", 0, 0.6066552996635437, "27"),
        ("Parallel Streaky Tilt", 0.05500000715255737, 0.12999999523162842, "27")
    ]
    for item in cases {
        let properties = ["paintOpacity": "1", "minOpacity": "0", "maxOpacity": "1",
                          "grainDepth": String(item.grain), "grainBlendMode": item.grainMode,
                          "renderingMaxTransfer": "true", "renderingModulatedTransfer": "true",
                          "dynamicsGlazedFlow": "0.8999999761581421", "shapeCount": "0.5",
                          "shapeCountJitter": "0", "shapeScatter": "0", "shapeRandomise": "false"]
        precondition(BrushImportReport.procreateOpacity(properties) == 1)
        precondition(BrushImportReport.procreateStampCount(properties) == 8)
        precondition(BrushImportReport.stacksInPlace(properties))
        let flow = BrushImportReport.stackedFlow(BrushImportReport.procreateFlow(properties), count: 8)
        precondition(flow > 0.99999 && flow <= 1)
        let report = BrushImportReport.procreate(properties)
        // Glazed max transfer now draws as Intense, so it is no longer reported as lost.
        precondition(!report.contains { $0.title == "Rendering mode" })
        precondition(BrushIntense.requested(properties))
        precondition(report.contains { $0.title == "Grain blend mode" } == (item.grainMode == "27"))
        let light = BrushSensors.pressure(0, gamma: 1, curve: nil, response: Float(item.pressure), enabled: item.pressure > 0)
        let firm = BrushSensors.pressure(1, gamma: 1, curve: nil, response: Float(item.pressure), enabled: item.pressure > 0)
        precondition(abs(Double(light) - (1 - item.pressure)) < 0.000001 && firm == 1)
    }

    let diameter = 2.4 * PenFeel.pointsPerMillimetre
    let own = PenFeel.profile(.parallel, width: diameter, angle: 40)
    precondition(!own.pressureEnabled && own.nib?.followsAzimuth == false && own.nib?.followsRoll != true)
    precondition(own.radius(diameter: diameter, pressure: 0, globalGamma: 1) ==
                 own.radius(diameter: diameter, pressure: 1, globalGamma: 1))
    let continuous = PenFeel.continuousParallel(own, diameter: diameter)
    let originalHairline = (own.nib?.thickness ?? 0) * diameter / PenFeel.pointsPerMillimetre
    let continuousHairline = (continuous?.nib?.thickness ?? 0) * diameter / PenFeel.pointsPerMillimetre
    precondition(abs(originalHairline - 0.192) < 0.000001)
    precondition(abs(continuousHairline - 0.5) < 0.000001)
    for (width, height, angle) in [(16.0, 266.0, -Double.pi / 2), (174.0, 8.0, 0)] {
        let imported = VectorNib.fromTip(width: width, height: height, offset: angle, followsAzimuth: true)
        precondition(imported?.followsAzimuth == true)
        precondition(abs(imported?.direction(azimuth: 0) ?? 100) < 0.000001)
        precondition(abs((imported?.direction(azimuth: .pi / 4) ?? 100) - .pi / 4) < 0.000001)
    }
    print("PASS: HH Parallel metadata, pressure ranges, grain warnings and native nib hairlines and orientation")
}
