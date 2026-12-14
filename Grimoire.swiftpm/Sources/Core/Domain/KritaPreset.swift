import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

enum KritaImportError: LocalizedError {
    case invalid(String), unsupported(String)
    var errorDescription: String? { switch self { case .invalid(let reason): return "Invalid Krita preset: \(reason)"; case .unsupported(let reason): return "Unsupported Krita preset: \(reason)" } }
}

// PNG text chunks: preset XML is metadata, never the thumbnail itself.
enum KritaPNGText {
    static func preset(_ data: Data, inflate: (Data) throws -> Data) throws -> String {
        let bytes = [UInt8](data)
        guard bytes.count >= 20, Array(bytes.prefix(8)) == [137,80,78,71,13,10,26,10] else { throw KritaImportError.invalid("PNG signature") }
        var p = 8
        while p <= bytes.count - 12 {
            let n = (0..<4).reduce(0) { ($0 << 8) | Int(bytes[p+$1]) }
            guard n <= bytes.count-p-12 else { throw KritaImportError.invalid("truncated PNG chunk") }
            let type = String(decoding: bytes[(p+4)..<(p+8)], as: UTF8.self)
            if ["tEXt","zTXt","iTXt"].contains(type), n <= 16_000_000 {
                let chunk = Array(bytes[(p+8)..<(p+8+n)])
                if let zero = chunk.firstIndex(of:0), String(decoding:chunk[..<zero],as:UTF8.self) == "preset" {
                    var xml: Data
                    if type == "tEXt" { xml = Data(chunk.dropFirst(zero+1)) }
                    else if type == "zTXt" {
                        guard zero+2 <= chunk.count, chunk[zero+1] == 0 else { throw KritaImportError.invalid("PNG compression method") }
                        xml = try inflate(Data(chunk.dropFirst(zero+2)))
                    } else {
                        let start=zero+1
                        guard start+2 <= chunk.count, chunk[start] <= 1, chunk[start+1] == 0,
                              let languageEnd=chunk[(start+2)...].firstIndex(of:0),
                              let keywordEnd=chunk[(languageEnd+1)...].firstIndex(of:0) else { throw KritaImportError.invalid("iTXt header") }
                        let payload=Data(chunk.dropFirst(keywordEnd+1))
                        xml = chunk[start] == 1 ? try inflate(payload) : payload
                    }
                    guard xml.count <= 4_000_000, let text=String(data:xml,encoding:.utf8) ?? String(data:xml,encoding:.isoLatin1), !text.isEmpty else { throw KritaImportError.invalid("preset XML") }
                    return text
                }
            }
            if type == "IEND" { break }; p += n+12
        }
        throw KritaImportError.invalid("missing preset metadata")
    }
}

private final class KritaXML: NSObject, XMLParserDelegate {
    struct Sensor {
        let attributes: [String: String]
        var curve: String?
    }

    var attributes: [String: [String: String]] = [:]
    var params: [String: String] = [:]
    var sensors: [Sensor] = []
    private var key: String?
    private var text = ""
    private var curveText: String?
    private var sensorStack: [Int?] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes a: [String:String]) {
        let element = elementName.lowercased()
        if attributes[element] == nil { attributes[element] = a }
        switch element {
        case "param":
            if let name = a["name"] { key = name; text = "" }
        case "curve":
            curveText = ""
        case "params", "childsensor", "sensor":
            if let id = a["id"], id != "sensorslist" {
                sensorStack.append(sensors.count)
                sensors.append(Sensor(attributes: a))
            } else {
                sensorStack.append(nil)
            }
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if curveText != nil { curveText?.append(string) }
        if key != nil { text.append(string) }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { if let value=String(data:CDATABlock,encoding:.utf8) { self.parser(parser,foundCharacters:value) } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName.lowercased() {
        case "param":
            if let key { params[key] = text.trimmingCharacters(in: .whitespacesAndNewlines); self.key = nil }
        case "curve":
            if let index = sensorStack.last ?? nil {
                sensors[index].curve = curveText?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            curveText = nil
        case "params", "childsensor", "sensor":
            _ = sensorStack.popLast()
        default: break
        }
    }
    static func read(_ xml: String) throws -> KritaXML {
        guard xml.utf8.count <= 4_000_000, !xml.uppercased().contains("<!ENTITY") else { throw KritaImportError.invalid("oversized XML or entity declaration") }
        let delegate=KritaXML(), parser=XMLParser(data:Data(xml.utf8)); parser.shouldResolveExternalEntities=false; parser.delegate=delegate
        guard parser.parse() else { throw KritaImportError.invalid("XML syntax") }; return delegate
    }
}

struct KritaPreset {
    var name: String
    var engine: String
    var properties: [String: String]
    var tip: [String: String]
    var mask: [String: String]
    private var softnessProfile: [BrushPressurePoint]?
    var warnings: [String] = []
    static func parse(_ xml: String) throws -> Self {
        let root=try KritaXML.read(xml)
        guard let preset=root.attributes["preset"], let engine=preset["paintopid"] ?? root.params["paintop"] else { throw KritaImportError.invalid("missing preset or engine") }
        guard ["paintbrush", "colorsmudge"].contains(engine) else { throw KritaImportError.unsupported("engine \(engine)") }
        guard let definition=root.params["brush_definition"] else { throw KritaImportError.invalid("missing brush definition") }
        let brush=try KritaXML.read(definition)
        guard let tip=brush.attributes["brush"], let type=tip["type"] else { throw KritaImportError.invalid("missing brush tip") }
        guard ["auto_brush","png_brush","gbr_brush"].contains(type) else { throw KritaImportError.unsupported("tip \(type)") }
        var mask = brush.attributes["maskgenerator"] ?? [:]
        if mask["type"] == "rect" { mask["type"] = "rectangle" }
        var softnessProfile: [BrushPressurePoint]?
        if type == "auto_brush" {
            guard ["circle", "rectangle"].contains(mask["type"] ?? ""),
                  ["default", "gauss", "soft"].contains(mask["id"] ?? "default"),
                  Int(mask["spikes"] ?? "2") == 2 else { throw KritaImportError.unsupported("custom mask generator") }
            if mask["id"] == "soft" {
                guard let curve = mask["softness_curve"], let profile = BrushPressure.parse(curve) else {
                    throw KritaImportError.invalid("missing or invalid softness curve")
                }
                softnessProfile = profile
            }
        }
        var result = Self(name: preset["name"] ?? "Krita brush", engine: engine, properties: root.params,
                          tip: tip, mask: mask, softnessProfile: softnessProfile)
        if result.enabled("Texture/Pattern/Enabled") { result.warnings.append("Texture pattern behavior is approximate") }
        if result.enabled("MaskingBrush/Enabled") || result.enabled("MaskingBrush/EnabledFlag") { result.warnings.append("Secondary masking brush is not mapped") }
        if !result.isAuto, let application = tip["brushApplication"] ?? tip["BrushApplication"], application != "0" { result.warnings.append("Colored tip application is converted to monochrome") }
        if result.isColorSmudge { result.warnings.append("Color smudge uses Grimoire wet mixing") }
        if let op=root.params["CompositeOp"], !["normal", "over", "alpha_darken", "erase"].contains(op) { result.warnings.append("Composite operation \(op) is not mapped") }
        if result.number(tip["randomness"], 0) != 0 { result.warnings.append("Tip randomness is not mapped") }
        if result.isAuto && result.number(tip["density"], 1) != 1 { result.warnings.append("Tip density reduces flow") }
        if ["Size", "Opacity", "Flow"].contains(where: { key in
            result.sensors(key).contains { !["pressure", "declination"].contains($0.attributes["id"] ?? "") }
        }) { result.warnings.append("Additional sensor curves are not mapped") }
        return result
    }
    func enabled(_ key: String) -> Bool { ["true","1"].contains(properties[key]?.lowercased() ?? "") }
    func number(_ value: String?, _ fallback: Double) -> Double { guard let v=value.flatMap(Double.init),v.isFinite else { return fallback }; return v }
    func limit(_ v:Double,_ lo:Double,_ hi:Double)->Double { min(hi,max(lo,v)) }
    var isAuto: Bool { tip["type"] == "auto_brush" }
    var spacing: Double { limit(number(tip["useAutoSpacing"] == "1" ? tip["autoSpacingCoeff"] : tip["spacing"],0.1),0,0.8) }
    var opacity: Double { limit(number(properties["OpacityValue"],1),0.05,1) }
    var flow: Double { limit(number(properties["FlowValue"],1),0.05,1) }
    var diameter: Double { limit(number(mask["diameter"],40),1,4000) }
    var ratio: Double { limit(number(mask["ratio"],1),0.01,1) }
    var angle: Double { number(tip["angle"],0).truncatingRemainder(dividingBy:2 * .pi) }
    var filename: String? { tip["filename"] ?? properties["requiredBrushFile"] }
    var patternFilename: String? {
        guard enabled("Texture/Pattern/Enabled") else { return nil }
        return properties["Texture/Pattern/PatternFileName"] ?? properties["Texture/Pattern/Name"]
    }
    var isColorSmudge: Bool { engine == "colorsmudge" }
    var isEraser: Bool { enabled("EraserMode") || properties["CompositeOp"] == "erase" }
    var wash: Bool { properties["PaintOpAction"] != "1" } // Krita action 1 = build-up, 2 = wash

    private func sensors(_ key: String) -> [KritaXML.Sensor] {
        guard enabled(key + "UseCurve"), let xml = properties[key + "Sensor"],
              let document = try? KritaXML.read(xml) else { return [] }
        return document.sensors
    }
    private func curve(_ key: String, sensor id: String) -> [BrushPressurePoint]? {
        guard let sensor = sensors(key).first(where: { $0.attributes["id"] == id }) else { return nil }
        if let curve = sensor.curve { return BrushPressure.parse(curve) }
        return [BrushPressurePoint(x: 0, y: 0), BrushPressurePoint(x: 1, y: 1)]
    }
    func pressureCurve(_ key: String) -> [BrushPressurePoint]? { curve(key, sensor: "pressure") }
    func declinationCurve(_ key: String) -> [BrushPressurePoint]? { curve(key, sensor: "declination") }
    var rotationSensors: Set<String> { Set(sensors("Rotation").compactMap { $0.attributes["id"] }) }
    var rotationDrawingAngleOffset: Double {
        let sensor = sensors("Rotation").first { $0.attributes["id"] == "drawingangle" }
        return number(sensor?.attributes["angleOffset"], 0).truncatingRemainder(dividingBy: 360) * .pi / 180
    }
    // Independently implemented antialiased default/gaussian mask approximation.
    func maskValue(x:Double,y:Double,edge:Double) -> Double {
        let rx=x, ry=y/ratio
        let radial=mask["type"] == "rectangle" ? max(abs(rx),abs(ry)) : hypot(rx,ry)
        if let softnessProfile {
            guard radial < 1 else { return 0 }
            let coverage = BrushPressure.evaluate(Float(radial), softnessProfile)
            return Double(coverage) * limit((1 - radial) / max(edge, 0.0001), 0, 1)
        }
        let fx=limit(number(mask["hfade"],1),0,1), fy=limit(number(mask["vfade"],1),0,1)
        let weight=abs(rx)+abs(ry), hardness=weight > 0 ? (abs(rx)*fx+abs(ry)*fy)/weight : max(fx,fy)
        if mask["id"] == "gauss" { return radial >= 1 ? 0 : max(0,(exp(-4*radial*radial)-exp(-4))/(1-exp(-4))) }
        let t=limit((1-radial)/max(edge,1-hardness),0,1)
        return t*t*(3-2*t)
    }
}

/// Pressure-driven flow is independent of the stroke opacity.
enum BrushFlow {
    static func value(_ base: Float, pressure: Float, curve: [BrushPressurePoint]?) -> Float {
        min(1,max(0,base)) * (curve.map { BrushPressure.evaluate(pressure,$0) } ?? 1)
    }
}
