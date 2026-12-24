import Foundation

private struct AnyEncodable: Encodable {
    let value: any Encodable
    init(_ value: any Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}

func templateFileTest() {
    func fails(_ data: Data, _ expected: TemplateFile.Failure) {
        do { _ = try TemplateFile.decode(data, tables: []); preconditionFailure("accepted") } catch let error as TemplateFile.Failure {
            precondition(error == expected, "\(error)")
        } catch { preconditionFailure("\(error)") }
    }
    let table = CorrespondenceTable(name: "Herbs", columns: ["Use"])
    var t = StarterTemplates.all.first { $0.name == "Divination" }!
    t.fieldTypes = ["Question": TemplateField(kind: .choice, choices: nil, table: table.id),
                    "Method": TemplateField(kind: .choice, choices: ["Runes"], table: table.id)]
    let data = try! TemplateFile.encode(t)
    precondition(TemplateFile.isTemplate(data) && !TemplateFile.isTemplate(Data("{}".utf8)) && !TemplateFile.isTemplate(Data("grimoireTemplate".utf8)))
    precondition(!TemplateFile.isTemplate(try! JSONEncoder().encode(DomainDocument())), "a notebook is not a template")
    let same = try! TemplateFile.decode(data, tables: [table])
    precondition(same == t, "nothing is lost where the table exists")
    let back = try! TemplateFile.decode(data, tables: [])
    precondition(back.id == t.id && back.page == t.page)
    precondition(back.fieldTypes?["Question"] == nil, "a choice field left with no choices becomes a line of text")
    precondition(back.fieldTypes?["Method"] == TemplateField(kind: .choice, choices: ["Runes"]), "typed choices stay")
    // Anything that is not a sound template is turned away before it reaches the library.
    fails(Data("{\"a\":1}".utf8), .notTemplate)
    fails(Data("not json".utf8), .notTemplate)
    fails(Data("{\"grimoireTemplate\":1,\"template\":{}}".utf8), .invalid)
    fails(Data(count: PageTemplate.maxBytes + 1), .tooLarge)
    var broken = t; broken.page.width = -1
    fails(try! JSONEncoder().encode(["grimoireTemplate": AnyEncodable(1), "template": AnyEncodable(broken)]), .invalid)
    var twins = t; twins.page.layers.append(twins.page.layers[0])
    fails(try! JSONEncoder().encode(["grimoireTemplate": AnyEncodable(1), "template": AnyEncodable(twins)]), .invalid)
    fails(try! JSONEncoder().encode(["grimoireTemplate": AnyEncodable(2), "template": AnyEncodable(t)]), .newer)
    // What a template never carries is left behind even when a file says otherwise.
    var carrying = t; carrying.page.bookmarked = true; carrying.page.sectionID = UUID()
    carrying.page.tapAreas = [PageTapArea(x: 0, y: 0, width: 9, height: 9, action: .page(UUID()))]
    let cleaned = try! TemplateFile.decode(TemplateFile.encode(carrying), tables: [table])
    precondition(cleaned.page.bookmarked == nil && cleaned.page.sectionID == nil && cleaned.page.tapAreas == nil)
    precondition(cleaned.page.id == t.page.id)

    precondition(TemplateFile.adding(t, to: [], conflict: .keepBoth) == t)
    precondition(TemplateFile.adding(t, to: [t], conflict: .replace) == t)
    let both = TemplateFile.adding(t, to: [t], conflict: .keepBoth)
    precondition(both.id != t.id && both.name == t.name + " (imported)" && both.valid)
    var long = t; long.name = String(repeating: "n", count: 80)
    precondition(TemplateFile.adding(long, to: [t], conflict: .keepBoth).valid, "the longer name still fits")
    precondition(TemplateFile.fileName(for: PageTemplate(name: "A/B: day", collection: "W", from: DomainPage())) == "A-B- day.template.json")
    print("PASS: template files round-trip, reject damage and resolve ID clashes")
}
