import Foundation
func run() throws {
    let original = DomainDocument(); let page = original.pages[0].id
    var history = try DomainHistory(document: original)
    let layer = DomainLayer(name: "Ink", kind: .ink)
    try history.execute([.addLayer(page, layer), .renamePage(page, "Study")])
    precondition(history.document.pages[0].layers.count == 2)
    precondition(history.document.pages[0].name == "Study")
    let saved = history.document
    let decoded = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(saved))
    precondition(decoded == saved)
    do { try history.execute([.renamePage(page,"Bad"), .addLayer(page,layer)]); fatalError("duplicate accepted") } catch { precondition(history.document == saved) }
    history.undo(); precondition(history.document.pages == original.pages && history.document.revision == 2)
    history.redo(); precondition(history.document.pages == saved.pages && history.document.revision == 3)
    history.undo(); try history.execute([.renamePage(page,"New branch")]); let branch = history.document; history.redo(); precondition(history.document == branch)
    var invalid = original; invalid.pages[0].layers[0].opacity = .infinity
    do { try invalid.validate(); fatalError("invalid opacity accepted") } catch {}
    print("PASS: transaction, round trip, rollback, undo, redo, branch invalidation, invalid opacity")
}
try run()
func storageTests() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    let original = DomainDocument(); try package.save(original)
    let loaded = try package.load(); precondition(loaded == original)
    var next = original; next.revision = 1; next.title = "Second"; try package.save(next)
    let latest = try package.load(); precondition(latest == next)
    let old = try package.readRevision(0); precondition(old == original)
    do { try package.save(original); fatalError("stale accepted") } catch DomainError.stale {}
    var conflict = next; conflict.title = "Conflict"
    do { try package.save(conflict); fatalError("conflict accepted") } catch DomainError.stale {}
    try Data("bad".utf8).write(to: root.appendingPathComponent("revisions/1.json"))
    let recovered = try package.recover(id: original.id); precondition(recovered == original)
    let id = UUID(), page = UUID()
    let fixture = """
    {"version":1,"id":"\(id)","name":"Legacy","selected":0,"revision":4,"pages":[{"id":"\(page)","name":"Study","dabs":[],"ink":"AQI=","image":"AwQ=","vector":[384,480],"visible":[true,false,true,true],"opacity":[1,0.5,0.8,1],"order":[3,1,0,2],"multiply":true,"size":24}]}
    """
    let migrated = try JSONDecoder().decode(LegacyNotebookPayload.self, from: Data(fixture.utf8)).migrate()
    precondition(migrated.id == id && migrated.selectedPageID == page && migrated.revision == 4)
    let layers = migrated.pages[0].layers
    precondition(layers.map(\.kind) == [.image,.vector,.raster,.ink] && layers[1].blendMode == "multiply" && !layers[1].visible && layers[1].opacity == 0.5 && layers[2].brushSize == 24 && layers[3].payload == Data([1,2]) && layers[0].payload == Data([3,4]))
    print("PASS: snapshot round trip, latest pointer, history, stale rejection, conflict rejection, corruption recovery, migration identity, migration layer mapping")
}
try storageTests()
var integration = try DomainHistory(document: DomainDocument())
let pid = integration.document.pages[0].id
var updated = integration.document.pages[0]
updated.layers.append(DomainLayer(name:"Ink",kind:.ink,payload:Data([1,2,3])))
try integration.execute([.replacePage(updated),.renameDocument("Integrated"),.selectPage(pid)])
precondition(integration.document.pages[0].layers.count == 2 && integration.document.title == "Integrated" && integration.canUndo)
integration.undo(); precondition(integration.document.pages[0].layers.count == 1 && integration.canRedo)
integration.redo(); precondition(integration.document.pages[0].layers.last?.payload == Data([1,2,3]))
print("PASS: integrated page replacement, rename, selection, undo and redo")

var brushDoc = DomainDocument()
brushDoc.pages[0].layers[0].brushDefinition = Data([1,2,3])
brushDoc.pages[0].layers[0].inkRGBA = [0.1,0.2,0.3,1]
let brushRoundTrip = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(brushDoc))
precondition(brushRoundTrip == brushDoc)
print("PASS: embedded brush and color round trip")

var paperDoc = DomainDocument()
let oldPaper = try JSONEncoder().encode(paperDoc)
precondition(try! JSONDecoder().decode(DomainDocument.self,from:oldPaper).pages[0].paperStyle == nil)
paperDoc.pages[0].paperStyle = "Grid"
let paperRoundTrip = try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(paperDoc))
precondition(paperRoundTrip == paperDoc)
print("PASS: optional paper style round trip and absent field compatibility")
var knowledgeDoc=DomainDocument()
knowledgeDoc.pages[0].layers.append(DomainLayer(name:"Notes",kind:.text,payload:Data("Celestial archive".utf8)))
let geometry=GeometryItem(shape:"Triangle",x:100,y:200,width:50,height:80)
knowledgeDoc.pages[0].layers.append(DomainLayer(name:"Diagram",kind:.geometry,payload:try JSONEncoder().encode(geometry)))
try knowledgeDoc.validate()
let restored=try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(knowledgeDoc))
precondition(restored == knowledgeDoc)
precondition(restored.search("CELESTIAL").count == 1 && restored.search("diagram").count == 1 && restored.search("missing").isEmpty)
let restoredGeometry=try JSONDecoder().decode(GeometryItem.self,from:restored.pages[0].layers.last!.payload!)
precondition(restoredGeometry == geometry)
print("PASS: geometry and text round trip, case insensitive search, empty results")

var transformed = DomainLayer(name:"Transform",kind:.image)
transformed.transform = LayerTransform(x:12,y:-8,scale:1.5,rotation:45)
let transformedData = try JSONEncoder().encode(transformed)
let transformedCopy = try JSONDecoder().decode(DomainLayer.self,from:transformedData)
precondition(transformedCopy == transformed)
print("PASS: layer transform round trip")

// Imported pressure point ordering and interpolation.
let pressureCurve11 = BrushPressure.parse("0,0;1,1;0.385711,0.167924")!
precondition(abs(BrushPressure.evaluate(0.385711,pressureCurve11)-0.167924) < 0.0001)
precondition(abs(BrushPressure.evaluate(0.1928555,pressureCurve11)-0.083962) < 0.0001)
precondition(BrushPressure.parse("0,0;0,1") == nil)
precondition(BrushPressure.evaluate(0.5,nil) == 0.5)
print("PASS imported pressure curves")

var sampler = BrushSampling()
precondition(sampler.offsets(distance: 3, interval: 5).isEmpty)
precondition(sampler.offsets(distance: 2, interval: 5) == [2])
precondition(sampler.offsets(distance: 11, interval: 5) == [5,10])
sampler.reset()
precondition(sampler.offsets(distance: 12, interval: 5) == [5,10])
var split = BrushSampling()
let a = split.offsets(distance: 4, interval: 5)
let b = split.offsets(distance: 8, interval: 5).map { $0 + 4 }
precondition(a.isEmpty && zip(b,[Float(5),10]).allSatisfy { abs($0-$1) < 0.0001 } && b.count == 2)
var r1 = BrushCalibrationRandom(), r2 = BrushCalibrationRandom()
for _ in 0..<100 { let n = r1.next(); precondition(n == r2.next() && n >= 0 && n < 1) }
print("PASS: initial dab spacing, segment invariance, deterministic calibration randomness")

// Print resolution is independent of logical page geometry.
let a4 = DomainPage()
precondition(a4.effectiveDPI == 300 && a4.rasterPixels == PagePixels(width:2480,height:3508))
precondition(a4.previewPixels(rasterLayers:1,memory:.standard) == a4.rasterPixels)
let preview = a4.previewPixels(rasterLayers:4,memory:.standard)!
precondition(preview.count * 4 <= 12_000_000 && preview.width < 2480)
var legacyPage = DomainPage(width:768,height:1024,printDPI:nil)
let legacyEncoded = try JSONEncoder().encode(legacyPage)
let legacyDecoded = try JSONDecoder().decode(DomainPage.self,from:legacyEncoded)
precondition(legacyDecoded.effectiveDPI == 72 && legacyDecoded.rasterPixels == PagePixels(width:768,height:1024))
legacyPage.printDPI = 300
precondition(legacyPage.width == 768 && legacyPage.height == 1024 && legacyPage.rasterPixels == PagePixels(width:3200,height:4267))
var smaller = a4; smaller.printDPI = 150
precondition(smaller.rasterPixels == PagePixels(width:1240,height:1754))
var oversized = a4; oversized.width=100000; precondition(oversized.rasterPixels == nil)
let a4Restored = try JSONDecoder().decode(DomainPage.self,from:JSONEncoder().encode(a4))
precondition(a4Restored == a4)
print("PASS: A4 300 DPI, legacy coordinates, preview budget, lower DPI, size limits and round trip")

let alpha14: Float = 0.4
let reference14 = BrushQuality.deposit(alpha:alpha14,interval:12,diameter:100,mode:.spacingCompensated)
let half14 = BrushQuality.deposit(alpha:alpha14,interval:6,diameter:100,mode:.spacingCompensated)
precondition(abs(reference14 - (1 - pow(1-half14,2))) < 0.00001)
let quarter14 = BrushQuality.deposit(alpha:alpha14,interval:3,diameter:100,mode:.spacingCompensated)
precondition(abs(reference14 - (1 - pow(1-quarter14,4))) < 0.00001)
precondition(BrushQuality.deposit(alpha:alpha14,interval:1,diameter:100,mode:.legacy) == alpha14)
precondition(BrushQuality.deposit(alpha:0,interval:1,diameter:100,mode:.spacingCompensated) == 0)
precondition(BrushQuality.deposit(alpha:1,interval:1,diameter:100,mode:.spacingCompensated) == 1)
precondition(BrushQuality.speedScale(1200,response:-0.5) == 1.5)
precondition(BrushQuality.speedScale(1200,response:0.5) == 0.5)
precondition(abs(BrushQuality.opacity(0.8,tilt:1,tiltResponse:0.5,speed:1200,speedResponse:0.5)-0.2) < 0.00001)
let mode14 = try JSONDecoder().decode(BrushAccumulation.self,from:JSONEncoder().encode(BrushAccumulation.spacingCompensated))
precondition(mode14 == .spacingCompensated)
print("PASS: spacing-compensated coverage, legacy accumulation, endpoints, signed speed size and tilt/speed opacity")

// Whole-stroke opacity models, independent of stamp overlap count.
var uniform15: Float = 0, glaze15: Float = 0
for _ in 0..<100 {
    uniform15 = BrushQuality.strokeCoverage(uniform15,0.2,mode:.uniformStroke)
    glaze15 = BrushQuality.strokeCoverage(glaze15,0.2,mode:.glazeStroke)
}
precondition(abs(uniform15-0.2) < 0.00001)
precondition(glaze15 > 0.999)
precondition(abs(BrushQuality.strokeOpacity(glaze15,limit:0.35)-0.35) < 0.00001)
precondition(abs(BrushQuality.strokeOpacity(uniform15,limit:0.35)-0.07) < 0.00001)
precondition(BrushQuality.strokeCoverage(0.2,0.6,mode:.uniformStroke) == 0.6)
precondition(BrushQuality.strokeOpacity(1,limit:0) == 0)
precondition(!BrushAccumulation.legacy.usesStrokeMask && !BrushAccumulation.spacingCompensated.usesStrokeMask)
for mode in BrushAccumulation.allCases {
    let decoded = try JSONDecoder().decode(BrushAccumulation.self,from:JSONEncoder().encode(mode))
    precondition(decoded == mode)
}
print("PASS: uniform and glaze coverage, stroke opacity cap, mode compatibility")

// Wet pigment transport: no pigment injection during smudging, premultiplied
// transparent edges, and bounded displacement, independent of Apple frameworks.
let red16=SIMD4<Float>(1,0,0,1), blue16=SIMD4<Float>(0,0,1,1), clear16=SIMD4<Float>.zero
precondition(WetPaint.smudge(red16,blue16,coverage:1,strength:0)==red16)
precondition(WetPaint.smudge(red16,blue16,coverage:1,strength:1)==blue16)
precondition(WetPaint.smudge(clear16,red16,coverage:0.5,strength:1)==SIMD4<Float>(0.5,0,0,0.5))
precondition(WetPaint.smudge(clear16,clear16,coverage:1,strength:1)==clear16)
precondition(WetPaint.wet(clear16,clear16,color:SIMD3<Float>(0,0,1),coverage:1,strength:1,deposit:0.5)==SIMD4<Float>(0,0,0.5,0.5))
precondition(WetPaint.wet(red16,red16,color:SIMD3<Float>(0,0,1),coverage:1,strength:1,deposit:1)==red16)
precondition(WetPaint.wet(red16,blue16,color:SIMD3<Float>(1,0,0),coverage:0.5,strength:0.5,deposit:0)==WetPaint.smudge(red16,blue16,coverage:0.5,strength:0.5))
precondition(WetPaint.transport(SIMD2<Float>(6,8),radius:5)==SIMD2<Float>(3,4))
precondition(WetPaint.transport(.zero,radius:5) == .zero)
for n in 1...20 {let a=Float(n)/20;let q=WetPaint.wet(clear16,red16*a,color:SIMD3<Float>(0.3,0.6,0.9),coverage:0.31,strength:0.62,deposit:0.14);precondition(q.x>=0 && q.x<=q.w && q.y>=0 && q.y<=q.w && q.z>=0 && q.z<=q.w && q.w<=1)}
let wetPreview16=a4.previewPixels(rasterLayers:1,workingSurfaces:2,memory:.standard)!
precondition(wetPreview16.count*28 <= 192*1024*1024 && wetPreview16.count < a4.rasterPixels!.count)
for layers in 1...12 {let px=a4.previewPixels(rasterLayers:layers,workingSurfaces:2,memory:.standard)!;precondition(px.count*(12*layers+16)<=192*1024*1024)}
precondition(a4.rasterPixels == PagePixels(width:2480,height:3508))
print("PASS: wet pigment transport, premultiplied transparency, deposit-free smudging and half-float preview budget")

// Handbook-defined grain endpoints and direction response.
precondition(BrushCompatibility.grainPeriodScale(radius:24,zoom:0)==2)
precondition(BrushCompatibility.grainPeriodScale(radius:24,zoom:1)==1)
precondition(BrushCompatibility.grainPeriodScale(radius:24,zoom:0.5)==1.5)
let drag17=SIMD2<Float>(1,2), roll17=SIMD2<Float>(3,4)
precondition(BrushCompatibility.grainCoordinate(dragged:drag17,stationary:roll17,movement:0)==drag17)
precondition(BrushCompatibility.grainCoordinate(dragged:drag17,stationary:roll17,movement:1)==roll17)
precondition(BrushCompatibility.directionalRotation(direction:1.5,response:-1) == -1.5)
precondition(BrushCompatibility.directionalRotation(direction:1.5,response:0)==0)
print("PASS: documented grain endpoints and directional rotation reference equations")
precondition(BrushCompatibility.importedGrainDepth(nil, hasGrain: true) == 1)
precondition(BrushCompatibility.importedGrainDepth("nan", hasGrain: true) == 1)
precondition(BrushCompatibility.importedGrainDepth("0.2", hasGrain: true) == 0.2)
precondition(BrushCompatibility.importedGrainDepth("0", hasGrain: true) == 0)
precondition(BrushCompatibility.importedGrainDepth("1.5", hasGrain: true) == 1)
precondition(BrushCompatibility.importedGrainDepth("1", hasGrain: false) == 0)
print("PASS: imported grain depth preserves missing-depth textures and honors explicit values")

// Reference-rate smoothing and raw sample velocity.
let retention18 = BrushInput.retention(0.6,elapsed:1.0/120)
let halfRetention18 = BrushInput.retention(0.6,elapsed:1.0/240)
precondition(abs(retention18-halfRetention18*halfRetention18)<0.00001)
precondition(abs(BrushInput.retention(0.6,elapsed:1.0/60)-retention18*retention18)<0.00001)
precondition(BrushInput.retention(0,elapsed:0.01)==0)
precondition(BrushInput.retention(0.6,elapsed:0)==1)
precondition(BrushInput.speed(from:.zero,to:SIMD2<Float>(3,4),elapsed:0.01)==500)
precondition(BrushInput.speed(from:.zero,to:SIMD2<Float>(3,4),elapsed:0)==0)
precondition(abs(BrushInput.angle(3,-3,0.5)-Float.pi)<0.00001)
precondition(abs(BrushInput.mix(0.25,0.75,0.5)-0.5)<0.00001)
print("PASS: elapsed-time smoothing, raw velocity, shortest-angle interpolation")

let range19 = BrushControlRange(minimum:0.01, maximum:0.5)
precondition(abs(range19.value(0.25)-15.9)<0.00001)
precondition(abs(range19.fraction(range19.value(0.72))-0.72)<0.00001)
precondition(BrushControlRange(minimum:0,maximum:6.57665).upper>789)
precondition(range19.fraction(10000)==1 && range19.fraction(-10)==0)
print("PASS: brush-specific size slider range and inverse mapping")

// Archive storage: reopening, duplicate detection, same-name preservation, failed import.
do {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let src = root.appendingPathComponent("Test.brushset")
    let store = BrushArchiveStore(folder: root.appendingPathComponent("ImportedBrushsets"))
    try Data("one".utf8).write(to: src)
    let a = try store.install(src) { _ in }
    let b = try store.install(src) { _ in }
    precondition(a == b && store.archives().count == 1)
    try Data("two".utf8).write(to: src)
    let c = try store.install(src) { _ in }
    precondition(a != c && store.archives().count == 2)
    try fm.removeItem(at: src)
    let reopened = BrushArchiveStore(folder: store.folder)
    let firstBytes = try Data(contentsOf: a)
    let secondBytes = try Data(contentsOf: c)
    precondition(reopened.archives().count == 2 && firstBytes == Data("one".utf8) && secondBytes == Data("two".utf8))
    try Data("invalid".utf8).write(to: src)
    do { _ = try store.install(src) { _ in throw CocoaError(.fileReadCorruptFile) }; fatalError("Invalid archive accepted") } catch { }
    precondition(store.archives().count == 2)
    print("PASS: brush archive persistence, duplicate detection, collision and failed import")
} catch { fatalError("Brush archive store: \(error)") }

var notebook21=DomainPage()
let blank21=notebook21.layers[0].id
precondition(notebook21.brushTarget(preferred:blank21)==blank21)
notebook21.layers[0].payload=Data("[]".utf8)
precondition(notebook21.brushTarget(preferred:blank21)==blank21)
notebook21.layers[0].payload=Data("[1]".utf8)
precondition(notebook21.brushTarget(preferred:blank21)==nil)
notebook21.layers[0].payload=nil;notebook21.layers[0].brushDefinition=Data([1])
precondition(notebook21.brushTarget(preferred:blank21)==nil)
precondition(notebook21.brushTarget(preferred:nil)==nil)
print("PASS: blank drawing layer upgrade does not replace existing artwork")

// Adaptive spacing is invariant when an identical linear interval ramp is split.
var continuous22 = BrushSampling(), split22 = BrushSampling()
let full22 = continuous22.adaptiveOffsets(distance:120,startInterval:2,endInterval:8)
let first22 = split22.adaptiveOffsets(distance:60,startInterval:2,endInterval:5)
let second22 = split22.adaptiveOffsets(distance:60,startInterval:5,endInterval:8).map{$0+60}
precondition(full22.count == first22.count+second22.count)
precondition(zip(full22,first22+second22).allSatisfy{abs($0-$1)<0.0001})
precondition(abs(continuous22.phase-split22.phase)<0.00001)
var adaptive22=BrushSampling(), constant22=BrushSampling()
precondition(adaptive22.adaptiveOffsets(distance:32,startInterval:4,endInterval:4)==constant22.offsets(distance:32,interval:4))
var shrinking22=BrushSampling()
let shrink22=shrinking22.adaptiveOffsets(distance:100,startInterval:8,endInterval:2)
precondition(shrink22.count>20 && zip(shrink22,shrink22.dropFirst()).allSatisfy{$0<$1})
let once22=BrushSensors.filtered(previous:0.2,sample:0.8,elapsed:0.016,milliseconds:6)
let half22=BrushSensors.filtered(previous:0.2,sample:0.8,elapsed:0.008,milliseconds:6)
precondition(abs(once22-BrushSensors.filtered(previous:half22,sample:0.8,elapsed:0.008,milliseconds:6))<0.00001)
precondition(BrushSensors.filtered(previous:0.2,sample:0.8,elapsed:0.001,milliseconds:0)==0.8)
precondition(BrushSensors.terminalPressure(reported:0,previous:0.7)==0.7)
precondition(BrushSensors.pressure(0.5,gamma:1,curve:nil,response:1,enabled:true)==0.5)
precondition(BrushSensors.pressure(0.5,gamma:1,curve:nil,response:1,enabled:false)==1)
print("PASS: adaptive distance integration, sensor filtering and terminal pressure")

// Page navigation preserves drawing undo/redo, and deleting a page is reversible.
var navigation23=try DomainHistory(document:DomainDocument())
let first23=navigation23.document.pages[0].id
let second23=DomainPage()
try navigation23.execute([.addPage(second23),.selectPage(second23.id)])
try navigation23.execute([.renamePage(second23.id,"Annotated")])
try navigation23.execute([.selectPage(first23)])
navigation23.undo()
precondition(navigation23.document.pages[1].name=="Page" && navigation23.document.selectedPageID==first23 && navigation23.canRedo)
try navigation23.execute([.selectPage(second23.id)])
precondition(navigation23.canRedo)
navigation23.redo();precondition(navigation23.document.pages[1].name=="Annotated")
try navigation23.execute([.removePage(second23.id)])
precondition(navigation23.document.pages.count==1 && navigation23.document.selectedPageID==first23)
let remaining23=navigation23.document
 do {try navigation23.execute([.removePage(first23)]);fatalError("last page deleted")}catch{precondition(navigation23.document==remaining23)}
navigation23.undo();precondition(navigation23.document.pages.count==2)
print("PASS: navigation preserves undo/redo, reversible page deletion and last-page protection")

// PDF assets remain separate from snapshots; editable portable JSON still embeds the source.
do {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let package=DomainPackage(root:root)
    var doc=DomainDocument();doc.pages[0].pdfBackground=Data(repeating:42,count:10000)
    let original=doc;try package.save(doc)
    doc.revision=1;doc.pages[0].name="Updated";try package.save(doc)
    let assets=try FileManager.default.contentsOfDirectory(atPath:root.appendingPathComponent("pdf-assets").path)
    precondition(assets.count==1)
    let raw=try Data(contentsOf:root.appendingPathComponent("revisions/1.json"))
    precondition(raw.count<3000)
    let loaded=try package.load();precondition(loaded==doc)
    let prior=try package.readRevision(0);precondition(prior==original)
    let backup=try JSONEncoder().encode(loaded)
    let decoded=try JSONDecoder().decode(DomainDocument.self,from:backup);precondition(decoded==doc)
    print("PASS: PDF asset reuse, snapshot hydration, revision compatibility and portable backup")
}

// Notebook tab ordering, deduplication, persistence and closing behavior.
var tabs24=NotebookTabs()
let books24=(0..<7).map{_ in UUID()}
for id in books24.prefix(6){precondition(tabs24.open(id))}
precondition(tabs24.open(books24[1]) && tabs24.ids.count==6)
precondition(!tabs24.open(books24[6]))
let tabsBytes24=try JSONEncoder().encode(tabs24)
let restoredTabs24=try JSONDecoder().decode(NotebookTabs.self,from:tabsBytes24)
precondition(restoredTabs24==tabs24)
precondition(tabs24.close(books24[1],active:books24[1])==books24[2])
precondition(tabs24.close(books24[5],active:books24[2])==books24[2])
precondition(tabs24.open(books24[6]))
tabs24.reconcile(available:Set([books24[0],books24[6]]))
precondition(tabs24.ids == [books24[0],books24[6]])
precondition(tabs24.close(books24[6],active:books24[6])==books24[0])
precondition(tabs24.close(books24[0],active:books24[0])==nil && tabs24.ids.count==1)
print("PASS: notebook tab persistence, ordering, capacity, reconciliation and closing")

// An edit targeting a page that is no longer selected must not affect the visible page.
var history24=try DomainHistory(document:DomainDocument())
let pageA24=history24.document.pages[0]
let pageB24=DomainPage()
try history24.execute([.addPage(pageB24),.selectPage(pageB24.id)])
var late24=pageA24;late24.layers[0].payload=Data([3,1,4])
try history24.execute([.replacePage(late24)])
precondition(history24.document.pages[0].layers[0].payload==Data([3,1,4]))
precondition(history24.document.pages[1]==pageB24 && history24.document.selectedPageID==pageB24.id)
var other24=try DomainHistory(document:DomainDocument())
try other24.execute([.renameDocument("Second notebook")])
history24.undo()
precondition(history24.document.pages[0]==pageA24 && other24.document.title=="Second notebook" && other24.canUndo)
other24.undo();precondition(other24.document.title=="Untitled notebook" && history24.canRedo)
print("PASS: independent notebook histories and page-targeted editing")

// Freehand polygon selection, concave regions, grouping and transform math.
let loop25=LassoRegion([LassoPoint(x:0,y:0),LassoPoint(x:40,y:0),LassoPoint(x:40,y:40),LassoPoint(x:20,y:20),LassoPoint(x:0,y:40)])!
precondition(loop25.contains(LassoPoint(x:10,y:10)))
precondition(!loop25.contains(LassoPoint(x:20,y:35)))
precondition(loop25.contains(LassoPoint(x:0,y:15)))
precondition(!loop25.contains(LassoPoint(x:100,y:100)))
precondition(LassoRegion([LassoPoint(x:0,y:0),LassoPoint(x:0,y:10),LassoPoint(x:0,y:20)]) == nil)
precondition(LassoRegion([LassoPoint(x:0,y:0),LassoPoint(x:10,y:0),LassoPoint(x:.nan,y:10)]) == nil)
let group25=UUID(), otherGroup25=UUID()
let hits25=loop25.indices(centers:[LassoPoint(x:5,y:5),LassoPoint(x:100,y:100),LassoPoint(x:15,y:5),LassoPoint(x:100,y:5),LassoPoint(x:80,y:80)],strokeIDs:[group25,group25,nil,nil,otherGroup25])
precondition(hits25 == [0,1,2])
precondition(loop25.indices(centers:[LassoPoint(x:1,y:1)],strokeIDs:[]) == [])
let tx25=LassoTransform(x:10,y:-5,scale:2,rotation:90)
let pos25=tx25.point(LassoPoint(x:25,y:20),around:loop25.center)
precondition(abs(pos25.x-30)<0.00001 && abs(pos25.y-25)<0.00001)
precondition(tx25.valid && !LassoTransform(scale:0).valid && !LassoTransform(x:.infinity).valid)
print("PASS: lasso concavity, boundary, invalid region, complete stroke grouping and transform math")

var lassoHistory25=try DomainHistory(document:DomainDocument())
var lassoPage25=lassoHistory25.document.pages[0]
let originalPage25=lassoPage25
lassoPage25.layers[0].payload=Data([1,2,3])
try lassoHistory25.execute([.replacePage(lassoPage25)])
let originalPayload25=lassoHistory25.document.pages[0].layers[0].payload
lassoPage25.layers[0].payload=Data([4,5,6])
try lassoHistory25.execute([.replacePage(lassoPage25)])
lassoHistory25.undo();precondition(lassoHistory25.document.pages[0].layers[0].payload==originalPayload25)
lassoHistory25.redo();precondition(lassoHistory25.document.pages[0].layers[0].payload==Data([4,5,6]))
lassoHistory25.undo();lassoHistory25.undo();precondition(lassoHistory25.document.pages[0]==originalPage25)
print("PASS: localized payload edit as one reversible document transaction")

// Beta 26: use an independently generated PNG preset with the same XML layout
// as documented Krita presets; exercise both plain and compressed metadata paths.
let fixture26=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Verification/KritaFixtures")
let xml26=try String(contentsOf:fixture26.appendingPathComponent("Sample Ink.xml"),encoding:.utf8)
let sample26=try KritaPreset.parse(xml26)
precondition(sample26.name=="Sample Ink" && sample26.isAuto && sample26.wash)
precondition(sample26.diameter==80 && sample26.spacing==0.12 && sample26.flow==0.4 && sample26.opacity==0.7)
precondition(sample26.pressureCurve("Size")?.count==3 && sample26.pressureCurve("Opacity")==nil)
precondition(abs(BrushFlow.value(0.4,pressure:0.5,curve:sample26.pressureCurve("Flow"))-0.2)<0.00001)
precondition(BrushFlow.value(0.4,pressure:0.2,curve:nil)==0.4)
precondition(sample26.maskValue(x:0,y:0,edge:0.01)==1 && sample26.maskValue(x:0,y:0.7,edge:0.01)==0)
precondition(sample26.maskValue(x:0.8,y:0,edge:0.01)>0.9)
let plain26=try Data(contentsOf:fixture26.appendingPathComponent("Sample Texture.kpp"))
let decoded26=try KritaPNGText.preset(plain26) { _ in fatalError("plain PNG invoked inflation") }
let ext26=try KritaPreset.parse(decoded26)
precondition(!ext26.isAuto && !ext26.wash && ext26.filename=="Sample Tip.png")
let packed26=try Data(contentsOf:fixture26.appendingPathComponent("Sample Ink.kpp"))
// Verify that the exact zlib stream reaches the platform decompressor. Linux
// reference uses Python zlib; Apple's Compression integration needs iPad testing.
let inflated26=try KritaPNGText.preset(packed26) { data in
    let proc=Process(), input=Pipe(), output=Pipe();proc.executableURL=URL(fileURLWithPath:"/usr/bin/python3");proc.arguments=["-c","import sys,zlib;sys.stdout.buffer.write(zlib.decompress(sys.stdin.buffer.read()))"];proc.standardInput=input;proc.standardOutput=output
    try proc.run();input.fileHandleForWriting.write(data);try input.fileHandleForWriting.close();let result=output.fileHandleForReading.readDataToEndOfFile();proc.waitUntilExit();precondition(proc.terminationStatus==0);return result
}
precondition(inflated26==xml26)
print("PASS: Krita PNG metadata, XML, independent pressure flow, wash/build-up and elliptical mask")
do { _ = try KritaPreset.parse(xml26.replacingOccurrences(of:"paintbrush",with:"mypaintbrush")); fatalError("unsupported engine accepted") } catch {}
do { _ = try KritaPNGText.preset(Data([0,1,2])) { $0 }; fatalError("invalid PNG accepted") } catch {}
do { _ = try KritaPreset.parse(xml26.replacingOccurrences(of:"spikes=\"2\"",with:"spikes=\"5\"")); fatalError("unsupported mask accepted") } catch {}
precondition(BrushArchiveStore.supported(fixture26.appendingPathComponent("Sample Ink.kpp")))
precondition(BrushArchiveStore.supported(fixture26.appendingPathComponent("Grimoire-Krita-Sample.bundle")))
print("PASS: unsupported Krita engines, malformed input and persistent archive extension support")

// Beta 27 fine-line sampling: taper and speed alter nominal diameter, while
// the old sampler remains unchanged. Verify split-segment invariance at subpoint spacing.
let fullDiameter27 = FineStroke.diameter(size: 10, calibration: 1, pressure: 0.5, travel: 20, startTaper: 10, tilt: 0, tiltResponse: 0, speedScale: 1)
let tipDiameter27 = FineStroke.diameter(size: 10, calibration: 1, pressure: 0.5, travel: 1, startTaper: 10, tilt: 0, tiltResponse: 0, speedScale: 0.5)
precondition(fullDiameter27 == 5 && tipDiameter27 == 0.25)
precondition(FineStroke.interval(diameter:tipDiameter27,spacing:0.12) == 0.125)
precondition(FineStroke.interval(diameter:fullDiameter27,spacing:0.12) > 0.59)
var fine27=BrushSampling(), legacy27=BrushSampling(), split27=BrushSampling()
let finePoints27=fine27.adaptiveOffsets(distance:4,startInterval:0.125,endInterval:0.125,minimum:0.125)
precondition(finePoints27.count==32 && legacy27.adaptiveOffsets(distance:4,startInterval:0.125,endInterval:0.125).count==16)
let first27=split27.adaptiveOffsets(distance:1.5,startInterval:0.125,endInterval:0.125,minimum:0.125)
let second27=split27.adaptiveOffsets(distance:2.5,startInterval:0.125,endInterval:0.125,minimum:0.125).map{$0+1.5}
precondition(first27+second27==finePoints27)
print("PASS: fine-line diameter, taper/speed spacing, subpoint placement, split invariance and legacy fallback")

// Beta 28: separate recognition cache and search metadata; no Apple Vision dependency.
var doc28=DomainDocument(); doc28.title="Technical studies"
var page28=doc28.pages[0]; page28.name="Circuitos"
var ink28=DomainLayer(name:"Handwriting",kind:.ink);ink28.payload=Data([1,2,3]);page28.layers.append(ink28)
var typed28=DomainLayer(name:"Notes",kind:.text);typed28.payload=Data("Capacitor and tensão".utf8);page28.layers.append(typed28)
doc28.pages[0]=page28
let entries28=doc28.indexEntries(recognized:[page28.id:"Medição de resistência"])
precondition(entries28.filter{$0.matches("medicao resistencia")}.count==1)
precondition(entries28.filter{$0.matches("CAPACITOR tensao")}.count==1)
precondition(entries28.allSatisfy{!$0.matches("   ")})
precondition(Set(entries28.map(\.id)).count==entries28.count)
let other28=DomainDocument();precondition(Set(entries28.map(\.id)).isDisjoint(with:Set(other28.indexEntries().map(\.id))))
print("PASS: cross-notebook unique results, accent-insensitive search, multi-term matching and handwritten/typed indexing")
let bytes28=try page28.recognitionBytes();var modified28=page28;modified28.name="Renamed";modified28.paperStyle="Grid";modified28.layers[1].brushSize=99;modified28.layers[2].payload=Data("Changed typed note".utf8)
let unchangedBytes28=try modified28.recognitionBytes();precondition(unchangedBytes28==bytes28)
modified28.layers[1].payload=Data([4,5,6]);precondition((try! modified28.recognitionBytes()) != bytes28)
modified28=page28;modified28.layers[1].visible=false;precondition((try! modified28.recognitionBytes()) != bytes28)
modified28=page28;modified28.layers[1].transform=LayerTransform(x:1);precondition((try! modified28.recognitionBytes()) != bytes28)
let root28=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let store28=RecognitionStore(root:root28)
let record28=RecognitionRecord(fingerprint:"source-a",text:"corrected text",language:"English")
try store28.save(record28,page:page28.id)
precondition(RecognitionStore(root:root28).load(page28.id,fingerprint:"source-a")==record28)
precondition(store28.load(page28.id,fingerprint:"source-b")==nil)
precondition(store28.load(UUID(),fingerprint:"source-a")==nil)
try Data([0]).write(to:root28.appendingPathComponent(page28.id.uuidString+".json"));precondition(store28.load(page28.id,fingerprint:"source-a")==nil)
try FileManager.default.removeItem(at:root28)
print("PASS: recognition cache persistence, stale-source invalidation, malformed cache handling and irrelevant-edit immunity")
var history28=try DomainHistory(document:doc28);var converted28=DomainLayer(name:"Recognized text",kind:.text);converted28.payload=Data("Converted note".utf8)
try history28.execute([.addLayer(page28.id,converted28)])
precondition(history28.document.pages[0].layers.contains(ink28) && history28.document.pages[0].layers.contains(converted28))
history28.undo();precondition(history28.document.pages[0]==page28)
history28.redo();precondition(history28.document.pages[0].layers.contains(converted28))
print("PASS: non-destructive handwriting-to-text insertion and undo/redo")

// Beta 29: portable connections, tags and independent reusable layer copies.
var note29=DomainDocument(), other29=DomainDocument();note29.title="Symbols";other29.title="Studies"
note29.pages[0].tags=KnowledgeGraph.tags("Art, Arte, art, tensão, tensao, ,")
precondition(note29.pages[0].tags == ["Art","Arte","tensão"])
let address29=PageAddress(notebookID:note29.id,pageID:note29.pages[0].id)
let target29=PageAddress(notebookID:other29.id,pageID:other29.pages[0].id)
note29.pages[0].links=[target29];other29.pages[0].links=[address29]
let graph29=KnowledgeGraph([note29,other29]);precondition(graph29.backlinks(address29).count==1 && graph29.neighbors(address29).count==1)
precondition(graph29.resolve(target29)?.notebook=="Studies")
precondition(note29.indexEntries().contains{$0.matches("tensao")})
var history29=try DomainHistory(document:note29);var newPage29=note29.pages[0];newPage29.links=[];try history29.execute([.replacePage(newPage29)]);history29.undo();precondition(history29.document.pages[0].links==[target29])
var copied29=note29;copied29.pages[0].links=[address29,target29];let newID29=UUID();copied29.assignImportedIdentity(newID29)
precondition(copied29.pages[0].links==[PageAddress(notebookID:newID29,pageID:address29.pageID),target29])
let round29=try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(note29));precondition(round29==note29)
print("PASS: tags, cross-notebook links, backlinks, graph, search, undo and portable identity remapping")
let assetRoot29=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let assetStore29=AssetLibrary(file:assetRoot29.appendingPathComponent("library.json"))
var layer29=DomainLayer(name:"Symbol",kind:.geometry);layer29.payload=Data([1,2,3]);let asset29=ReusableAsset(name:"Symbol",layer:layer29)
try assetStore29.save([asset29]);let assets29=try assetStore29.load();precondition(assets29==[asset29]);let instance29=asset29.instance();precondition(instance29.id != layer29.id && instance29.payload==layer29.payload)
try FileManager.default.removeItem(at:assetRoot29)
print("PASS: persistent reusable assets and independent layer identities")

// Beta 30: source-atop RGB deposition preserves destination alpha.
let src30=SIMD4<Float>(0.5,0,0,0.5), dst30=SIMD4<Float>(0,0.25,0,0.25)
precondition(LayerCompositing.sourceAtop(src30,.zero) == .zero)
let mixed30=LayerCompositing.sourceAtop(src30,dst30)
precondition(mixed30==SIMD4<Float>(0.125,0.125,0,0.25))
precondition(LayerCompositing.sourceAtop(.zero,dst30)==dst30)
precondition(LayerCompositing.luminanceMask(red:255,green:255,blue:255)==255)
precondition(LayerCompositing.luminanceMask(red:0,green:0,blue:0)==0)
precondition(LayerCompositing.luminanceMask(red:128,green:128,blue:128)==128)
print("PASS: alpha-preserving source-atop equations and luminance mask reference")
var page30=note29.pages[0];page30.layers[0].alphaLocked=true;page30.layers[0].maskPNG=Data([1,2,3])
var doc30=note29;doc30.pages[0]=page30
let round30=try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(doc30));precondition(round30==doc30)
var history30=try DomainHistory(document:doc30);var unlocked30=page30;unlocked30.layers[0].alphaLocked=false;unlocked30.layers[0].maskPNG=nil
try history30.execute([.replacePage(unlocked30)]);history30.undo();precondition(history30.document.pages[0]==page30)
precondition((try! page30.recognitionBytes()) == (try! unlocked30.recognitionBytes())) // no painted content
print("PASS: mask and alpha-lock metadata serialization, undo and backward-compatible optional fields")

// Beta 30 completion: explicit raster copy preserves brush data, ordering and undo.
var doc301=DomainDocument();var p301=doc301.pages[0];p301.layers[0].payload=Data([1,2,3]);p301.layers[0].brushDefinition=Data([4]);p301.layers[0].maskPNG=Data([5]);p301.layers[0].opacity=0.5
let original301=p301.layers[0];p301.layers.append(DomainLayer(name:"Above",kind:.text));doc301.pages[0]=p301
let pixel301=try p301.applyPixelSelection(layerID:original301.id,png:Data([6,7]));precondition(p301.layers.count==3 && p301.layers[0].visible==false && p301.layers[0].payload==original301.payload)
precondition(p301.layers[1].id==pixel301 && p301.layers[1].kind == .image && p301.layers[1].brushDefinition==nil && p301.layers[1].maskPNG==original301.maskPNG && p301.layers[1].opacity==0.5)
let repeated301=try p301.applyPixelSelection(layerID:pixel301,png:Data([8]));precondition(repeated301==pixel301 && p301.layers.count==3 && p301.layers[1].payload==Data([8]))
var history301=try DomainHistory(document:doc301);try history301.execute([.replacePage(p301)]);history301.undo();precondition(history301.document.pages[0]==doc301.pages[0]);history301.redo();precondition(history301.document.pages[0]==p301)
print("PASS: pixel conversion preserves source, stacking, mask, opacity, repeated image edits and undo")
p301.exportProfile = .displayP3;doc301.pages[0]=p301;let decoded301=try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(doc301));precondition(decoded301==doc301)
let legacy301=try JSONDecoder().decode(DomainPage.self,from:Data("{\"id\":\"\(UUID())\",\"name\":\"Legacy\",\"kind\":\"fixed\",\"width\":100,\"height\":100,\"layers\":[]}".utf8));precondition(legacy301.exportProfile==nil)
print("PASS: output profile persistence and legacy sRGB default")
for value301 in stride(from:Float(0),through:1,by:0.125){precondition(BrushSensors.globalPressure(value301,gamma:1)==value301)}
precondition(BrushSensors.globalPressure(0.25,gamma:0.65)>0.25 && BrushSensors.globalPressure(0.25,gamma:1.6)<0.25)
precondition(BrushSensors.globalPressure(0,gamma:0.65)==0 && BrushSensors.globalPressure(1,gamma:1.6)==1)
print("PASS: neutral pressure identity, light/firm curves and endpoints")

// Combined Beta 31/32: notebook tools, old-format migration, immutable page reuse and portable backups.
do {
    var page=DomainPage();page.paperStyle="Dotted";page.paperSpacing=24;page.bookmarked=true;page.paperBackground=Data([1]);page.referenceImage=Data([2]);page.referenceOpacity=0.25
    let inherited=DomainPage().inheritPaper(from:page);precondition(inherited.paperStyle=="Dotted" && inherited.guideSpacing==24 && inherited.paperBackground==Data([1]) && inherited.referenceImage==nil && !inherited.hasBookmark)
    let copy=try JSONDecoder().decode(DomainPage.self,from:JSONEncoder().encode(page));precondition(copy==page && copy.hasBookmark && copy.tracingOpacity==0.25)
    let next=WritingViewport(x:0.8,y:0.1,zoom:3).nextLine(pageHeight:800,spacing:24);precondition(abs(next.x - (0.05 + 0.5 / 3)) < 0.0001 && abs(next.y-0.13)<0.0001 && next.zoom==3)
    print("PASS: custom paper inheritance, bookmark and reference persistence, writing viewport advancement")
}
do {
    let fm=FileManager.default,root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? fm.removeItem(at:root)}
    var doc=DomainDocument();doc.pages.append(DomainPage());doc.pages[0].layers[0].payload=Data(repeating:9,count:100000)
    let original=doc
    try fm.createDirectory(at:root.appendingPathComponent("revisions"),withIntermediateDirectories:true)
    try JSONEncoder().encode(doc).write(to:root.appendingPathComponent("revisions/0.json"))
    try JSONEncoder().encode(DomainPackage.Pointer(id:doc.id,revision:0)).write(to:root.appendingPathComponent("manifest.json"))
    let package=DomainPackage(root:root);let loaded=try package.load();precondition(loaded==original)
    doc.revision=1;doc.title="Migrated";try package.save(doc)
    let pageDir=root.appendingPathComponent("page-files");let files1=try fm.contentsOfDirectory(atPath:pageDir.path);precondition(files1.count==2)
    doc.revision=2;doc.pages[1].name="Edited";try package.save(doc);let files2=try fm.contentsOfDirectory(atPath:pageDir.path);precondition(files2.count==3)
    doc.revision=3;doc.selectedPageID=doc.pages[1].id;try package.save(doc);let files3=try fm.contentsOfDirectory(atPath:pageDir.path);precondition(files3.count==3)
    let loaded3=try package.load();precondition(loaded3==doc);let old=try package.readRevision(0);precondition(old==original)
    var history=try DomainHistory(document:doc);try history.execute([.restoreDocument(old)]);precondition(history.document.pages==original.pages && history.document.revision==4);history.undo();precondition(history.document.pages==doc.pages)
    print("PASS: legacy full-snapshot migration, changed-page-only writes, metadata-only reuse, old revision and undoable restore")
}
do {
    let fm=FileManager.default,root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? fm.removeItem(at:root)}
    let books=root.appendingPathComponent("Books"),brushes=root.appendingPathComponent("Brushes"),archives=root.appendingPathComponent("Archives"),destination=root.appendingPathComponent("Backup")
    var a=DomainDocument();let b=DomainDocument();a.pages[0].links=[PageAddress(notebookID:b.id,pageID:b.pages[0].id)]
    for d in [a,b]{try DomainPackage(root:books.appendingPathComponent(d.id.uuidString+".grimoire")).save(d)}
    try fm.createDirectory(at:archives,withIntermediateDirectories:true);try Data([1,2,3]).write(to:archives.appendingPathComponent("Original.brushset"))
    try fm.createDirectory(at:brushes,withIntermediateDirectories:true);try Data([4,5]).write(to:brushes.appendingPathComponent("custom.grimoirebrush"))
    let asset=ReusableAsset(name:"Symbol",layer:DomainLayer(name:"Symbol",kind:.geometry));try AssetLibrary(file:books.appendingPathComponent("assets/library.json")).save([asset])
    var organising=OrganisingState();organising.routines=[Routine(name:"Morning",items:[])];organising.stopNotes[a.id.uuidString]=StopNote(text:"Page two",date:Date(timeIntervalSince1970:1_800_000_000),pageID:nil)
    try OrganisingStore(notebooks:books).save(organising)
    try PortableBackup.make(at:destination,notebooks:books,archives:archives,brushes:brushes)
    let restoredBooks=root.appendingPathComponent("RestoredBooks"),restoredArchives=root.appendingPathComponent("RestoredArchives"),restoredBrushes=root.appendingPathComponent("RestoredBrushes")
    let report=try PortableBackup.restore(from:destination,notebooks:restoredBooks,archives:restoredArchives,brushes:restoredBrushes);precondition(report.contains("0 failed"))
    let loaded=try DomainPackage(root:restoredBooks.appendingPathComponent(a.id.uuidString+".grimoire")).load();precondition(loaded==a)
    let archive=try Data(contentsOf:restoredArchives.appendingPathComponent("Original.brushset"));precondition(archive==Data([1,2,3]))
    let custom=try Data(contentsOf:restoredBrushes.appendingPathComponent("custom.grimoirebrush"));precondition(custom==Data([4,5]))
    let assets=try AssetLibrary(file:restoredBooks.appendingPathComponent("assets/library.json")).load();precondition(assets==[asset])
    let restoredOrganising=OrganisingStore(notebooks:restoredBooks).load();precondition(restoredOrganising.routines==organising.routines && restoredOrganising.stopNotes==organising.stopNotes)
    let again=try PortableBackup.restore(from:destination,notebooks:restoredBooks,archives:restoredArchives,brushes:restoredBrushes);precondition(again.contains("0 failed") && again.contains("4 existing items skipped"))
    precondition(OrganisingStore(notebooks:restoredBooks).load().routines.count==1)
    print("PASS: portable backup, notebook/link identity preservation, original brush bytes, reusable assets, organising and non-overwriting restore")
}
do {
    var p=DomainPage();var layer=DomainLayer(name:"Circle",kind:.geometry);layer.payload=try JSONEncoder().encode(GeometryItem(shape:"Circle",x:50,y:50,width:30,height:30));p.layers=[layer];let svg=String(decoding:GeometrySVG.data(p),as:UTF8.self)
    precondition(svg.contains("210.0000mm") && svg.contains("297.0000mm") && svg.contains("<ellipse") && svg.contains("rx=\"15.0000\""))
    precondition(StencilThreshold.pixel(red:0,green:0,blue:0,threshold:150)==0 && StencilThreshold.pixel(red:255,green:255,blue:255,threshold:150)==255)
    precondition(StencilThreshold.pixel(red:0,green:0,blue:0,threshold:150,invert:true)==255)
    print("PASS: physical SVG dimensions, editable geometry projection and stencil luminance threshold")
}

// Professional drawing completion pass: output encoding and sampling.
do {
    precondition(ProfessionalColor.output16(0)==0 && ProfessionalColor.output16(1)==65535)
    precondition(abs(ProfessionalColor.encode(0.18)-0.461356)<0.0001)
    for i in 0...1000 {let x=Float(i)/1000;precondition(abs(ProfessionalColor.decode(ProfessionalColor.encode(x))-x)<0.00001)}
    precondition(ProfessionalColor.output16(0.2) != ProfessionalColor.output16(0.2001))
    var header=Data([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,1,0,0,0,1,16,6,0,0,0]);precondition(ProfessionalColor.is16BitPNG(header));header[24]=8;precondition(!ProfessionalColor.is16BitPNG(header));precondition(!ProfessionalColor.is16BitPNG(Data()))
    print("PASS: color transfer endpoints, round trip, 16-bit quantization and PNG header validation")
}
do {
    let transparent=SIMD4<Float>.zero,red=SIMD4<Float>(1,0,0,1),blue=SIMD4<Float>(0,0,1,1)
    let middle=WetPaint.bilinear(red,transparent,blue,transparent,x:0.5,y:0.5)
    precondition(middle==SIMD4<Float>(0.25,0,0.25,0.5));precondition(WetPaint.bilinear(red,transparent,blue,transparent,x:0,y:1)==blue)
    let mix=WetPaint.smudge(transparent,middle,coverage:1,strength:1);precondition(mix==middle && mix.x<=mix.w && mix.z<=mix.w)
    print("PASS: premultiplied wet sampling interpolation and transparent edge preservation")
}
do {
    let original=SIMD4<Float>(0.4,0,0,0.4),sample=SIMD4<Float>(0,0,0.8,0.8)
    let mix=WetPaint.smudge(original,sample,coverage:0.5,strength:1)
    let locked=WetPaint.preserveAlpha(mix,destination:original)
    precondition(locked.w==original.w && locked.x<original.x && locked.z>0 && locked.z<=locked.w)
    precondition(WetPaint.preserveAlpha(mix,destination:.zero) == .zero)
    precondition(WetPaint.preserveAlpha(.zero,destination:original)==original)
    print("PASS: wet smudge alpha lock, transparent destinations and blank pickup")
}

// Beta 32.2: reference math for extended-gamut conversion, live linear compositing,
// wet sampling and opt-in Pencil taper. No Apple SDK or GPU is used here.
do {
    for i in -200...200 {let x=Float(i)/100;precondition(abs(BrushFinishing.signedDecode(BrushFinishing.signedEncode(x))-x)<0.00002)}
    // Linear extended sRGB coordinates of Display P3 red, from inverse matrix.
    let red=BrushFinishing.linearP3(SIMD3<Float>(1.224745,-0.042058,-0.019642))
    precondition(abs(red.x-1)<0.0005 && abs(red.y)<0.0005 && abs(red.z)<0.0005)
    let white=BrushFinishing.linearP3(SIMD3<Float>(1,1,1));precondition(abs(white.x-1)<0.0002 && abs(white.y-1)<0.0002 && abs(white.z-1)<0.0003)
    let mixed=BrushFinishing.sourceOver(SIMD4<Float>(0.5,0,0,0.5),SIMD4<Float>(0,0,1,1));precondition(mixed==SIMD4<Float>(0.5,0,0.5,1))
    print("PASS: signed extended sRGB transfer, P3 primary conversion and linear premultiplied compositing")
}
do {
    let red=SIMD4<Float>(1,0,0,1),empty=SIMD4<Float>.zero
    precondition(BrushFinishing.pickup(red,[red,red,red,red])==red)
    precondition(BrushFinishing.pickup(red,[empty,empty,empty,empty])==SIMD4<Float>(0.5,0,0,0.5))
    precondition(BrushFinishing.wetPressure(0.8,pressure:0,response:1)==0 && BrushFinishing.wetPressure(0.8,pressure:0,response:0)==0.8)
    precondition(BrushFinishing.taper(0)==0.05 && BrushFinishing.taper(1)==1)
    precondition(BrushFinishing.strength(0,0)==1 && BrushFinishing.strength(0,1)==0)
    precondition(BrushFinishing.archiveTaperLength(0.5,diameter:24)==24)
    precondition(FineStroke.diameter(size:24,calibration:1,pressure:1,travel:0,startTaper:20,tilt:0,tiltResponse:0,speedScale:1,taperStrength:0)==24)
    print("PASS: wet footprint normalization, pressure response, taper mapping and fine spacing consistency")
}
do {
    let p=DomainPage();let legacy=p.previewPixels(rasterLayers:3,workingSurfaces:2,memory:.standard)!,wide=p.previewPixels(rasterLayers:3,workingSurfaces:2,widePreview:true,composite:true,memory:.standard)!
    precondition(wide.count<legacy.count && wide.count*80 <= 192*1024*1024)
    print("PASS: bounded high precision preview budget")
}
do {
    let a=DomainLayer(name:"A",kind:.raster),b=DomainLayer(name:"B",kind:.ink),c=DomainLayer(name:"C",kind:.image)
    precondition(LayerStackOrder.moved([a,b,c],from:a.id,to:c.id)==[b,c,a])
    precondition(LayerStackOrder.moved([a,b,c],from:c.id,to:a.id)==[c,a,b])
    precondition(LayerStackOrder.moved([a,b,c],from:UUID(),to:a.id)==[a,b,c])
    precondition(LayerStackOrder.moved([a,b,c],from:b.id,to:b.id)==[a,b,c])
    print("PASS: stable layer drag ordering, missing and identical targets")
}

// Beta 34: tool-control helpers and random prediction rollback.
do {
    precondition(ToolInteraction.recent("FF0000",in:"000000,FF0000,FFFFFF",limit:2)=="FF0000,000000")
    precondition(ToolInteraction.recent("bad",in:"FFFFFF")=="FFFFFF")
    precondition(ToolInteraction.sidebarCenter(height:800,panelHeight:450,fraction:0)==225)
    precondition(ToolInteraction.sidebarCenter(height:800,panelHeight:450,fraction:1)==575)
    precondition(ToolInteraction.sidebarCenter(height:300,panelHeight:450,fraction:1)==150)
    precondition(ToolInteraction.movedSidebar(0.5,delta:1000)==1)
    print("PASS: bounded movable controls and deduplicated recent colors")
}
do {
    var live=BrushCalibrationRandom(seed:42)
    _=live.next();var predicted=live
    let preview=(0..<8).map{_ in predicted.next()}
    let actual=(0..<8).map{_ in live.next()}
    precondition(preview==actual)
    var other=BrushCalibrationRandom(seed:43)
    precondition(other.next() != preview[0])
    print("PASS: stroke random stream can be copied for prediction without consuming confirmed samples")
}
do {
    let raw=SIMD2<Float>(30,0)
    precondition(BrushInput.limitLag(.zero,raw:raw,diameter:8)==SIMD2<Float>(26,0))
    precondition(BrushInput.limitLag(SIMD2<Float>(29,0),raw:raw,diameter:8)==SIMD2<Float>(29,0))
    precondition(BrushInput.limitLag(.zero,raw:raw,diameter:100)==SIMD2<Float>(18,0))
    print("PASS: bounded stabilization lag preserves nearby filtered samples")
}
// Beta 34.1: screen-space lag is bounded even at high zoom.
do {
    let raw=SIMD2<Float>(30,0)
    for zoom:Float in [0.25,1,2,8] {
        let result=BrushInput.limitScreenLag(.zero,raw:raw,diameter:24,screenScale:zoom)
        precondition((raw.x-result.x)*zoom <= 4.001)
        precondition(result.x >= 0 && result.x <= raw.x)
    }
    precondition(BrushInput.limitScreenLag(SIMD2<Float>(29.9,0),raw:raw,diameter:2,screenScale:1)==SIMD2<Float>(29.9,0))
    print("PASS: responsive stroke tracking bounds visible lag at every canvas zoom")
}

// Beta 35: real filesystem tests of queue ordering and recovery.
do {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:root)}
    let writer=BackgroundSave(),package=DomainPackage(root:root.appendingPathComponent("Book"))
    var doc=DomainDocument();try package.save(doc)
    for revision in 1...80 {
        doc.revision=revision;doc.pages[0].name="Edit \(revision)"
        writer.submit(doc,to:package){_,_,_ in}
    }
    try writer.flush(doc,to:package)
    let loaded=try package.load();precondition(loaded==doc)
    var other=DomainDocument();let second=DomainPackage(root:root.appendingPathComponent("Other"));other.title="Second book"
    writer.submit(other,to:second){_,_,_ in};writer.waitUntilIdle()
    let loadedOther=try second.load();precondition(loadedOther==other)
    print("PASS: serial background writer, rapid edit coalescing, flush barrier and notebook isolation")
}
do {
    let fm=FileManager.default,root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? fm.removeItem(at:root)}
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    let target=root.appendingPathComponent("Blocked");try Data([0]).write(to:target)
    let writer=BackgroundSave(),package=DomainPackage(root:target),doc=DomainDocument()
    var failed=false
    writer.submit(doc,to:package){_,_,result in if case .failure=result{failed=true}}
    writer.waitUntilIdle();precondition(failed)
    try fm.removeItem(at:target);try writer.flush(doc,to:package)
    let restored=try package.load();precondition(restored==doc)
    print("PASS: failed background write reported and explicit retry preserves latest snapshot")
}
do {
    let fm=FileManager.default,root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? fm.removeItem(at:root)}
    let package=DomainPackage(root:root);var doc=DomainDocument();try package.save(doc)
    let old=try Data(contentsOf:root.appendingPathComponent("manifest.json"))
    doc.revision=1;doc.title="Completed edit";doc.pages[0].name="Changed";try package.save(doc)
    try old.write(to:root.appendingPathComponent("manifest.json"),options:.atomic)
    try Data("invalid".utf8).write(to:root.appendingPathComponent("revisions/2.json"))
    let resumed=try package.resumeAfterInterruption();precondition(resumed.recovered && resumed.document==doc)
    let orphan=root.appendingPathComponent("page-files/\(UUID().uuidString).json");try Data([0]).write(to:orphan)
    do{_ = try package.removeOrphanPageFiles();preconditionFailure("corruption must prevent cleanup")}catch{}
    precondition(fm.fileExists(atPath:orphan.path));try fm.removeItem(at:root.appendingPathComponent("revisions/2.json"))
    let count=try package.removeOrphanPageFiles();precondition(count==1 && !fm.fileExists(atPath:orphan.path))
    let previous=try package.readRevision(0);precondition(previous.title != doc.title)
    let current=try package.load();precondition(current==doc)
    print("PASS: interrupted manifest recovery, invalid revision rejection and history-preserving orphan cleanup")
}
do {
    let fm=FileManager.default,root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? fm.removeItem(at:root)}
    let source=UserDefaults(suiteName:"grimoire-test-\(UUID())")!,target=UserDefaults(suiteName:"grimoire-test-\(UUID())")!
    var sourceSpaces=SpaceList(),targetSpaces=SpaceList()
    sourceSpaces.add("Garden",symbol:"leaf");sourceSpaces.rename(.work,to:"Studio");targetSpaces.rename(.work,to:"Office")
    try sourceSpaces.save(in:source);try targetSpaces.save(in:target)
    defer{for store in [source,target]{store.removeObject(forKey:SpaceList.storageKey)}}
    source.set("Dark",forKey:"grimoire.appearance");source.set("private",forKey:"not.grimoire");source.set("Folders",forKey:"grimoire.book.folders")
    target.set("Light",forKey:"grimoire.appearance")
    defer{for k in ["grimoire.appearance","grimoire.book.folders","not.grimoire"]{source.removeObject(forKey:k);target.removeObject(forKey:k)}}
    let books=root.appendingPathComponent("books"),doc=DomainDocument(),archive=root.appendingPathComponent("archive"),brush=root.appendingPathComponent("brush"),backup=root.appendingPathComponent("backup")
    let package=DomainPackage(root:books.appendingPathComponent(doc.id.uuidString+".grimoire"));try package.save(doc)
    let record=RecognitionRecord(fingerprint:"known",text:"test recognition",language:"English")
    try RecognitionStore(root:package.root.appendingPathComponent("recognition-v1")).save(record,page:doc.pages[0].id)
    try PortableBackup.make(at:backup,notebooks:books,archives:archive,brushes:brush,preferences:source)
    let restored=root.appendingPathComponent("restored")
    let result=try PortableBackup.restore(from:backup,notebooks:restored,archives:archive,brushes:brush,preferences:target)
    precondition(result.contains("0 failed"));precondition(target.string(forKey:"grimoire.appearance")=="Light" && target.string(forKey:"grimoire.book.folders")=="Folders" && target.object(forKey:"not.grimoire")==nil)
    let spaces=SpaceList.load(from:target);precondition(spaces.name(.work)=="Office" && spaces.space("Garden") != nil)
    let store=RecognitionStore(root:restored.appendingPathComponent(doc.id.uuidString+".grimoire/recognition-v1"));precondition(store.load(doc.pages[0].id,fingerprint:"known")==record)
    // Version 1 backups remain readable.
    try Data("GrimoireBackup1\n".utf8).write(to:backup.appendingPathComponent("format.txt"),options:.atomic)
    let legacy=try PortableBackup.restore(from:backup,notebooks:restored,archives:archive,brushes:brush);precondition(legacy.contains("0 failed"))
    print("PASS: portable recognition records, additive preferences, excluded unrelated settings and legacy backup compatibility")
}
do {
    let page=DomainPage();let full=page.rasterPixels!
    let fit=InteractivePreview.pixels(full:full,logicalWidth:page.width,logicalHeight:page.height,zoom:0.8,displayScale:2)
    let zoom=InteractivePreview.pixels(full:full,logicalWidth:page.width,logicalHeight:page.height,zoom:3,displayScale:2)
    precondition(fit.count<full.count && fit.width<=full.width && fit.height<=full.height)
    precondition(zoom==full && page.rasterPixels==full)
    precondition(InteractivePreview.pixels(full:full,logicalWidth:page.width,logicalHeight:page.height,zoom:0,displayScale:2)==full)
    print("PASS: adaptive screen preview preserves full-resolution export and restores detail at high zoom")
}
do {
    // Sticky notes and paper clips lie on the page, with undo, limits and persistence.
    var page = DomainPage()
    let note = PageAttachment.note(on: page, seed: 3)
    precondition(note.valid && note.kind == .note && note.text == "" && abs(note.rotation) <= 3)
    precondition(page.addAttachment(note) && page.attachments?.count == 1)
    let photo = Data(repeating: 7, count: 1200)
    let clip = PageAttachment.clip(on: page, image: photo, aspect: 1.5, seed: 4)
    precondition(clip.valid && abs(clip.width / clip.height - 1.5) < 1e-9)
    precondition(page.addAttachment(clip))
    page.updateAttachment(note.id) { $0.text = "Ask about the gold leaf"; $0.color = "Pink"; $0.folded = true }
    let edited = page.attachmentList[0]
    precondition(edited.text == "Ask about the gold leaf" && edited.color == "Pink" && edited.visibleHeight == 36)
    page.updateAttachment(note.id) { $0.width = 5 }
    precondition(page.attachmentList[0].width == note.width)
    page.bringAttachmentToFront(note.id); precondition(page.attachmentList.map(\.id) == [clip.id, note.id])
    let far = edited.moved(by: 10_000, -10_000, pageWidth: page.width, pageHeight: page.height)
    precondition(far.x <= page.width + far.width / 2 - 24 && far.y >= 24 - far.visibleHeight / 2)
    var doc = DomainDocument(); doc.pages = [page]; doc.selectedPageID = page.id
    try doc.validate()
    var history = try DomainHistory(document: doc)
    var next = page; next.removeAttachment(clip.id)
    try history.execute([.replacePage(next)]); precondition(history.document.pages[0].attachmentList.map(\.id) == [note.id])
    history.undo(); precondition(history.document.pages[0].attachmentList.count == 2)
    next.removeAttachment(note.id); precondition(next.attachments == nil)
    let restored = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(doc))
    precondition(restored == doc && restored.pages[0].attachmentList[0].image == photo)
    var broken = doc; broken.pages[0].attachments?[0].width = .nan
    do { try broken.validate(); preconditionFailure("invalid attachment accepted") } catch {}
    var crowded = DomainPage()
    for index in 0..<PageAttachment.maxCount { precondition(crowded.addAttachment(PageAttachment.note(on: crowded, seed: index))) }
    precondition(!crowded.addAttachment(PageAttachment.note(on: crowded)))
    precondition(!PageAttachment(kind: .clip, x: 0, y: 0, width: 100, height: 100).valid)
    precondition(doc.approximateBytes >= photo.count)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try DomainPackage(root: root).save(doc); PackageCache.shared.forget(root)
    let loaded = try DomainPackage(root: root).load()
    precondition(loaded.pages[0].attachments == doc.pages[0].attachments)

    // Riffling, page-stack edges, drying ink and writing sound levels.
    precondition(Riffle.index(at: 0, count: 50) == 0 && Riffle.index(at: 1, count: 50) == 49 && Riffle.index(at: 0.5, count: 50) == 25)
    precondition(Riffle.index(at: -3, count: 5) == 0 && Riffle.index(at: .nan, count: 5) == 0 && Riffle.index(at: 0.7, count: 1) == 0)
    precondition(Riffle.edgeLines(pages: 0) == 0 && Riffle.edgeLines(pages: 1) == 1 && Riffle.edgeLines(pages: 4) == 3 && Riffle.edgeLines(pages: 10_000) == 6)
    precondition(InkDrying.wetness(after: 0) == 1 && InkDrying.wetness(after: InkDrying.duration) == 0 && InkDrying.wetness(after: 99) == 0)
    precondition(InkDrying.wetness(after: 0.3) > InkDrying.wetness(after: 0.9))
    precondition(WritingSoundLevel.level(speed: 0, pressure: 1) == 0 && WritingSoundLevel.level(speed: 2000, pressure: 1) == 1)
    precondition(WritingSoundLevel.level(speed: 300, pressure: 0.2) < WritingSoundLevel.level(speed: 300, pressure: 0.9))
    precondition(WritingSoundLevel.level(speed: .infinity, pressure: 1) == 0)
    print("PASS: sticky notes and paper clips with limits, undo and storage; riffle, page edges, drying ink and sound levels")
}
do {
    // Procreate palettes: HSB swatches, null slots skipped, name kept, duplicates once.
    let json = Data(#"{"name":" Ink set ","swatches":[{"hue":0,"saturation":1,"brightness":1,"alpha":1},null,{"hue":0.5,"saturation":1,"brightness":0.5},{"hue":0,"saturation":0,"brightness":1},{"hue":0,"saturation":1,"brightness":1}]}"#.utf8)
    let palette = try ProcreateSwatches.palette(from: json, fallbackName: "Imported")
    precondition(palette.name == "Ink set" && palette.colors == ["FF0000", "008080", "FFFFFF"])
    let wrapped = try ProcreateSwatches.palette(from: Data(#"[{"name":"","swatches":[{"hue":0.6667,"saturation":1,"brightness":1}]}]"#.utf8), fallbackName: "Imported")
    precondition(wrapped.name == "Imported" && wrapped.colors == ["0000FF"])
    for bad in ["{}", #"{"swatches":[null,null]}"#, "not json"] {
        do { _ = try ProcreateSwatches.palette(from: Data(bad.utf8), fallbackName: "x"); preconditionFailure("accepted \(bad)") } catch {}
    }
    print("PASS: Procreate swatches import as palettes")
}
do {
    // Copy and paste: fresh IDs every time, nudged on the source page, placed above a layer.
    var page = DomainPage()
    let strokes = (0..<3).map { row in
        VectorInkStroke(samples: (0..<10).map { VectorInkSample(x: Double($0) * 10, y: 50 + Double(row) * 40, radius: 2) }, rgba: [0, 0, 0, 1])
    }
    var ink = DomainLayer.vectorInk()
    ink.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: strokes))
    page.layers = [ink]
    let clip = PageClip(layers: [ink], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height)
    let restored = try PageClip.decode(clip.encoded())
    precondition(restored == clip)
    var target = page
    let first = clip.paste(onto: &target, above: ink.id)
    let second = clip.paste(onto: &target, above: first.last, repeatCount: 1)
    precondition(target.layers.map(\.id) == [ink.id] + first + second)
    precondition(target.layers[1].transform?.x == PageClip.nudge && target.layers[2].transform?.x == PageClip.nudge * 2)
    let pastedStrokes = try VectorInkArtwork.decode(target.layers[1].payload).strokes
    precondition(pastedStrokes.count == 3 && Set(pastedStrokes.map(\.id)).isDisjoint(with: strokes.map(\.id)))
    var other = DomainPage()
    let elsewhere = clip.paste(onto: &other, above: nil)
    precondition(other.layers.last?.id == elsewhere.first && other.layers.last?.transform == nil)
    do { _ = try PageClip.decode(Data(#"{"version":1,"layers":[],"sourceWidth":1,"sourceHeight":1}"#.utf8)); preconditionFailure("empty clip accepted") } catch {}
    precondition(PageClip.text("  ", on: page) == nil && PageClip.text(" Hello ", on: page)?.layers[0].payload == Data("Hello".utf8))
    let photo = PageClip.image(Data([1, 2, 3]), pixelWidth: 4000, pixelHeight: 3000, on: page)
    let scale = photo?.layers[0].transform?.scale ?? 1
    precondition(scale > 0.1 && scale < 1)
    precondition(PageClip.image(Data([1]), pixelWidth: 0, pixelHeight: 10, on: page) == nil)

    // An eraser stroke on the writing also clears highlights under it, as one undo step.
    var highlight = Highlighter.layer()
    highlight.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: [
        VectorInkStroke(samples: (0..<20).map { VectorInkSample(x: Double($0) * 10, y: 90, radius: 9) }, rgba: [1, 0.8, 0.2, 1])]))
    var doc = DomainDocument(); var marked = page; marked.layers = [highlight, ink]; doc.pages = [marked]; doc.selectedPageID = marked.id
    var history = try DomainHistory(document: doc)
    var erasedInk = marked
    LayerTree.edit(&erasedInk.layers, ink.id) { layer in
        var artwork = (try? VectorInkArtwork.decode(layer.payload)) ?? VectorInkArtwork()
        artwork.erase(path: [LassoPoint(x: 95, y: 0), LassoPoint(x: 95, y: 200)], radius: 4)
        layer.payload = try? JSONEncoder().encode(artwork)
    }
    try history.execute([.replacePage(erasedInk)])
    var cleared = history.document.pages[0]
    precondition(Highlighter.erase(on: &cleared, path: [LassoPoint(x: 95, y: 0), LassoPoint(x: 95, y: 200)], radius: 4))
    let remainingHighlights = try VectorInkArtwork.decode(cleared.layers[0].payload).strokes.count
    precondition(remainingHighlights == 2)
    try history.amend([.replacePage(cleared)])
    history.undo()
    precondition(history.document.pages[0] == marked && !history.canUndo)
    var missed = marked
    precondition(!Highlighter.erase(on: &missed, path: [LassoPoint(x: 500, y: 500)], radius: 2) && missed == marked)
    var hidden = marked; hidden.layers[0].visible = false
    precondition(!Highlighter.erase(on: &hidden, path: [LassoPoint(x: 95, y: 90)], radius: 4))
    print("PASS: copy and paste with fresh IDs and nudges, pasted images and text, highlights erased with the writing in one undo")
}
// E2: notebook paper stored once, note handwriting limits, text box markup, contents.
do {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    doc.pages.append(DomainPage()); doc.pages.append(DomainPage())
    var history = try DomainHistory(document: doc)
    let paper = Data((0..<50_000).map { UInt8($0 % 251) })
    try history.execute([.setNotebookPaper(paper)])
    precondition(history.document.notebookPaper == paper && history.document.pagesWithPaper == 3)
    try package.save(history.document)
    let stored = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("paper-assets").path)
    precondition(stored.count == 1, "one paper file for every page")
    let reread = try package.readRevision(history.document.revision)
    precondition(reread == history.document && reread.pages.allSatisfy { $0.paperAsset == nil && $0.paperBackground == paper })
    let firstStored = try package.firstPage()
    precondition(firstStored?.paperBackground == paper)
    var oneOff = history.document; oneOff.revision += 1
    oneOff.pages[1].paperBackground = Data(repeating: 7, count: 900)
    try package.save(oneOff)
    let papers = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("paper-assets").path)
    let oneOffRead = try package.readRevision(oneOff.revision)
    precondition(papers.count == 2 && oneOffRead == oneOff)
    precondition(oneOff.notebookPaper == nil && NotebookPaper.assetName(paper) != NotebookPaper.assetName(Data(repeating: 7, count: 900)))
    precondition(NotebookPaper.validName(NotebookPaper.assetName(paper)) && !NotebookPaper.validName("../x") && !NotebookPaper.validName(""))
    try history.execute([.setNotebookPaper(nil)])
    precondition(history.document.pagesWithPaper == 0)
    history.undo()
    precondition(history.document.pagesWithPaper == 3)
    var invalidPaper = history.document; invalidPaper.pages[0].paperAsset = "abc"
    do { try invalidPaper.validate(); fatalError("unhydrated paper accepted") } catch DomainError.invalid {}
    do { try history.execute([.setNotebookPaper(Data(count: NotebookPaper.maxBytes + 1))]); fatalError("huge paper accepted") } catch DomainError.invalid {}

    var note = PageAttachment.note(on: DomainPage())
    note.ink = Data(count: 1000)
    precondition(note.valid && note.inkSize.width == PageAttachment.inkWidth && note.inkSize.height == PageAttachment.inkWidth)
    note.ink = Data(count: PageAttachment.maxInkBytes + 1); precondition(!note.valid)
    var clip = PageAttachment.clip(on: DomainPage(), image: Data(count: 10), aspect: 2); clip.ink = Data(count: 4)
    precondition(!clip.valid)

    let markup = "# Title\nSome **bold** and *italic* words\n  - nested item\n12. twelfth\nA lone * star and **open"
    let lines = TextBoxMarkup.parse(markup)
    precondition(lines.count == 5 && lines.map(\.source).joined(separator: "\n") == markup, "markup keeps every character")
    precondition(lines[0].kind == .heading(1) && TextBoxMarkup.plain(lines[0]) == "Title")
    precondition(lines[1].runs.contains { $0.text == "bold" && $0.bold && !$0.italic } && lines[1].runs.contains { $0.text == "italic" && $0.italic })
    precondition(lines[2].kind == .bullet && lines[2].indent == 1 && lines[3].kind == .numbered(12))
    precondition(!lines[4].runs.contains { $0.marker }, "unpaired markers stay as text")
    precondition(TextBoxMarkup.line("#hashtag").kind == .paragraph && TextBoxMarkup.line("  # not").kind == .paragraph)
    precondition(TextBoxMarkup.line("\\*literal*").runs.filter { $0.italic }.isEmpty)
    let (bold, boldSelection) = TextBoxMarkup.toggleWrap("make this loud", selection: NSRange(location: 10, length: 4), marker: "**")
    precondition(bold == "make this **loud**" && boldSelection == NSRange(location: 12, length: 4))
    let (plainAgain, back) = TextBoxMarkup.toggleWrap(bold, selection: boldSelection, marker: "**")
    precondition(plainAgain == "make this loud" && back == NSRange(location: 10, length: 4))
    let (listed, _) = TextBoxMarkup.setLines("one\ntwo\nthree", selection: NSRange(location: 0, length: 7), to: .numbered(1))
    precondition(listed == "1. one\n2. two\nthree")
    let (unlisted, _) = TextBoxMarkup.setLines(listed, selection: NSRange(location: 0, length: 10), to: .numbered(1))
    precondition(unlisted == "one\ntwo\nthree")
    let (heading, caret) = TextBoxMarkup.setLines("Chapter one", selection: NSRange(location: 4, length: 0), to: .heading(1))
    precondition(heading == "# Chapter one" && caret.location == 6)
    let (bullets, _) = TextBoxMarkup.setLines("- a\n- b", selection: NSRange(location: 0, length: 0), to: .bullet)
    precondition(bullets == "a\n- b")
    precondition(TextBoxStyle.standard(on: DomainPage()).valid && !TextBoxStyle(x: 0, y: 0, width: 10).valid)
    var boxed = DomainDocument(); var textLayer = DomainLayer(name: "Text", kind: .text)
    textLayer.textBox = TextBoxStyle(x: 0, y: 0, width: 5); boxed.pages[0].layers.append(textLayer)
    do { try boxed.validate(); fatalError("narrow box accepted") } catch DomainError.invalid {}
    precondition(PageClip.text("hello", on: DomainPage())?.layers.first?.textBox != nil)

    var book = DomainDocument()
    book.pages = (0..<5).map { i in var p = DomainPage(); p.name = "P\(i)"; return p }
    book.pages[1].heading = 1; book.pages[3].heading = 2; book.pages[4].heading = 9; book.pages[3].name = "Ferns *wild*"
    let contents = NotebookContents(book)
    precondition(contents.entries.map(\.pageIndex) == [1, 3] && contents.entries.map(\.level) == [1, 2])
    let page = NotebookContents.page(for: book)
    let text = String(data: page.layers[0].payload ?? Data(), encoding: .utf8) ?? ""
    precondition(text.contains("**P1** · 3") && text.contains("  - Ferns \\*wild\\* · 5") && page.layers[0].textBox != nil)
    precondition(NotebookContents(DomainDocument()).markup().contains("Mark pages"))
    print("PASS: notebook paper stored once and shared, note handwriting limits, text box markup and editing, contents from chapters")
}
// E3: endless pages grow at the foot and nothing already on the page moves.
do {
    func place(_ t: LayerTransform?, _ c: (x: Double, y: Double), _ p: (x: Double, y: Double)) -> (x: Double, y: Double) {
        let t = t ?? LayerTransform(), a = t.rotation * .pi / 180
        let dx = p.x - c.x, dy = p.y - c.y
        return (c.x + t.scale * (cos(a) * dx - sin(a) * dy) + t.x, c.y + t.scale * (sin(a) * dx + cos(a) * dy) + t.y)
    }
    func near(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double)) -> Bool { abs(a.x - b.x) < 1e-6 && abs(a.y - b.y) < 1e-6 }
    var page = DomainPage(); page.width = 600; page.height = 800; page.printDPI = 150
    page.layers = [.vectorInk()]
    var moved = DomainLayer(name: "Moved", kind: .vectorInk); moved.transform = LayerTransform(x: 10, y: -20, scale: 1.5, rotation: 30)
    var photo = DomainLayer(name: "Photo", kind: .image); photo.payload = Data([1]); photo.transform = LayerTransform(x: 5, y: 7, scale: 0.6, rotation: -12)
    var tall = DomainLayer(name: "Tall", kind: .image); tall.payload = Data([2])
    var label = DomainLayer(name: "Label", kind: .text); label.payload = Data("Hi".utf8)
    var group = DomainLayer(name: "Group", kind: .group); group.transform = LayerTransform(x: 0, y: 30, scale: 1, rotation: 0); group.children = [moved]
    page.layers += [moved, photo, tall, label, group]
    let sizes: [UUID: (width: Double, height: Double)] = [photo.id: (400, 200), tall.id: (100, 900)]
    let step = EndlessPage.step(for: page)
    let grown = try page.extended(by: step, imageSizes: sizes)
    precondition(grown.height == 800 + step && grown.width == 600 && step == 360)
    precondition(grown.layers[0].transform == nil, "untransformed layers are untouched")
    let c = (x: 300.0, y: 400.0), c2 = (x: 300.0, y: 400 + step / 2)
    for p in [(0.0, 0.0), (123.0, 456.0), (600.0, 800.0)] {
        precondition(near(place(moved.transform, c, p), place(grown.layers[1].transform, c2, p)), "a transformed layer stays put")
        precondition(near(place(group.transform, c, p), place(grown.layers[5].transform, c2, p)), "a group stays put")
        precondition(near(place(moved.transform, c, p), place(grown.layers[5].children[0].transform, c2, p)))
    }
    for (layer, index) in [(photo, 2), (tall, 3)] {
        let size = sizes[layer.id]!
        let old = EndlessPage.placement(of: size, inWidth: 600, height: 800)
        let new = EndlessPage.placement(of: size, inWidth: 600, height: 800 + step)
        for u in [(0.0, 0.0), (size.width, size.height), (37.0, 81.0)] {
            let before = place(layer.transform, c, (old.x + old.scale * u.0, old.y + old.scale * u.1))
            let after = place(grown.layers[index].transform, c2, (new.x + new.scale * u.0, new.y + new.scale * u.1))
            precondition(near(before, after), "an image keeps its place and size")
        }
    }
    precondition(near(place(label.transform, c, c), place(grown.layers[4].transform, c2, c2)), "an old centred label stays where it was")
    precondition(EndlessPage.shouldGrow({ var p = grown; p.kind = .infinite; return p }(), afterWritingAt: grown.height * 0.9))
    precondition(!EndlessPage.shouldGrow(grown, afterWritingAt: grown.height * 0.9) && !EndlessPage.shouldGrow({ var p = grown; p.kind = .infinite; return p }(), afterWritingAt: 10))
    var masked = page; masked.layers[0].maskPNG = Data([0])
    do { _ = try masked.extended(by: 100, imageSizes: sizes); fatalError("masked page grew") } catch EndlessPage.Refusal.layerMask {}
    var pdf = page; pdf.pdfBackground = Data([0])
    do { _ = try pdf.extended(by: 100, imageSizes: sizes); fatalError("pdf page grew") } catch EndlessPage.Refusal.pdfPage {}
    do { _ = try page.extended(by: 100, imageSizes: [:]); fatalError("unknown image size accepted") } catch EndlessPage.Refusal.unreadableImage {}
    var huge = page; huge.printDPI = 600; huge.height = 16384 / (600.0 / 72) - 10
    do { _ = try huge.extended(by: 400, imageSizes: sizes); fatalError("page grew past the raster limit") } catch EndlessPage.Refusal.tooLarge {}
    let same = try page.extended(by: 0, imageSizes: sizes)
    precondition(same == page)
    print("PASS: endless pages grow at the foot with transforms, groups, images and labels kept in place, and refuse what cannot grow")
}
do {
    // Fewer join discs, same coverage: every point of every sample disc stays filled.
    func covered(_ x: Double, _ y: Double, _ points: [VectorInkSample], discs: [Int]) -> Bool {
        let tolerance = VectorInkStroke.joinTolerance * 2
        for i in discs where hypot(x - points[i].x, y - points[i].y) <= points[i].radius + tolerance { return true }
        var inside = false
        VectorInkStroke.quads(points) { quad in
            guard !inside else { return }
            var sign = 0.0, ok = true
            for k in 0..<4 {
                let a = quad[k], b = quad[(k + 1) % 4]
                let ex = b.x - a.x, ey = b.y - a.y, length = max(1e-9, hypot(ex, ey))
                let cross = (ex * (y - a.y) - ey * (x - a.x)) / length
                if sign == 0 && abs(cross) > tolerance { sign = cross > 0 ? 1 : -1 }
                if sign != 0 && cross * sign < -tolerance { ok = false; break }
            }
            if ok { inside = true }
        }
        return inside
    }
    func check(_ points: [VectorInkSample]) -> Int {
        let discs = VectorInkStroke.joinDiscs(points)
        precondition(discs.first == 0 && discs.last == points.count - 1 && discs == discs.sorted())
        for sample in points {
            for k in 0..<16 {
                let angle = Double(k) * Double.pi / 8, r = sample.radius * 0.999
                precondition(covered(sample.x + cos(angle) * r, sample.y + sin(angle) * r, points, discs: discs))
            }
        }
        return discs.count
    }
    let wave = (0..<380).map { i -> VectorInkSample in
        let t = Double(i) / 379
        return VectorInkSample(x: 48 + t * 500, y: 200 + sin(t * 4 * Double.pi) * 8, radius: 0.35 + (0.2 + 0.8 * t) * 3.5)
    }
    let waveDiscs = check(wave)
    precondition(waveDiscs < 60)
    let line = (0..<50).map { VectorInkSample(x: Double($0) * 2, y: 10, radius: 2) }
    precondition(VectorInkStroke.joinDiscs(line) == [0, 49])
    _ = check(line)
    let zigzag = (0..<40).map { VectorInkSample(x: Double($0) * 6, y: $0 % 2 == 0 ? 0 : 6, radius: 1.5) }
    precondition(check(zigzag) == 40)
    let pause = [VectorInkSample(x: 0, y: 0, radius: 1), VectorInkSample(x: 5, y: 0, radius: 1), VectorInkSample(x: 5, y: 0, radius: 2), VectorInkSample(x: 10, y: 0, radius: 1)]
    precondition(VectorInkStroke.joinDiscs(pause) == [0, 1, 2, 3])
    _ = check(pause)
    let swell = [VectorInkSample(x: 0, y: 0, radius: 1), VectorInkSample(x: 1, y: 0, radius: 4), VectorInkSample(x: 2, y: 0, radius: 1)]
    precondition(VectorInkStroke.joinDiscs(swell) == [0, 1, 2])
    precondition(VectorInkStroke.joinDiscs([VectorInkSample(x: 1, y: 1, radius: 1)]) == [0])
    print("PASS: stroke outlines keep only needed join discs (\(waveDiscs) of 380 on a dense stroke) with full coverage")
}
do {
    // Ribbon bookmark and paper finish are notebook properties with undo.
    var doc = DomainDocument(); doc.pages.append(DomainPage()); doc.pages.append(DomainPage())
    var history = try DomainHistory(document: doc)
    let marked = doc.pages[1].id
    try history.execute([.setRibbon(marked)])
    precondition(history.document.ribbonPageID == marked && history.canUndo)
    history.undo(); precondition(history.document.ribbonPageID == nil)
    history.redo(); precondition(history.document.ribbonPageID == marked)
    do { try history.execute([.setRibbon(UUID())]); preconditionFailure("ribbon on a missing page") } catch DomainError.missing {}
    try history.execute([.removePage(marked)]); precondition(history.document.ribbonPageID == nil)
    history.undo(); precondition(history.document.ribbonPageID == marked)
    try history.execute([.setPaperFinish("Kraft")])
    precondition(history.document.paperFinish == "Kraft" && history.document.pages.allSatisfy { $0.paperFinish == "Kraft" })
    try history.execute([.addPage(DomainPage())]); precondition(history.document.pages.last?.paperFinish == "Kraft")
    var ownPaper = DomainPage(); ownPaper.paperFinish = "Laid"
    try history.execute([.insertPage(ownPaper, after: history.document.pages[0].id)])
    precondition(history.document.pages[1].paperFinish == "Laid")
    try history.execute([.setPaperFinish("Smooth")])
    precondition(history.document.paperFinish == nil && history.document.pages.allSatisfy { $0.paperFinish == nil })
    history.undo(); precondition(history.document.pages.contains { $0.paperFinish == "Laid" })
    history.redo()
    precondition(PaperFinish(stored: nil) == .smooth && PaperFinish(stored: "Laid") == .laid && PaperFinish(stored: "Velvet") == .smooth)
    var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(DomainDocument())) as! [String: Any]
    legacy["ribbonPageID"] = nil; legacy["paperFinish"] = nil
    let decoded = try JSONDecoder().decode(DomainDocument.self, from: JSONSerialization.data(withJSONObject: legacy))
    precondition(decoded.ribbonPageID == nil && decoded.paperFinish == nil)
    var finished = history.document; finished.paperFinish = "Laid"
    let roundTrip = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(finished))
    precondition(roundTrip.paperFinish == "Laid" && roundTrip.ribbonPageID == marked)

    // Paper grain: deterministic, gentle, and coarser for rougher papers.
    func variance(_ values: [Float]) -> Double {
        let mean = values.reduce(0.0) { $0 + Double($1) } / Double(values.count)
        return values.reduce(0.0) { $0 + (Double($1) - mean) * (Double($1) - mean) } / Double(values.count)
    }
    for finish in PaperFinish.allCases {
        let tile = PaperGrain.tile(finish, size: 64)
        precondition(tile.count == 64 * 64 && tile == PaperGrain.tile(finish, size: 64))
        let mean = tile.reduce(0.0) { $0 + Double($1) } / Double(tile.count)
        precondition(mean > 0.95 && mean < 1.02 && tile.allSatisfy { $0 >= 0.86 && $0 <= 1.08 })
    }
    precondition(variance(PaperGrain.tile(.smooth, size: 64)) < variance(PaperGrain.tile(.kraft, size: 64)))
    precondition(PaperGrain.tile(.cotton, size: 64) != PaperGrain.tile(.kraft, size: 64))

    // Page curl: the page is conserved, the flap mirrors what lifted, the sheet never stretches.
    let w = 600.0, h = 800.0
    let flat = PageCurl.shape(width: w, height: h, corner: .bottomRight, pointer: PageCurl.Point(x: w, y: h))
    precondition(flat.revealed.isEmpty && abs(PageCurl.area(flat.kept) - w * h) < 1e-6)
    let pointer = PageCurl.Point(x: 360, y: 700)
    let lifted = PageCurl.shape(width: w, height: h, corner: .bottomRight, pointer: pointer)
    precondition(abs(PageCurl.area(lifted.kept) + PageCurl.area(lifted.revealed) - w * h) < 1e-3)
    precondition(abs(PageCurl.area(lifted.flap) - PageCurl.area(lifted.revealed)) < 1e-3 && PageCurl.area(lifted.revealed) > 0)
    precondition(lifted.flap.contains { abs($0.x - pointer.x) < 1e-6 && abs($0.y - pointer.y) < 1e-6 })
    precondition(lifted.foldStart != nil && lifted.foldEnd != nil)
    let back = PageCurl.shape(width: w, height: h, corner: .topLeft, pointer: PageCurl.Point(x: 200, y: 90))
    precondition(PageCurl.area(back.revealed) > 0 && abs(PageCurl.area(back.kept) + PageCurl.area(back.revealed) - w * h) < 1e-3)
    let far = PageCurl.clamp(PageCurl.Point(x: -5 * w, y: h), corner: .bottomRight, width: w, height: h)
    precondition(hypot(far.x - 0, far.y - h) <= w + 1e-6 && hypot(far.x, far.y) <= hypot(w, h) + 1e-6)
    let near = PageCurl.clamp(pointer, corner: .bottomRight, width: w, height: h)
    precondition(near == pointer)
    precondition(PageCurl.progress(PageCurl.Point(x: w, y: h), corner: .bottomRight, width: w) == 0)
    precondition(abs(PageCurl.progress(PageCurl.Point(x: 0, y: h), corner: .bottomRight, width: w) - 0.5) < 1e-9)
    precondition(PageCurl.progress(PageCurl.Point(x: -w, y: h), corner: .bottomRight, width: w) == 1)
    precondition(abs(PageCurl.progress(PageCurl.Point(x: w, y: 0), corner: .topLeft, width: w) - 0.5) < 1e-9)
    print("PASS: ribbon bookmark and paper finish with undo, seamless paper grain and page-curl geometry")
}
do {
    var book = DomainDocument(); book.title = "Herbal"
    book.pages = (0..<5).map { index in var page = DomainPage(); page.name = "Leaf \(index)"; return page }
    func at(_ index: Int) -> PageAddress { PageAddress(notebookID: book.id, pageID: book.pages[index].id) }
    book.pages[0].links = [at(1), PageAddress(notebookID: UUID(), pageID: UUID())]
    book.pages[1].links = [at(2)]
    book.pages[3].links = [at(2)]
    let graph = KnowledgeGraph([book])
    let one = GraphNeighborhood.around(at(0), in: graph, depth: 1)
    precondition(one.nodes.map(\.address) == [at(0), at(1)] && one.edges == [.init(a: 0, b: 1)] && one.hidden == 0)
    let two = GraphNeighborhood.around(at(0), in: graph, depth: 2)
    precondition(two.nodes.map(\.address) == [at(0), at(1), at(2)] && two.nodes.map(\.depth) == [0, 1, 2] && two.edges.count == 2)
    let library = GraphNeighborhood.around(at(0), in: graph, depth: nil)
    precondition(library.nodes.count == 4 && !library.nodes.contains { $0.address == at(4) } && library.nodes[0].address == at(0))
    precondition(library.nodes.first { $0.address == at(2) }?.degree == 2 && library.edges.count == 3)
    let capped = GraphNeighborhood.around(at(0), in: graph, depth: nil, limit: 2)
    precondition(capped.nodes.count == 2 && capped.hidden == 2 && capped.nodes[0].address == at(0))
    let lonely = GraphNeighborhood.around(at(4), in: graph, depth: 1)
    precondition(lonely.nodes.map(\.address) == [at(4)] && lonely.edges.isEmpty)
    let layout = ForceLayout.positions(count: library.nodes.count, edges: library.edges)
    precondition(layout == ForceLayout.positions(count: library.nodes.count, edges: library.edges))
    precondition(layout[0] == ForceLayout.Point(x: 0, y: 0) && layout.allSatisfy { abs($0.x) <= 1.0001 && abs($0.y) <= 1.0001 && $0.x.isFinite && $0.y.isFinite })
    func gap(_ a: Int, _ b: Int) -> Double { let dx = layout[a].x - layout[b].x, dy = layout[a].y - layout[b].y; return sqrt(dx * dx + dy * dy) }
    let index = Dictionary(uniqueKeysWithValues: library.nodes.enumerated().map { ($0.element.address, $0.offset) })
    precondition(gap(index[at(0)]!, index[at(1)]!) < gap(index[at(0)]!, index[at(3)]!))
    precondition(ForceLayout.positions(count: 0, edges: []).isEmpty && ForceLayout.positions(count: 1, edges: []) == [ForceLayout.Point(x: 0, y: 0)])
    let free = ForceLayout.positions(count: 6, edges: [], pinFirst: false)
    precondition(free.count == 6 && free.allSatisfy { abs($0.x) <= 1.0001 && abs($0.y) <= 1.0001 })
    // Tags shared by two shown pages become a hub linked to both; a tag on one page does not.
    var tagged = book
    tagged.pages[0].tags = ["Herbs", "solo"]; tagged.pages[1].tags = ["herbs"]; tagged.pages[2].tags = ["Hérbs", "moon"]
    let hubs = GraphNeighborhood.around(at(0), in: KnowledgeGraph([tagged]), depth: 2).addingTags()
    let hubIndex = hubs.nodes.firstIndex { $0.isTag }!
    precondition(hubs.nodes.filter(\.isTag).count == 1 && hubs.nodes[hubIndex].tag == "Herbs" && hubs.nodes[hubIndex].degree == 3)
    precondition(hubs.edges.filter { $0.b == hubIndex }.count == 3 && hubs.edges.count == 5 && hubs.nodes[hubIndex].id == "tag:Herbs")
    precondition(two.addingTags().nodes.count == two.nodes.count)
    print("PASS: graph neighbourhood depth, library view, limits tag hubs and deterministic force layout")
}
do {
    let fm = FileManager.default, base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let package = DomainPackage(root: base.appendingPathComponent("a.grimoire"))
    var doc = DomainDocument(); doc.title = "Herbal"; doc.pages[0].tags = ["botany", "ink"]
    var second = DomainPage(); second.tags = ["ink", "gold"]; doc.pages.append(second)
    try package.save(doc)
    let firstLoad = try package.load(); precondition(firstLoad == doc && PackageCache.shared.cachedDocumentCount >= 1)
    PackageCache.shared.forget(package.root)
    let summary = try package.summary()
    precondition(summary == NotebookSummary(doc) && summary.pageCount == 2 && summary.tags == ["botany", "gold", "ink"] && !summary.hasCustomCover)
    let outline = try package.knowledgePages()
    precondition(outline == KnowledgeGraph([doc]).pages)
    let firstPage = try package.firstPage(), noCover = try package.coverImage()
    precondition(firstPage == doc.pages[0] && noCover == nil)
    let cachedLoad = try package.load(), cachedSummary = try package.summary()
    precondition(cachedLoad == doc && cachedSummary == summary)
    // A newer save replaces what is remembered; an older manifest put back is read from disk.
    let committed = try Data(contentsOf: package.root.appendingPathComponent("manifest.json"))
    doc.revision = 1; doc.title = "Herbarium"; doc.coverImage = Data([1, 2, 3]); try package.save(doc)
    let saved = try package.load(), savedSummary = try package.summary(), savedCover = try package.coverImage()
    precondition(saved == doc && savedSummary.title == "Herbarium" && savedSummary.hasCustomCover && savedCover == Data([1, 2, 3]))
    PackageCache.shared.forget(package.root)
    let diskCover = try package.coverImage(), diskSummary = try package.summary()
    precondition(diskCover == Data([1, 2, 3]) && diskSummary.hasCustomCover && diskSummary.title == "Herbarium")
    try committed.write(to: package.root.appendingPathComponent("manifest.json"), options: .atomic)
    let reverted = try package.load()
    let revertedSummary = try package.summary()
    precondition(reverted.revision == 0 && reverted.title == "Herbal" && revertedSummary.title == "Herbal")
    // Only a few whole notebooks stay in memory.
    for index in 0..<(PackageCache.documentLimit + 3) {
        let other = DomainPackage(root: base.appendingPathComponent("n\(index).grimoire"))
        try other.save(DomainDocument()); _ = try other.load()
    }
    precondition(PackageCache.shared.cachedDocumentCount <= PackageCache.documentLimit)
    print("PASS: package cache follows the manifest, Library summaries skip artwork, and memory stays bounded")
}
do {
    var print600 = DomainPage(); print600.printDPI = 600
    let full = print600.rasterPixels!
    precondition(full == PagePixels(width:4961,height:7016) && RasterLimits.allows(full))
    var letter = DomainPage(width:612,height:792,printDPI:600)
    precondition(letter.rasterPixels == PagePixels(width:5100,height:6600))
    letter.printDPI = 450; precondition(letter.rasterPixels == nil)
    var a3 = DomainPage(width:842,height:1191,printDPI:600); precondition(a3.rasterPixels == nil)
    a3.printDPI = 300; precondition(a3.rasterPixels != nil)
    precondition(!RasterLimits.allows(width:16385,height:10) && !RasterLimits.allows(width:0,height:10) && RasterLimits.allows(width:16384,height:2000))
    let doc = DomainDocument(pages:[print600]); try doc.validate()
    let gib: UInt64 = 1_073_741_824
    precondition(PreviewMemory.forDevice(physicalMemory:4*gib) == .standard && PreviewMemory.forDevice(physicalMemory:6*gib) == .large)
    precondition(PreviewMemory.forDevice(physicalMemory:8*gib) == .pro && PreviewMemory.forDevice(physicalMemory:12*gib) == .pro)
    for layers in 1...12 {
        let small = print600.previewPixels(rasterLayers:layers,workingSurfaces:2,memory:.standard)!
        let big = print600.previewPixels(rasterLayers:layers,workingSurfaces:2,memory:.pro)!
        precondition(big.count >= small.count && big.count <= full.count)
        precondition(Double(big.count)*(12*Double(layers)+16) <= PreviewMemory.pro.bytes && Double(big.count)*Double(layers) <= PreviewMemory.pro.pixels)
    }
    let a4 = DomainPage()
    precondition(a4.previewPixels(rasterLayers:4,workingSurfaces:2,memory:.pro)!.count > a4.previewPixels(rasterLayers:4,workingSurfaces:2,memory:.standard)!.count)
    precondition(a4.previewPixels(rasterLayers:2,workingSurfaces:2,memory:.pro) == a4.rasterPixels)
    let zoomed = InteractivePreview.pixels(full:full,logicalWidth:print600.width,logicalHeight:print600.height,zoom:8,displayScale:2)
    precondition(zoomed == full)
    print("PASS: 600 DPI pages, shared raster limits and memory-scaled canvas preview")
}

do {
    precondition(ToolInteraction.menuOpacity(0.72,reduceTransparency:false)==0.72)
    precondition(ToolInteraction.menuOpacity(0.1,reduceTransparency:false)==0.55)
    precondition(ToolInteraction.menuOpacity(2,reduceTransparency:false)==1)
    precondition(ToolInteraction.menuOpacity(.nan,reduceTransparency:false)==ToolInteraction.defaultMenuOpacity)
    precondition(ToolInteraction.menuOpacity(0.55,reduceTransparency:true)==1)
    print("PASS: menu opacity defaults, clamping, invalid values and accessibility override")
}

do {
    let defaults=PencilQuickMenu.defaults
    let raw=PencilQuickMenu.encode(defaults)
    precondition(PencilQuickMenu.decode(raw)==defaults)
    precondition(PencilQuickMenu.decode("")==defaults)
    precondition(PencilQuickMenu.decode("unknown|Eraser|Empty")[2] == .none)
    let custom=PencilQuickMenu.replacing(raw,slot:1,with:.eyedropper)
    precondition(PencilQuickMenu.decode(custom)[1] == .eyedropper)
    precondition(PencilQuickMenu.decode(custom)[0] == defaults[0])
    precondition(PencilQuickMenu.replacing(raw,slot:6,with:.fit)==raw)
    let prefs=UserDefaults(suiteName:"grimoire-quickmenu-test-\(UUID())")!
    prefs.set(custom,forKey:"grimoire.squeeze.slots")
    precondition(PencilQuickMenu.decode(prefs.string(forKey:"grimoire.squeeze.slots")!)==PencilQuickMenu.decode(custom))
    prefs.removeObject(forKey:"grimoire.squeeze.slots")
    print("PASS: six customizable squeeze shortcuts, persisted slot ordering, invalid values and empty slots")
}
do {
    let area=CGSize(width:1000,height:600),panel=CGSize(width:276,height:184)
    let interior=CGPoint(x:370,y:220)
    precondition(PencilQuickMenu.center(anchor:interior,available:area,panel:panel)==interior)
    precondition(PencilQuickMenu.center(anchor:CGPoint(x:0,y:0),available:area,panel:panel)==CGPoint(x:146,y:100))
    precondition(PencilQuickMenu.center(anchor:CGPoint(x:1000,y:600),available:area,panel:panel)==CGPoint(x:854,y:500))
    precondition(PencilQuickMenu.center(anchor:nil,available:area,panel:panel)==CGPoint(x:500,y:300))
    precondition(PencilQuickMenu.center(anchor:CGPoint(x:CGFloat.nan,y:CGFloat.infinity),available:area,panel:panel)==CGPoint(x:500,y:300))
    precondition(PencilQuickMenu.center(anchor:interior,available:CGSize(width:90,height:60),panel:panel)==CGPoint(x:45,y:30))
    print("PASS: pencil-relative menu anchoring, edge clamping, compact windows and no-hover fallback")
}

do {
    let available=CGSize(width:1000,height:800)
    let origin=CGPoint(x:420,y:380)
    let placement=PencilPanelPlacement.hover(origin)
    let quick=CGSize(width:276,height:184)
    let brush=CGSize(width:490,height:620)
    let other=CGSize(width:320,height:510)
    precondition(placement.isContextual && !PencilPanelPlacement.toolbar.isContextual)
    precondition(placement.center(available:available,panel:quick)==origin)
    for shortcut in PencilShortcut.allCases {
        let next=placement.afterSelecting(shortcut)
        switch shortcut {
        case .brushes,.colors,.layers,.pages:
            precondition(next==placement)
            precondition(next.center(available:available,panel:shortcut == .brushes ? brush : other)==origin)
        default: precondition(next == .toolbar)
        }
    }
    let edge=PencilPanelPlacement.hover(CGPoint(x:995,y:5))
    precondition(edge.afterSelecting(.brushes).center(available:available,panel:brush)==CGPoint(x:747,y:318))
    let fallback=PencilPanelPlacement.hover(nil)
    precondition(fallback.afterSelecting(.colors).isContextual)
    precondition(fallback.afterSelecting(.colors).center(available:available,panel:other)==CGPoint(x:500,y:400))
    precondition(PencilPanelPlacement.toolbar.center(available:available,panel:other)==CGPoint(x:832,y:263))
    precondition(PencilPanelPlacement.toolbar.afterSelecting(.layers) == .toolbar)
    print("PASS: contextual shortcut panel handoff, common hover center, larger-panel edge clamping, fallback and toolbar placement")
}

do {
    let portrait=CGSize(width:768,height:900),landscape=CGSize(width:1100,height:650),compact=CGSize(width:300,height:240)
    for area in [portrait,landscape,compact] {
        let panel=CGSize(width:min(344,area.width-16),height:min(510,area.height-16))
        let left=PencilPanelPlacement.toolbarLeft.center(available:area,panel:panel)
        let right=PencilPanelPlacement.toolbar.center(available:area,panel:panel)
        precondition(left.x-panel.width/2 == 8 && left.y-panel.height/2 == 8)
        precondition(right.x+panel.width/2 == area.width-8 && right.y == left.y)
        precondition(!PencilPanelPlacement.toolbarLeft.isContextual)
        let hover=PencilPanelPlacement.hover(CGPoint(x:area.width/2,y:area.height/2))
        precondition(hover.afterSelecting(.pages).center(available:area,panel:panel)==CGPoint(x:area.width/2,y:area.height/2))
    }
    precondition(WorkspaceActionsSection.allCases.map(\.rawValue)==["Notebook","View","Knowledge"])
    precondition(Set(WorkspaceActionsSection.allCases.map(\.symbol)).count==3)
    print("PASS: distinct left and right toolbar anchors in portrait, landscape and compact windows; contextual Pencil placement unchanged; three distinct actions categories")
}

do {
    precondition(InterfaceLibrary.folderPath(" / Studies / Botany // ")=="Studies/Botany")
    precondition(Set(InterfaceLibrary.folderTree(["Studies/Botany","Studies/Astronomy","Projects"]))==Set(["Studies","Studies/Botany","Studies/Astronomy","Projects"]))
    precondition(InterfaceLibrary.contains(folder:"Studies",path:"Studies/Botany"))
    precondition(!InterfaceLibrary.contains(folder:"Studies",path:"Studies2"))
    precondition(InterfaceLibrary.recent(["a","b","c"],opened:"b")==["b","a","c"])
    print("PASS: nested folder normalization, ancestor filtering and recency ordering")
    var document=DomainDocument();document.pages=[DomainPage(),DomainPage(),DomainPage()];document.selectedPageID=document.pages[1].id
    let original=document;var history=try DomainHistory(document:document)
    try history.execute([.reorderPages(document.pages[0].id,document.pages[2].id)])
    precondition(history.document.pages.map(\.id)==[document.pages[1].id,document.pages[2].id,document.pages[0].id]);precondition(history.document.selectedPageID==original.selectedPageID)
    history.undo();precondition(history.document.pages==original.pages)
    print("PASS: drag page reorder preserves active page and undo restores order")
    var palette=NotebookPalette(name:"Ink");palette.add("ab00ff");palette.add("AB00FF");palette.add("invalid");palette.add("000000")
    precondition(palette.colors==["AB00FF","000000"]);let restored=try JSONDecoder().decode(NotebookPalette.self,from:JSONEncoder().encode(palette));precondition(restored==palette)
    print("PASS: palette validation, deduplication and persistence roundtrip")
}

do {
    let stroke=VectorInkStroke(samples:[VectorInkSample(x:10,y:20,radius:1,pressure:0.2),VectorInkSample(x:100,y:20,radius:3,pressure:0.9)],rgba:[0.1,0.2,0.3,0.7])
    var a=VectorInkArtwork(strokes:[stroke]);let data=try JSONEncoder().encode(a);let decoded=try VectorInkArtwork.decode(data);precondition(decoded==a)
    var quads=0;stroke.quads{p in quads+=1;precondition(p.count==4 && p.allSatisfy(\.finite))};precondition(quads==1)
    precondition(a.duplicated().strokes[0].id != stroke.id)
    var t=LassoTransform();t.scale=2;t.x=5;let s=stroke.transformed(t,around:LassoPoint(x:0,y:0));precondition(s.id==stroke.id && s.samples[0].x==25 && s.samples[1].radius==6)
    print("PASS: vector ink roundtrip, stable IDs, swept geometry, duplicate identities and scale-preserving transforms")
    a.erase(path:[LassoPoint(x:55,y:0),LassoPoint(x:55,y:40)],radius:4);precondition(a.strokes.count==2 && a.strokes[0].id==stroke.id && a.strokes[1].id != stroke.id);precondition(a.strokes[0].samples.last!.x<55 && a.strokes[1].samples[0].x>55)
    let erased=a;a.erase(path:[LassoPoint(x:500,y:500)],radius:5);precondition(a==erased)
    print("PASS: partial vector erasure splits stroke without changing unaffected strokes")
    var wholeErase=VectorInkArtwork(strokes:[stroke]);let wholeHits=wholeErase.erase(path:[LassoPoint(x:55,y:0),LassoPoint(x:55,y:40)],radius:4,whole:true)
    precondition(wholeHits==[stroke.id] && wholeErase.strokes.isEmpty)
    var missed=VectorInkArtwork(strokes:[stroke]);let none=missed.erase(path:[LassoPoint(x:500,y:500)],radius:5,whole:true);precondition(none.isEmpty && missed.strokes.count==1)
    print("PASS: whole-stroke erasure removes every touched stroke and nothing else")
    var doc=DomainDocument();let original=doc.pages[0].layers[0];var l=DomainLayer.vectorInk();l.payload=data;doc.pages[0].layers.append(l);var h=try DomainHistory(document:doc);var page=doc.pages[0];page.layers[1].payload=try JSONEncoder().encode(a);try h.execute([.replacePage(page)]);h.undo();precondition(h.document.pages[0].layers[1].payload==data && h.document.pages[0].layers[0]==original);h.redo();precondition(h.document.pages[0].layers[1].payload==page.layers[1].payload)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:root)};let package=DomainPackage(root:root);try package.save(doc);let loaded=try package.load();precondition(loaded==doc && loaded.pages[0].recognitionArtwork.layers.map(\.id)==[l.id])
    print("PASS: hybrid document package roundtrip, legacy raster unchanged, vector undo/redo and recognition filtering")
    let svg=String(decoding:try VectorInkSVG.data(doc.pages[0]),as:UTF8.self);precondition(svg.contains("210.00000mm") && svg.contains("stroke-\(stroke.id.uuidString)") && svg.contains(" A ") && !svg.contains("<image"))
    var masked=doc.pages[0];masked.layers[1].maskPNG=Data([1]);do{_ = try VectorInkSVG.data(masked);preconditionFailure("mask must not be ignored")}catch{}
    print("PASS: physical-size vector-only SVG output and rejection of unsupported masks")
}

do {
    for size in [CGSize(width:1194,height:834), CGSize(width:834,height:1194), CGSize(width:320,height:460), CGSize(width:12,height:15)] {
        for x in [CGFloat(0),size.width/2,size.width-1] {
            for y in [CGFloat(0),size.height/2,size.height-1] {
                let rect=HoverHelp.frame(target:CGRect(x:x,y:y,width:40,height:44),available:size)
                precondition(rect.minX >= 0 && rect.minY >= 0 && rect.maxX <= size.width && rect.maxY <= size.height)
            }
        }
    }
    let size=CGSize(width:834,height:1194)
    let upper=CGRect(x:20,y:10,width:40,height:44), lower=CGRect(x:790,y:1130,width:40,height:44)
    precondition(HoverHelp.frame(target:upper,available:size).minY > upper.maxY)
    precondition(HoverHelp.frame(target:lower,available:size).maxY < lower.minY)
    precondition(HoverHelp.frame(target:.zero,available:.zero) == .zero)
    print("PASS: hover description placement stays in bounds across display sizes and flips above bottom-edge controls")
    precondition(PencilShortcut.allCases.allSatisfy{!HoverHelp.detail($0.rawValue).isEmpty})
    precondition(WorkspaceActionsSection.allCases.allSatisfy{!HoverHelp.detail($0.rawValue).isEmpty})
    precondition(!HoverHelp.detail("Page PNG (300 DPI)").isEmpty && !HoverHelp.detail("Vector pen").isEmpty)
    print("PASS: all squeeze shortcuts and action categories have help text; dynamic export label is supported")
}

do {
    var stroke=VectorInkStroke(samples:[VectorInkSample(x:0,y:0,radius:1),VectorInkSample(x:8,y:10,radius:2),VectorInkSample(x:16,y:0,radius:3)],rgba:[0,0,0,1]);let old=stroke
    precondition(stroke.renderedSamples==stroke.samples);stroke.curveFit=true
    let curves=stroke.fittedCubics,rendered=stroke.renderedSamples
    precondition(curves.count==2 && curves[0].sample(0)==stroke.samples[0] && curves[0].sample(1)==stroke.samples[1] && rendered.count>3 && rendered.last==stroke.samples.last)
    var legacy=old;legacy.id=UUID();let roundtrip=try VectorInkArtwork.decode(JSONEncoder().encode(VectorInkArtwork(strokes:[stroke,legacy])))
    precondition(roundtrip.strokes[0]==stroke && roundtrip.strokes[1].curveFit==nil)
    print("PASS: bounded cubic interpolation, original pressure samples and legacy sweep preserved")
    var a=VectorInkArtwork(strokes:[stroke]);try a.restyle(indices:[0],widthScale:2,rgba:[0.2,0.3,0.4,0.5]);precondition(a.strokes[0].id==stroke.id && a.strokes[0].samples[1].radius==4 && a.strokes[0].rgba[3]==0.5)
    let before=a;do{try a.restyle(indices:[1],widthScale:2,rgba:nil);preconditionFailure()}catch{};precondition(a==before)
    print("PASS: nondestructive width and recolor edits with stable ID and atomic validation")
    let svg="<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 100\"><path d=\"M 10 10 l20 0 h10 v10 C 45 30 50 40 60 40 q10 5 15 0 z\" fill=\"#abc\" stroke=\"#123456\" stroke-width=\"2\"/></svg>"
    let imported=try NativeSVGArtwork.parse(Data(svg.utf8),pageWidth:100,pageHeight:100)
    let shape=imported.shapes[0];precondition(shape.commands.map(\.op)==["M","L","L","L","C","Q","Z"] && abs(shape.commands[0].values[0]-14)<0.0001 && abs(shape.strokeWidth-1.8)<0.0001)
    let decoded=try NativeSVGArtwork.decode(JSONEncoder().encode(imported));precondition(decoded==imported && imported.duplicated().shapes[0].id != shape.id)
    var t=LassoTransform();t.scale=2;t.x=3;let moved=try imported.transformed([0],t,around:LassoPoint(x:0,y:0));precondition(moved.shapes[0].id==shape.id && abs(moved.shapes[0].commands[0].values[0]-31)<0.0001)
    print("PASS: native SVG command parsing, relative coordinates, page fit, path identity, persistence and transforms")
    for invalid in ["<svg viewBox=\"0 0 1 1\"><image href=\"test\"/></svg>","<svg viewBox=\"0 0 1 1\"><path d=\"M0 0 A1 1 0 2 0 1 1\"/></svg>","<!DOCTYPE svg><svg viewBox=\"0 0 1 1\"><path d=\"M0 0 L1 1\"/></svg>","<svg viewBox=\"0 0 1 1\"><path d=\"M0 0 Z 3\"/></svg>","<svg viewBox=\"0 0 1 1\"><path d=\"M0 0 L1 1\" transform=\"scale(2 3)\"/></svg>"] {do{_ = try NativeSVGArtwork.parse(Data(invalid.utf8),pageWidth:100,pageHeight:100);preconditionFailure("Unsupported SVG accepted")}catch{}}
    print("PASS: unsupported SVG elements, invalid arc flags, entities, malformed commands and nonuniform transforms rejected")
    var doc=DomainDocument();var l=DomainLayer(name:"SVG",kind:.vector);l.payload=try JSONEncoder().encode(imported);doc.pages[0].layers.append(l);let output=String(decoding:try NativeSVGArtwork.pageSVG(doc.pages[0]),as:UTF8.self);precondition(output.contains(" C ") && output.contains(" Q ") && !output.contains("<image") && output.contains("210.00000mm"));var copy=l;copy.renewVectorIDs();let copied=try NativeSVGArtwork.decode(copy.payload!);precondition(copied.shapes[0].id != shape.id)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:root)};let package=DomainPackage(root:root);try package.save(doc);let loaded=try package.load();precondition(loaded==doc)
    print("PASS: imported paths SVG output, duplicate IDs and notebook package roundtrip")
}

do {
    var s=VectorInkStroke(samples:[VectorInkSample(x:0,y:0,radius:2),VectorInkSample(x:20,y:0,radius:2)],rgba:[0,0,0,1]);let raw=s.samples
    try s.editHandle(segment:0,second:false,point:LassoPoint(x:4,y:12));try s.editHandle(segment:0,second:true,point:LassoPoint(x:16,y:12))
    precondition(s.samples==raw && s.fittedCubics[0].sample(0.5).y==9 && s.renderedSamples.contains{$0.y>8})
    let a=VectorInkArtwork(strokes:[s]);let roundtrip=try VectorInkArtwork.decode(JSONEncoder().encode(a));precondition(roundtrip==a)
    var t=LassoTransform();t.scale=2;t.x=5;let moved=s.transformed(t,around:LassoPoint(x:0,y:0));precondition(moved.handles?[0]?.x1==13 && moved.handles?[0]?.y1==24)
    var erased=a;erased.erase(path:[LassoPoint(x:10,y:9)],radius:2);precondition(erased.strokes.allSatisfy{$0.handles==nil && $0.valid})
    print("PASS: editable cubic handles preserve original samples, survive persistence and transform, and reset on partial erasure")
    let far=VectorBounds([LassoPoint(x:500,y:500)]),near=VectorBounds([LassoPoint(x:4,y:8),LassoPoint(x:16,y:13)])!,index=VectorBoundsIndex([far,s.spatialBounds,nil]);precondition(index.candidates(near)==[1])
    print("PASS: conservative spatial bounds include edited curves and reject distant objects")
    let svg="<svg viewBox=\"0 0 100 100\"><g transform=\"translate(10 20) scale(2)\" fill=\"#abc\"><rect x=\"0\" y=\"0\" width=\"5\" height=\"6\"/><circle cx=\"8\" cy=\"8\" r=\"3\"/><path d=\"M0 0 C1 0 2 1 3 1 S5 2 6 1 Q7 2 8 1 T10 1 A3 3 0 0 1 13 4\"/></g></svg>"
    let a2=try NativeSVGArtwork.parse(Data(svg.utf8),pageWidth:100,pageHeight:100);precondition(a2.shapes.count==3 && a2.shapes[0].commands[0].values==[14,23] && a2.shapes[1].commands.count==6 && a2.shapes[2].commands.last?.op=="C")
    var shape=a2.shapes[2];let id=shape.id;try shape.editPoint(command:1,pair:0,point:LassoPoint(x:11,y:12));precondition(shape.id==id && shape.commands[1].values[0]==11)
    print("PASS: nested SVG groups, inherited fill, similarity transforms, basic geometry, smooth curves, arc conversion and path editing")
    let arcs=try SVGArc.cubics(from:LassoPoint(x:1,y:0),values:[1,1,0,0,1,0,1]);precondition(arcs.count==1 && abs(arcs[0].values[0]-1)<1e-8 && abs(arcs[0].values[1]-0.5522847498307936)<1e-8 && arcs[0].values.suffix(2)==[0,1])
    print("PASS: elliptical arc cubic approximation preserves endpoint and expected quarter-circle controls")
    var r=RecordedBrushStroke(id:UUID(),styleID:UUID(),seed:123,size:4,opacity:0.7,pressureGamma:1,inputScale:2,responsive:true,erasing:false,smudging:false,alphaLocked:false)
    let sample=RecordedBrushSample(x:1,y:2,pressure:0.5,altitude:1,azimuth:0,roll:0.2,time:10);r.append(sample);r.append(sample);precondition(r.samples.count==1)
    let round=try JSONDecoder().decode(RecordedBrushStroke.self,from:JSONEncoder().encode(r));precondition(round==r);r.transform(t,around:LassoPoint(x:0,y:0));precondition(r.id==round.id && r.samples[0].x==7 && r.size==8)
    print("PASS: confirmed textured sample recording, seed persistence, deduplication and transform")
}

do {
    let profile=VectorBrushProfile(name:"Solid vector",size:10,opacity:0.7,pressureGamma:1,response:1,pressureEnabled:true,curve:nil)
    precondition(abs(profile.radius(diameter:10,pressure:0.5,globalGamma:1)-2.5)<1e-6)
    var layer=DomainLayer.vectorInk();layer.vectorBrushProfile=profile
    let stroke=VectorInkStroke(samples:[VectorInkSample(x:10,y:10,radius:2,roll:0.5)],rgba:[0.2,0.4,0.6,1],brushProfile:profile)
    layer.payload=try JSONEncoder().encode(VectorInkArtwork(strokes:[stroke]));var page=DomainPage();page.layers=[layer]
    let encoded=try JSONEncoder().encode(page),decoded=try JSONDecoder().decode(DomainPage.self,from:encoded);precondition(decoded==page)
    let a=try VectorInkArtwork.decode(decoded.layers[0].payload);precondition(a.strokes[0].brushProfile==profile && a.strokes[0].samples[0].roll==0.5)
    print("PASS: vector brush profile pressure mapping, layer persistence and per-stroke profile and roll")
    let svg=try VectorInkSVG.data(page),imported=try NativeSVGArtwork.parse(svg,pageWidth:page.width,pageHeight:page.height);precondition(imported.shapes.count==1 && imported.shapes[0].commands.contains{$0.op=="C"} && imported.shapes[0].fill==[0.2,0.4,0.6,1])
    print("PASS: vector ink SVG outline can be reimported as editable vector paths at physical scale")
    var raster=DomainLayer(name:"Texture",kind:.raster);raster.brushDefinition=Data([1]);page.layers.append(raster)
    precondition(HybridCompositionPlan.eligible(page:page,selected:raster.id,enabled:true,transforming:false))
    precondition(!HybridCompositionPlan.eligible(page:page,selected:layer.id,enabled:true,transforming:false))
    precondition(!HybridCompositionPlan.eligible(page:page,selected:raster.id,enabled:false,transforming:false))
    precondition(!HybridCompositionPlan.eligible(page:page,selected:raster.id,enabled:true,transforming:true))
    page.layers[0].maskPNG=Data([2]);precondition(!HybridCompositionPlan.eligible(page:page,selected:raster.id,enabled:true,transforming:false))
    page.layers[0].maskPNG=nil;page.layers[0].blendMode="multiply";precondition(!HybridCompositionPlan.eligible(page:page,selected:raster.id,enabled:true,transforming:false))
    print("PASS: mixed Metal eligibility and fallback for active vectors, masks, blend modes and transformations")
}

do {
    let stroke=VectorInkStroke(samples:[VectorInkSample(x:10,y:10,radius:2)],rgba:[0,0,0,1]);var a=DomainLayer.vectorInk();a.payload=try JSONEncoder().encode(VectorInkArtwork(strokes:[stroke]));var b=DomainLayer.vectorInk();let stroke2=VectorInkStroke(samples:[VectorInkSample(x:20,y:20,radius:3)],rgba:[1,0,0,1]);b.payload=try JSONEncoder().encode(VectorInkArtwork(strokes:[stroke2]));let c=DomainLayer(name:"Image",kind:.image)
    let inner=UUID(),outer=UUID();var layers=[a,b,c];precondition(!LayerTree.group(&layers,ids:[a.id,c.id],id:UUID()));precondition(layers==[a,b,c]);precondition(LayerTree.group(&layers,ids:[a.id,b.id],id:inner));precondition(LayerTree.group(&layers,ids:[inner,c.id],id:outer));precondition(LayerTree.rows(layers).map(\.id)==[outer,c.id,inner,b.id,a.id]);precondition(LayerTree.rows(layers,collapsed:[inner]).map(\.id)==[outer,c.id,inner]);precondition(!LayerTree.move(&layers,from:a.id,to:c.id));print("PASS: nested groups preserve stacking, collapse rows and reject cross-parent moves and nonadjacent grouping")
    let original=layers;let solo=LayerTree.solo(layers,id:a.id);precondition(layers==original && LayerTree.isVisible(solo,a.id) && !LayerTree.isVisible(solo,b.id) && !LayerTree.isVisible(solo,c.id));LayerTree.edit(&layers,inner){$0.opacity=0.5;$0.transform=LayerTransform(x:4,y:8,scale:2,rotation:20)};precondition(!LayerTree.ungroup(&layers,id:inner));precondition(LayerTree.find(layers,a.id)==a);print("PASS: isolation is nondestructive, recursive edit and unsafe ungroup rejection")
    var d=DomainDocument();d.pages[0].layers=layers;try d.validate();var h=try DomainHistory(document:d);try h.execute([.removeLayer(d.pages[0].id,b.id)]);precondition(!LayerTree.contains(h.document.pages[0].layers,b.id));h.undo();precondition(h.document.pages[0].layers==layers);let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:root)};let package=DomainPackage(root:root);try package.save(d);let loaded=try package.load();precondition(loaded==d);print("PASS: nested child deletion, undo and notebook package roundtrip")
    let xml=String(decoding:try VectorInkSVG.data(d.pages[0]),as:UTF8.self);precondition(xml.contains(stroke.id.uuidString) && xml.contains(stroke2.id.uuidString) && xml.contains("opacity=\"0.50000\"") && xml.contains("rotate(20.00000)"));precondition(d.pages[0].recognitionArtwork.layers.first?.children.first?.children.count==2);print("PASS: nested vector SVG preserves group opacity and transform; recognition retains grouped handwriting")
    let result=try LayerTree.mergeDown(&layers,id:b.id);precondition(result==a.id);let ink=try VectorInkArtwork.decode(LayerTree.find(layers,a.id)?.payload);precondition(ink.strokes==[stroke,stroke2]);precondition(!LayerTree.contains(layers,b.id));print("PASS: vector merge retains original stroke IDs and order without rasterization")
    var invalidStack=[a,b];invalidStack[1].opacity=0.5;let before=invalidStack;do{_ = try LayerTree.mergeDown(&invalidStack,id:b.id);preconditionFailure("invalidStack merge accepted")}catch{};precondition(invalidStack==before);print("PASS: unsupported merge rejects without modifying artwork")
}

do {
    precondition(LayerBlend.allCases.count==17 && LayerBlend.resolve("Color Dodge")==LayerBlend.colorDodge && LayerBlend.resolve("soft_light")==LayerBlend.softLight && LayerBlend.resolve("invalid")==nil)
    precondition(LayerBlend.allCases.map(\.gpuIndex)==Array(0..<17).map{UInt32($0)})
    print("PASS: 17 named blend modes resolve legacy spelling and stable GPU mode indices")
    var base=DomainLayer.vectorInk();let stroke=VectorInkStroke(samples:[VectorInkSample(x:20,y:20,radius:4)],rgba:[0,0,0,1]);base.payload=try JSONEncoder().encode(VectorInkArtwork(strokes:[stroke]));var top=DomainLayer(name:"Paint",kind:.raster);top.brushDefinition=Data([1]);top.clippedToBelow=true;top.blendMode="multiply";var second=DomainLayer(name:"Second",kind:.image);second.clippedToBelow=true
    let stack=[base,top,second];precondition(LayerEffects.baseIndex(stack,at:1)==0 && LayerEffects.baseIndex(stack,at:2)==0 && LayerEffects.canClip(stack,id:top.id) && !LayerEffects.canClip(stack,id:base.id));precondition(LayerEffects.baseIndex([top],at:0)==nil)
    var group=DomainLayer(name:"Group",kind:.group);group.children=stack;precondition(LayerEffects.needsComposite([group]) && LayerEffects.canClip([group],id:second.id));group.visible=false;precondition(!LayerEffects.needsComposite([group]));var moved=stack;precondition(!LayerTree.group(&moved,ids:[top.id,second.id],id:UUID()) && moved==stack);precondition(LayerTree.group(&moved,ids:Set(stack.map(\.id)),id:UUID()))
    print("PASS: clipping chains resolve locally, missing bases remain empty, grouping preserves complete clipping chains")
    var p=DomainPage();p.layers=[base,top];precondition(HybridCompositionPlan.eligible(page:p,selected:top.id,enabled:true,transforming:false,allowEffects:true));precondition(!HybridCompositionPlan.eligible(page:p,selected:top.id,enabled:true,transforming:false));p.layers[0].visible=false;precondition(!HybridCompositionPlan.eligible(page:p,selected:top.id,enabled:true,transforming:false,allowEffects:true));p.layers[0].visible=true
    p.layers[0].vectorMask=VectorLayerMask();precondition(!HybridCompositionPlan.eligible(page:p,selected:top.id,enabled:true,transforming:false,allowEffects:true))
    print("PASS: opt-in GPU effects eligibility and fallback for masks, hidden clipping base, disabled effects")
    var mask=VectorLayerMask(shape:.ellipse,x:0.2,y:0.3,width:0.4,height:0.5);precondition(mask.valid);base.vectorMask=mask;p.layers=[base];let svg=String(decoding:try VectorInkSVG.data(p),as:UTF8.self);precondition(svg.contains("<clipPath") && svg.contains("<ellipse") && svg.contains("clip-path=\"url(#mask-\(base.id.uuidString))\"") && svg.contains(stroke.id.uuidString) && !svg.contains("<image"))
    var d=DomainDocument();d.pages=[p];try d.validate();let restored=try JSONDecoder().decode(DomainDocument.self,from:JSONEncoder().encode(d));precondition(restored==d);mask.width=0.9;d.pages[0].layers[0].vectorMask=mask;do{try d.validate();preconditionFailure("invalid vector mask accepted")}catch{}
    print("PASS: vector mask validation, persistence and native SVG clip-path export retain editable ink")
    p.layers=[base,top];d.pages=[p];let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:root)};let package=DomainPackage(root:root);try package.save(d);let loaded=try package.load();precondition(loaded==d)
    var h=try DomainHistory(document:d);let flat=LayerEffects.flattened(base,png:Data([4,5]));precondition(flat.id==base.id && flat.kind == .image && flat.vectorMask==nil && flat.payload==Data([4,5]) && base.kind == .vectorInk);p.layers[0]=flat;try h.execute([.replacePage(p)]);h.undo();precondition(h.document.pages[0].layers[0]==base);h.redo();precondition(h.document.pages[0].layers[0]==flat)
    print("PASS: effect package roundtrip and explicit flatten metadata preserve original through undo and redo")
    do{var q=p;q.layers=[base];q.layers[0].clippedToBelow=true;_ = try VectorInkSVG.data(q);preconditionFailure("unsupported alpha clipping silently exported")}catch{}
    print("PASS: unsupported SVG alpha clipping is rejected rather than silently omitting its appearance")
}

do {
    let ink = DomainLayer.vectorInk()
    var source = DomainLayer(name: "Source", kind: .group)
    source.children = [ink]
    let destination = DomainLayer(name: "Destination", kind: .group)
    let original = [source, destination]
    var layers = original
    precondition(LayerTree.moveBetweenGroups(&layers, id: ink.id, destination: .into(destination.id)))
    precondition(layers[0].children.isEmpty && layers[1].children == [ink])
    precondition(!LayerTree.moveBetweenGroups(&layers, id: ink.id, destination: .into(destination.id)))
    precondition(LayerTree.moveBetweenGroups(&layers, id: ink.id, destination: .outOf(destination.id)))
    precondition(layers.map(\.id) == [source.id, destination.id, ink.id])

    var document = DomainDocument()
    document.pages[0].layers = original
    var history = try DomainHistory(document: document)
    var updated = document.pages[0]
    updated.layers = layers
    try history.execute([.replacePage(updated)])
    history.undo()
    precondition(history.document.pages[0].layers == original)
    history.redo()
    precondition(history.document.pages[0].layers == layers)

    source.children = [destination]
    layers = [source, ink]
    let nested = layers
    precondition(!LayerTree.moveBetweenGroups(&layers, id: source.id, destination: .into(destination.id)))
    precondition(!LayerTree.moveBetweenGroups(&layers, id: destination.id, destination: .into(ink.id)))
    precondition(layers == nested)

    var clipped = DomainLayer.vectorInk()
    clipped.clippedToBelow = true
    source.children = [ink, clipped]
    layers = [source, destination]
    let clippingStack = layers
    precondition(LayerTree.moveBetweenGroups(&layers, id: clipped.id, destination: .into(destination.id)))
    precondition(layers[0].children.isEmpty && layers[1].children == [ink, clipped])
    precondition(LayerTree.moveBetweenGroups(&layers, id: ink.id, destination: .outOf(destination.id)))
    precondition(Array(layers.suffix(2)) == [ink, clipped])

    var dependentGroup = destination
    dependentGroup.clippedToBelow = true
    layers = [ink, dependentGroup]
    let before = layers
    precondition(!LayerTree.moveBetweenGroups(&layers, id: ink.id, destination: .into(dependentGroup.id)))
    precondition(layers == before)

    layers = clippingStack
    precondition(LayerTree.moveBetweenGroups(&layers, id: source.id, destination: .into(destination.id)))
    precondition(layers[0].children == [source])
    print("PASS: layer reparenting preserves IDs, rejects cycles and clipping changes, and supports undo and redo")
}

do {
    let points = [
        LassoPoint(x: 8, y: -2), LassoPoint(x: 12, y: -2),
        LassoPoint(x: 12, y: 2), LassoPoint(x: 8, y: 2)
    ]
    let lasso = LassoRegion(points)!
    let ink = VectorInkStroke(samples: [
        VectorInkSample(x: 0, y: 0, radius: 1),
        VectorInkSample(x: 20, y: 0, radius: 1)
    ], rgba: [0, 0, 0, 1])
    precondition(VectorInkArtwork(strokes: [ink]).selected(in: lasso) == [0])

    let curve = SVGShape(commands: [
        SVGCommand(op: "M", values: [0, 0]),
        SVGCommand(op: "C", values: [0, 20, 20, 20, 20, 0])
    ], fill: nil, stroke: [0, 0, 0, 1])
    let curveLasso = LassoRegion(points.map { LassoPoint(x: $0.x, y: $0.y + 15) })!
    precondition(NativeSVGArtwork(shapes: [curve]).selected(in: curveLasso) == [0])
    precondition(NativeSVGArtwork(shapes: [curve]).selected(in: lasso).isEmpty)

    let svg = ##"<svg width="25.4mm" height="1in" viewBox="0 0 10 10"><path d="M0 0 L10 0" stroke="#000"/></svg>"##
    let imported = try NativeSVGArtwork.parse(Data(svg.utf8), pageWidth: 144, pageHeight: 144)
    let shape = imported.shapes[0]
    precondition(abs(shape.commands[0].values[0] - 36) < 0.0001)
    precondition(abs(shape.commands[1].values[0] - 108) < 0.0001)
    print("PASS: crossing vector stroke, curved SVG selection and physical SVG scale")
}

do {
    var drawing = DomainLayer(name: "Drawing", kind: .raster)
    drawing.payload = Data([1])
    var group = DomainLayer(name: "Group", kind: .group)
    group.children = [drawing]
    var page = DomainPage()
    page.layers = [group]
    let pixelID = try page.applyPixelSelection(layerID: drawing.id, png: Data([2]))
    precondition(page.layers.map(\.id) == [group.id])
    precondition(page.layers[0].children.map(\.id) == [drawing.id, pixelID])
    precondition(page.layers[0].children[0].payload == drawing.payload && !page.layers[0].children[0].visible)
    precondition(page.layers[0].children[1].payload == Data([2]))
    print("PASS: grouped pixel selection keeps the drawing payload and local sibling order")

    let initial = WritingViewport(x: 0.25, y: 0.1)
    precondition(initial.advancing(at: 0.27, visibleWidth: 0.2, pageHeight: 100, spacing: 10) == initial)
    let advanced = initial.advancing(at: 0.34, visibleWidth: 0.2, pageHeight: 100, spacing: 10)
    precondition(advanced.x > initial.x && advanced.y == initial.y)
    let right = WritingViewport(x: 0.85, y: 0.1)
    let next = right.advancing(at: 0.94, visibleWidth: 0.2, pageHeight: 100, spacing: 10)
    precondition(next.x < right.x && abs(next.y - 0.2) < 0.0001)
    print("PASS: writing advance moves the window and wraps at the right margin")
}

do {
    var document = DomainDocument()
    var target = DomainPage()
    var layer = DomainLayer.vectorInk()
    let stroke = VectorInkStroke(samples: [VectorInkSample(x: 12, y: 18, radius: 1)], rgba: [0, 0, 0, 1])
    layer.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: [stroke]))
    target.layers = [layer]
    document.pages.append(target)
    let address = PageAddress(notebookID: document.id, pageID: target.id)
    let link = NotebookObjectLink(page: address, objectID: stroke.id, title: "Original ink")
    document.pages[0].objectLinks = [link]
    precondition(KnowledgeGraph([document]).backlinks(address).count == 1)
    precondition(document.indexEntries().contains { $0.matches("original ink") })
    let object = target.objects().first(where: { $0.id == stroke.id })
    precondition(object?.layerID == layer.id && object?.bounds?.maxX == 13)

    var history = try DomainHistory(document: document)
    try history.execute([.removeLayer(target.id, layer.id)])
    precondition(history.document.pages[1].objects().isEmpty)
    precondition(history.document.pages[0].objectLinks == [link])
    history.undo()
    precondition(history.document.pages[1].objects().contains { $0.id == stroke.id })
    var copy = history.document
    copy.assignImportedIdentity(UUID())
    precondition(copy.pages[0].objectLinks?.first?.page.notebookID == copy.id)
    precondition(copy.pages[0].objectLinks?.first?.objectID == stroke.id)
    print("PASS: object link identity, missing targets, undo, backlinks, search and imported notebook remapping")

    var master = ReusableAsset(name: "Master", layer: layer)
    var instance = try master.linkedInstance()
    instance.transform = LayerTransform(x: 36)
    let originalInstance = try VectorInkArtwork.decode(instance.payload)
    var masterInk = try VectorInkArtwork.decode(master.layer.payload)
    masterInk.strokes[0].samples[0].x = 42
    master.layer.payload = try JSONEncoder().encode(masterInk)
    try master.updateInstance(&instance)
    let updated = try VectorInkArtwork.decode(instance.payload)
    precondition(updated.strokes[0].id == originalInstance.strokes[0].id)
    precondition(updated.strokes[0].id != stroke.id && updated.strokes[0].samples[0].x == 42)
    precondition(instance.transform?.x == 36)
    target.layers = [instance]
    document.pages[1] = target
    let noChanges = try document.updatesForLinkedAssets([master])
    precondition(noChanges.isEmpty)
    instance.detachAsset()
    precondition(instance.assetID == nil && instance.assetObjectIDs == nil)
    precondition(instance.payload == target.layers[0].payload)
    print("PASS: linked assets retain local transforms, instance IDs, snapshots and independent copies")
}

do {
    let origin = LassoPoint(x: 10, y: 10)
    let input = [LassoPoint(x: 13, y: 16), LassoPoint(x: 23, y: 17)]
    let ruler = PrecisionTool.ruler.paths(for: input, origin: origin, angle: 0, spacing: 5, vanishingPoints: [])
    precondition(ruler == [[LassoPoint(x: 15, y: 10), LassoPoint(x: 25, y: 10)]])
    let symmetry = PrecisionTool.symmetry.paths(for: input, origin: origin, angle: 0, spacing: nil, vanishingPoints: [])
    precondition(symmetry[1] == [LassoPoint(x: 13, y: 4), LassoPoint(x: 23, y: 3)])
    let circle = PrecisionTool.compass.paths(for: [LassoPoint(x: 25, y: 10)], origin: origin, angle: 0,
                                             spacing: 5, vanishingPoints: [])
    precondition(circle[0].first == LassoPoint(x: 25, y: 10))
    let box = [LassoPoint(x: 0, y: 0), LassoPoint(x: 40, y: 0), LassoPoint(x: 40, y: 40),
               LassoPoint(x: 0, y: 40), LassoPoint(x: 0, y: 1)]
    precondition(PrecisionTool.quickShape.paths(for: box, origin: origin, angle: 0,
                                                 spacing: nil, vanishingPoints: [])[0].last == box[0])

    let stroke = VectorInkStroke(samples: [
        VectorInkSample(x: 20, y: 10, radius: 2, pressure: 0.4),
        VectorInkSample(x: 180, y: 30, radius: 4, pressure: 0.8)
    ], rgba: [0, 0, 0, 1])
    let left = SpreadPageFrame(x: 0, width: 100, height: 60).fragments(of: stroke)
    let right = SpreadPageFrame(x: 100, width: 100, height: 60).fragments(of: stroke)
    precondition(left.count == 1 && right.count == 1 && left[0].id != right[0].id)
    precondition(left[0].samples.last?.point == LassoPoint(x: 100, y: 20))
    precondition(right[0].samples.first?.point == LassoPoint(x: 0, y: 20))
    precondition(right[0].samples.first?.radius == 3 && left[0].samples.last?.pressure == right[0].samples.first?.pressure)
    var document = DomainDocument()
    document.pages.append(DomainPage())
    var pages = document.pages
    _ = try pages[0].appendGuidedInk(left, layerName: "Spread ink")
    _ = try pages[1].appendGuidedInk(right, layerName: "Spread ink")
    var history = try DomainHistory(document: document)
    try history.execute(pages.map { .replacePage($0) })
    precondition(history.document.pages == pages)
    history.undo()
    precondition(history.document.pages == document.pages)
    history.redo()
    precondition(history.document.pages == pages)
    print("PASS: physical precision tools, cross-gutter clipping, interpolated pressure and atomic two-page undo")
}

do {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    doc.coverImage = Data([1, 2, 3])
    try package.save(doc)
    doc.revision += 1
    doc.title = "Renamed"
    try package.save(doc)
    let covers = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cover-assets").path)
    precondition(covers.count == 1)
    let restored = try package.load()
    precondition(restored == doc)
    doc.revision += 1
    doc.coverImage = Data([4, 5, 6])
    try package.save(doc)
    let previous = try package.readRevision(1)
    precondition(previous.coverImage == Data([1, 2, 3]))
    let preset = PaperPreset(style: "Grid", spacing: 24)
    preset.applying(Data([7]), to: &doc.pages[0])
    precondition(doc.pages[0].paperStyle == "Grid" && doc.pages[0].guideSpacing == 24)
    precondition(doc.pages[0].paperBackground == Data([7]))
    print("PASS: versioned cover reuse, historical cover bytes and reusable paper")

    let header = Data([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
                       0, 0, 0, 40, 0, 0, 0, 30, 8, 6, 0, 0, 0, 0, 0, 0, 0])
    let expected = PagePixels(width: 40, height: 30)
    precondition(ProfessionalColor.matchesPNG(header, pixels: expected, depth: 8))
    precondition(!ProfessionalColor.matchesPNG(header, pixels: expected, depth: 16))
    precondition(!ProfessionalColor.matchesPNG(header, pixels: PagePixels(width: 30, height: 40), depth: 8))
    print("PASS: exported PNG dimensions and bit depth checked")
}

do {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("source")
    let target = root.appendingPathComponent("target")
    let backup = root.appendingPathComponent("backup")
    let archives = root.appendingPathComponent("archives")
    let brushes = root.appendingPathComponent("brushes")
    var document = DomainDocument()
    document.coverImage = Data([0, 1, 2])
    let layer = DomainLayer(name: "Template text", kind: .text)
    let asset = ReusableAsset(name: "Shared note", layer: layer)
    let linked = try asset.linkedInstance()
    document.pages[0].layers = [linked]
    let page = PageAddress(notebookID: document.id, pageID: document.pages[0].id)
    document.pages[0].objectLinks = [NotebookObjectLink(page: page, objectID: linked.id, title: linked.name)]
    let packageName = document.id.uuidString + ".grimoire"
    let original = DomainPackage(root: source.appendingPathComponent(packageName))
    try original.save(document)
    let paper = ReusableAsset(name: "Ruling", layer: layer, paperPreset: PaperPreset(style: "Ruled", spacing: 24))
    try AssetLibrary(notebooks: source).save([asset, paper])
    try PortableBackup.make(at: backup, notebooks: source, archives: archives, brushes: brushes)
    _ = try PortableBackup.restore(from: backup, notebooks: target, archives: archives, brushes: brushes)
    let restored = try DomainPackage(root: target.appendingPathComponent(packageName)).load()
    let restoredAssets = try AssetLibrary(notebooks: target).load()
    precondition(restored == document && restoredAssets == [asset, paper])

    let pointer = original.root.appendingPathComponent("manifest.json")
    let committed = try Data(contentsOf: pointer)
    document.revision = 1
    document.title = "Recoverable"
    try original.save(document)
    let expected = document
    document.revision = 2
    document.title = "Unrelated"
    try original.save(document)
    let revision = original.root.appendingPathComponent("revisions/2.json")
    let originalBytes = try Data(contentsOf: revision)
    var serialized = try JSONDecoder().decode(DomainPackage.IncrementalRevision.self, from: originalBytes)
    serialized.parentRevision = 25
    try JSONEncoder().encode(serialized).write(to: revision, options: .atomic)
    try committed.write(to: pointer, options: .atomic)
    let recovered = try original.resumeAfterInterruption()
    precondition(recovered.recovered && recovered.document == expected)
    print("PASS: portable cover, linked asset and object links round-trip, and recovery rejects an unrelated parent")
}

do {
    var document = DomainDocument()
    document.pages.append(DomainPage())
    let shared = VectorInkStroke(samples: [
        VectorInkSample(x: 10, y: 10, radius: 2),
        VectorInkSample(x: 190, y: 20, radius: 2)
    ], rgba: [0, 0, 0, 1])
    let left = SpreadPageFrame(x: 0, width: 100, height: 100).fragments(of: shared)
    let right = SpreadPageFrame(x: 100, width: 100, height: 100).fragments(of: shared)
    precondition(left.first?.spreadStrokeID == shared.id && right.first?.spreadStrokeID == shared.id)
    let unrelated = VectorInkStroke(samples: [VectorInkSample(x: 30, y: 40, radius: 1)], rgba: [0, 0, 0, 1])
    _ = try document.pages[0].appendGuidedInk(left + [unrelated], layerName: "Spread ink")
    _ = try document.pages[1].appendGuidedInk(right, layerName: "Spread ink")
    document.pages[1].layers[1].transform = LayerTransform(x: 10)
    precondition(document.pages[1].spreadStroke(at: LassoPoint(x: 45, y: 17.5), tolerance: 0.5) == shared.id)
    precondition(document.pages[0].spreadStroke(at: unrelated.samples[0].point, tolerance: 0) == nil)
    let independent = try VectorInkArtwork.decode(document.pages[0].layers[1].payload).duplicated()
    precondition(independent.strokes.allSatisfy { $0.spreadStrokeID == nil })
    var pages = document.pages
    try pages[0].removeSpreadStroke(shared.id)
    try pages[1].removeSpreadStroke(shared.id)
    let survivingLeft = try VectorInkArtwork.decode(pages[0].layers[1].payload)
    let survivingRight = try VectorInkArtwork.decode(pages[1].layers[1].payload)
    precondition(survivingLeft.strokes == [unrelated] && survivingRight.strokes.isEmpty)
    var history = try DomainHistory(document: document)
    try history.execute(pages.map { .replacePage($0) })
    history.undo()
    precondition(history.document.pages == document.pages)
    print("PASS: shared spread stroke hit testing, atomic erase, undo and identity isolation on copies")
}

do {
    let lower = DomainLayer.vectorInk()
    let upper = DomainLayer.vectorInk()
    var overlay = DomainLayer(name: "Clipped", kind: .image)
    overlay.clippedToBelow = true
    let original = [lower, upper, overlay]
    var layers = original
    do {
        _ = try LayerTree.mergeDown(&layers, id: upper.id)
        preconditionFailure("Merged a clipping base")
    } catch DomainError.invalid {}
    precondition(layers == original)
    print("PASS: vector merge preserves the alpha of existing clipping bases")
}

do {
    func gbr(width: Int, height: Int, coverage: [UInt8], channels: Int = 1) -> Data {
        var bytes = Data()
        func add(_ value: Int) { bytes += (0..<4).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
        add(29)
        add(2)
        add(width)
        add(height)
        add(channels)
        bytes += [71, 73, 77, 80]
        add(10)
        bytes.append(0)
        bytes += coverage
        return bytes
    }

    let first = gbr(width: 2, height: 3, coverage: [8, 16, 32, 64, 128, 255])
    let second = gbr(width: 2, height: 2, coverage: [255, 128, 64, 32])
    let standalone = try KritaImageTip.decode(first, filename: "test.GBR")
    precondition(standalone.selection == .single && standalone.frames.count == 1)
    precondition(standalone.frames[0].width == 2 && standalone.frames[0].height == 3)
    precondition(standalone.frames[0].side == 3)
    precondition(standalone.frames[0].squareCoverage == [8, 16, 0, 32, 64, 0, 128, 255, 0])

    let header = Data("test pipe\r\n2 ncells:2 dim:1 rank0:2 sel0:random\r\n".utf8)
    let pipe = try KritaImageTip.decode(header + first + second, filename: "test.gih")
    precondition(pipe.selection == .random && pipe.frames.count == 2)
    precondition(pipe.frames[0] == standalone.frames[0] && pipe.frames[1].coverage == [255, 128, 64, 32])

    let olderHeader = Data("test pipe\n2 ncells:2 dim:1 rank0:2 selection:incremental\n".utf8)
    let incremental = try KritaImageTip.decode(olderHeader + first + second, filename: "test.gih")
    precondition(incremental.selection == .incremental)

    let complexHeader = Data("test pipe\n2 ncells:2 dim:2 rank0:2 sel0:random\n".utf8)
    let complex = try KritaImageTip.decode(complexHeader + first + second, filename: "test.gih")
    precondition(complex.selection == .unsupported && complex.frames.count == 2)

    let complete: Data = header + first + second
    let oversized: Data = gbr(width: 4096, height: 1, coverage: [255])
    let malformedPipes: [Data] = [
        Data("test pipe\n65 sel0:random\n".utf8),
        header + first,
        Data(complete.dropLast()),
        complete + Data([0]),
        header + oversized + second,
    ]
    for invalid in malformedPipes {
        do {
            _ = try KritaImageTip.decode(invalid, filename: "test.gih")
            preconditionFailure("Malformed brush pipe was accepted")
        } catch is KritaImportError {}
    }
    do {
        _ = try KritaImageTip.decode(gbr(width: 1, height: 1, coverage: [0, 0, 0, 255], channels: 4), filename: "test.gbr")
        preconditionFailure("Color brush should report unsupported")
    } catch KritaImportError.unsupported(_) {}
    print("PASS Krita grayscale GBR and multi-frame GIH masks, square padding, selection metadata and validation")
}

do {
    let preset = try KritaPreset.parse("""
    <Preset name="Tilt eraser" paintopid="colorsmudge">
        <param name="brush_definition"><![CDATA[<Brush type="auto_brush"><MaskGenerator type="rect" id="soft" diameter="20" softness_curve="0,1;0.5,0.25;1,0;"/></Brush>]]></param>
        <param name="SizeUseCurve">true</param>
        <param name="SizeSensor"><![CDATA[<params id="sensorslist"><ChildSensor id="pressure"><curve>0,0.2;1,1;</curve></ChildSensor><ChildSensor id="declination"><curve>0,1;1,0.1;</curve></ChildSensor></params>]]></param>
        <param name="RotationUseCurve">true</param>
        <param name="RotationSensor"><![CDATA[<params id="drawingangle" angleOffset="90"/>]]></param>
        <param name="Texture/Pattern/Enabled">true</param>
        <param name="Texture/Pattern/PatternFileName">Example Grain.png</param>
        <param name="CompositeOp">erase</param>
    </Preset>
    """)
    precondition(preset.isColorSmudge && preset.isEraser && preset.isAuto)
    precondition(preset.patternFilename == "Example Grain.png")
    precondition(preset.pressureCurve("Size")?.first?.y == 0.2)
    precondition(preset.declinationCurve("Size")?.first?.y == 1)
    precondition(preset.rotationSensors == ["drawingangle"] && abs(preset.rotationDrawingAngleOffset - .pi / 2) < 0.0001)
    precondition(abs(preset.maskValue(x: 0.5, y: 0.5, edge: 0.01) - 0.25) < 0.0001)
    print("PASS: Krita uppercase presets, rectangular soft tips, pressure and tilt curves, grain, and tool metadata")
}

do {
    precondition(WorkspaceToolMode.restored(nil, writingZoom: false) == .draw)
    precondition(WorkspaceToolMode.restored("unrecognized", writingZoom: false) == .draw)
    precondition(WorkspaceToolMode.restored("Write", writingZoom: false) == .write)
    precondition(WorkspaceToolMode.restored("Draw", writingZoom: true) == .write)
    let vector = DomainLayer.vectorInk()
    let handwriting = DomainLayer(name: "Handwriting", kind: .ink)
    let paint = DomainLayer(name: "Painting", kind: .raster)
    var linked = DomainLayer.vectorInk()
    linked.assetID = UUID()
    var group = DomainLayer(name: "Hidden group", kind: .group)
    group.visible = false
    let hidden = DomainLayer.vectorInk()
    group.children = [hidden]
    let layers = [vector, handwriting, linked, group, paint]
    precondition(WorkspaceToolMode.writingLayer(in: layers, preferred: vector.id) == vector.id)
    precondition(WorkspaceToolMode.writingLayer(in: layers, preferred: paint.id) == handwriting.id)
    precondition(WorkspaceToolMode.writingLayer(in: layers, preferred: hidden.id) == handwriting.id)
    precondition(WorkspaceToolMode.writingLayer(in: layers, preferred: linked.id) == handwriting.id)
    precondition(WorkspaceToolMode.writingLayer(in: [paint, linked, group], preferred: nil) == nil)
    print("PASS: Workspace tool mode restores legacy writing zoom and resolves visible, editable writing layers")
}

do {
    let vector = DomainLayer.vectorInk()
    var drawing = DomainLayer(name: "Drawing", kind: .raster)
    drawing.brushDefinition = Data("draw brush".utf8)
    drawing.payload = Data("draw artwork".utf8)
    var document = DomainDocument()
    document.pages[0].layers = [vector, drawing]
    var page = document.pages[0]
    let brush = Data("writing brush".utf8)
    let id = page.applyWritingBrush(brush, size: 3, color: nil, preferred: drawing.id)
    precondition(page.layers.dropLast().elementsEqual([vector, drawing]))
    precondition(WorkspaceToolMode.writingLayer(in: page.layers, preferred: nil) == id)
    precondition(WorkspaceToolMode.writingLayer(in: page.layers, preferred: id, tool: .pen) == vector.id)
    precondition(LayerTree.find(page.layers, id)?.brushDefinition == brush)

    let artwork = Data("recorded strokes".utf8)
    LayerTree.edit(&page.layers, id) { $0.payload = artwork }
    let secondBrush = Data("new writing brush".utf8)
    let reused = page.applyWritingBrush(secondBrush, size: 4, color: nil, preferred: vector.id)
    precondition(reused == id && page.layers.count == 3)
    precondition(LayerTree.find(page.layers, id)?.payload == artwork)
    precondition(LayerTree.find(page.layers, id)?.brushSize == 4)
    var linked = page.layers.last!
    linked.assetID = UUID()
    precondition(WorkspaceToolMode.writingLayer(in: [drawing, linked], preferred: nil, tool: .brush) == nil)

    var history = try DomainHistory(document: document)
    try history.execute([.replacePage(page)])
    history.undo()
    precondition(history.document.pages[0].layers == [vector, drawing])
    history.redo()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    try package.save(history.document)
    let loaded = try package.load()
    precondition(loaded.pages[0] == page)
    precondition(loaded.pages[0].recognitionArtwork.layers.contains(where: { $0.id == id }))
    var pixels = page
    let copy = try pixels.applyPixelSelection(layerID: id, png: Data([1]))
    precondition(LayerTree.find(pixels.layers, copy)?.writingBrushLayer == nil)
    precondition(LayerTree.find(pixels.layers, id)?.isWritingBrushLayer == true)
    print("PASS: Textured handwriting layer targeting, brush changes, undo, package reopen and recognition")
}

do {
    let brushID = UUID()
    let notes = WritingPreset(name: "Fine notes", width: 1.5, opacity: 0.9, color: [0, 0, 0])
    let graphite = WritingPreset(name: "Graphite", brushID: brushID, width: 4, opacity: 0.6, color: [0.2, 0.2, 0.2])
    let bad = WritingPreset(name: "Invalid", width: 3, opacity: 1, color: [0])
    let raw = try JSONEncoder().encode(WritingPresetCollection(presets: [graphite, bad, notes]))
    precondition(WritingPresetCollection.read(raw).presets == [graphite, notes])
    precondition(WritingPresetCollection.read(Data()).presets.isEmpty)

    let suite = "grimoire.preset-test." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    prefs.set(raw, forKey: "grimoire.writing.presets")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {
        prefs.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }
    let brushes = root.appendingPathComponent("Brushes")
    let brushName = brushID.uuidString + ".grimoirebrush"
    try FileManager.default.createDirectory(at: brushes, withIntermediateDirectories: true)
    try Data([1, 2]).write(to: brushes.appendingPathComponent(brushName))
    let backup = root.appendingPathComponent("Backup")
    try PortableBackup.make(at: backup, notebooks: root.appendingPathComponent("Notebooks"),
                            archives: root.appendingPathComponent("Archives"), brushes: brushes,
                            preferences: prefs)
    prefs.removeObject(forKey: "grimoire.writing.presets")
    let restored = root.appendingPathComponent("RestoredBrushes")
    let report = try PortableBackup.restore(from: backup, notebooks: root.appendingPathComponent("RestoredNotebooks"),
                                             archives: root.appendingPathComponent("RestoredArchives"),
                                             brushes: restored, preferences: prefs)
    precondition(report.contains("0 failed"))
    precondition(prefs.data(forKey: "grimoire.writing.presets") == raw)
    let restoredBrush = try Data(contentsOf: restored.appendingPathComponent(brushName))
    precondition(restoredBrush == Data([1, 2]))

    var source = DomainPage()
    source.paperBackground = Data([3, 4])
    source.paperStyle = "Grid"
    var fresh = DomainPage().inheritPaper(from: source)
    PaperPreset(style: "Ruled", spacing: 22).applying(nil, to: &fresh)
    precondition(fresh.id != source.id && fresh.paperBackground == nil && fresh.paperStyle == "Ruled")
    precondition(fresh.paperSpacing == 22 && source.paperBackground != nil && !fresh.hasBookmark)
    print("PASS: Writing preset storage, portable brush references and independent template paper")
}

do {
    var base = DomainLayer(name: "Base", kind: .group)
    base.children = [.vectorInk()]
    base.vectorMask = VectorLayerMask()
    var active = DomainLayer(name: "Textured ink", kind: .raster)
    active.brushDefinition = Data([1])
    active.clippedToBelow = true
    var page = DomainPage()
    page.layers = [base, active]
    func supports(_ page: DomainPage, enabled: Bool = true, transforming: Bool = false) -> Bool {
        HybridCompositionPlan.supportsLiveMasks(page: page, selected: active.id, enabled: enabled,
                                                transforming: transforming)
    }
    precondition(supports(page))
    precondition(!supports(page, enabled: false) && !supports(page, transforming: true))
    page.layers[0].opacity = 0
    precondition(!supports(page))
    page.layers[0].opacity = 1
    page.layers[1].vectorMask = VectorLayerMask()
    precondition(supports(page))
    page.layers[1].transform = LayerTransform(x: 12)
    precondition(!supports(page))
    page.layers[1].transform = nil
    page.layers[1].blendMode = "multiply"
    precondition(!supports(page))
    page.layers[1].blendMode = nil
    page.paperStyle = "Ruled"
    precondition(!supports(page))
    page.paperStyle = "Blank"
    page.layers = [base]
    page.layers[0].children.append(active)
    precondition(!supports(page))
    print("PASS: Opt-in live masks support static masked groups, and fall back for unsupported stacks")
}

func notebookRecoveryTests() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let notebooks = root.appendingPathComponent("notebooks")
    let backup = root.appendingPathComponent("backup")
    let brushes = root.appendingPathComponent("brushes")
    var doc = DomainDocument()
    doc.title = "Recovery study"
    doc.pages[0].layers[0].payload = Data([12, 34, 56])
    doc.pages[0].links = [PageAddress(notebookID: doc.id, pageID: doc.pages[0].id)]
    let live = DomainPackage(root: notebooks.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    try live.save(doc)
    try PortableBackup.make(at: backup, notebooks: notebooks, archives: brushes, brushes: brushes)
    let trash = NotebookTrash(notebooks: notebooks)
    try trash.moveToTrash(doc.id)
    let titles = try trash.titles()
    precondition(titles[doc.id] == doc.title && !fm.fileExists(atPath: live.root.path))
    let skipped = try PortableBackup.restore(from: backup, notebooks: notebooks, archives: brushes, brushes: brushes)
    precondition(skipped.contains("1 existing items skipped"))
    try trash.restore(doc.id)
    let original = try live.load()
    precondition(original == doc)
    let copied = try PortableBackup.restore(from: backup, notebooks: notebooks, archives: brushes, brushes: brushes, conflict: .copy)
    precondition(copied.contains("0 failed"))
    let files = try fm.contentsOfDirectory(at: notebooks, includingPropertiesForKeys: nil)
    let copies = files.filter { $0.pathExtension == "grimoire" && $0.lastPathComponent != live.root.lastPathComponent }
    precondition(copies.count == 1)
    let copy = try DomainPackage(root: copies[0]).load()
    precondition(copy.id != doc.id && copy.pages[0].layers == doc.pages[0].layers)
    precondition(copy.pages[0].links?.first?.notebookID == copy.id)
    let afterRestore = try live.load()
    precondition(afterRestore == doc)
    print("PASS: Recently Deleted round trip and non-destructive notebook backup conflicts")
}
try notebookRecoveryTests()

do {
    let alpha: [UInt8] = [0, 18, 255, 0, 0, 255, 255, 0, 255, 0, 0, 0]
    let rgba = alpha.flatMap { value -> [UInt8] in [0, 0, 0, value] }
    let exact = ReferenceFill.mask(rgba: rgba, width: 4, height: 3, x: 0, y: 0, tolerance: 0)
    precondition(exact == [255,0,0,0,255,0,0,0,0,0,0,0])
    let tolerant = ReferenceFill.mask(rgba: rgba, width: 4, height: 3, x: 0, y: 0, tolerance: 18)
    precondition(tolerant == [255,255,0,0,255,0,0,0,0,0,0,0])
    precondition(ReferenceFill.mask(rgba: rgba, width: 4, height: 3, x: 2, y: 1, tolerance: 255) == Array(repeating: 255, count: 12))
    precondition(ReferenceFill.mask(rgba: rgba, width: 4, height: 3, x: 4, y: 0, tolerance: 0) == nil)
    print("PASS: Reference fill respects threshold, alpha boundaries, connectivity and seed bounds")
    precondition(BrushCompatibility.grainContrast(base: 1, pressure: 0.2, lightTouch: 0) == 1)
    precondition(BrushCompatibility.grainContrast(base: 1, pressure: 1, lightTouch: 1) == 1)
    precondition(BrushCompatibility.grainContrast(base: 1, pressure: 0, lightTouch: 1) == 4)
    print("PASS: Light-touch grain contrast preserves default and full-pressure response")
}

do {
    var page = DomainPage()
    var ruling = CalligraphyRuling()
    ruling.nibWidth = 4
    ruling.visible = false
    page.ruling = ruling
    precondition(ruling.valid && ruling.linePitch == 48)
    let next = DomainPage().inheritPaper(from: page)
    let reopened = try JSONDecoder().decode(DomainPage.self, from: JSONEncoder().encode(next))
    precondition(reopened.ruling == ruling)
    precondition(DomainPage().inheritPaper(from: DomainPage()).ruling == nil)
    ruling.slant = 75
    precondition(!ruling.valid)
    print("PASS: Calligraphy ruling preserves nib proportions, visibility and page inheritance")
}

do {
    func fit(_ y: Double, _ tap: Double) -> Double? {
        PageWidthFit.placement(pageWidth: 600, pageHeight: 900, width: 1200, height: 800, pageY: y, screenY: tap)?.centerY
    }
    precondition(fit(450, 500) == 500)
    precondition(fit(0, 200) == 900)
    precondition(fit(900, 100) == -100)
    let landscape = PageWidthFit.placement(pageWidth: 1200, pageHeight: 600, width: 600, height: 800, pageY: 50, screenY: 20)
    precondition(landscape?.scale == 0.5 && landscape?.centerY == 400)
    precondition(PageWidthFit.placement(pageWidth: 0, pageHeight: 1, width: 1, height: 1, pageY: 0, screenY: 0) == nil)
    print("PASS: Double-tap page width fits and anchors without overscrolling")
}

func manuscriptWorkflowTest() throws {
    let legacy = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(DomainDocument()))
    precondition(legacy.sections == nil && legacy.defaultSetup == nil)
    var doc = legacy
    let original = doc.pages[0].id
    let practice = NotebookSection(name: "Practice"), finished = NotebookSection(name: "Finished pieces")
    doc.sections = [practice, finished]
    var first = doc.pages[0]
    first.sectionID = practice.id
    first.paperStyle = "Ruled"
    first.paperBackground = Data([12, 34])
    first.ruling = CalligraphyRuling()
    first.bookmarked = true
    first.layers = [.vectorInk()]
    let setup = ManuscriptSetup(name: "Body hand", page: first, pen: first.layers[0], color: [0,0,0,1])
    doc.setups = [setup]
    doc.defaultSetupID = setup.id
    first.paperStyle = "Decorative"
    var second = DomainPage()
    second.layers = []
    second.sectionID = practice.id
    second.links = [PageAddress(notebookID: doc.id, pageID: original)]
    let nibID = doc.defaultSetup!.apply(to: &second)
    precondition(nibID != first.layers[0].id && second.paperStyle == "Ruled" && second.ruling == first.ruling)
    precondition(second.paperBackground == first.paperBackground && second.layers.count == 1)
    doc.pages = [first, second]
    var history = try DomainHistory(document: doc)
    first.sectionID = finished.id
    try history.execute([.replacePage(first)])
    history.undo()
    precondition(history.document.pages[0].sectionID == practice.id)
    history.redo()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let notebooks = folder.appendingPathComponent("notebooks")
    let package = DomainPackage(root: notebooks.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    try package.save(history.document)
    var reopened = try package.load()
    precondition(reopened == history.document && reopened.pages[0].hasBookmark)
    let backup = folder.appendingPathComponent("portable")
    let resources = folder.appendingPathComponent("resources")
    let destination = folder.appendingPathComponent("restored")
    try PortableBackup.make(at: backup, notebooks: notebooks, archives: resources, brushes: resources)
    _ = try PortableBackup.restore(from: backup, notebooks: destination, archives: resources, brushes: resources)
    let restored = try DomainPackage(root: destination.appendingPathComponent(package.root.lastPathComponent)).load()
    precondition(restored == reopened)
    print("PASS: Portable backup restores manuscript setup, default, section membership and page links")
    reopened.removeSection(finished.id)
    precondition(reopened.pages[0].sectionID == nil && reopened.pages[0].id == original)
    precondition(reopened.pages[1].links?.first?.pageID == original)
    try reopened.validate()
    print("PASS: Manuscript setups, legacy defaults, section moves, undo, archive reopen and stable links")
}
try manuscriptWorkflowTest()

func practiceHandTest() throws {
    let original = CalligraphyRuling(visible: false, nibWidth: 7, xHeight: 8, gap: 5,
                                     slant: 17, margin: 40, opacity: 0.65)
    for hand in PracticeHand.allCases {
        let ruling = hand.applying(to: original)
        precondition(ruling.valid && ruling.xHeight != original.xHeight && ruling.slant == 0)
        precondition(ruling.visible == original.visible && ruling.nibWidth == original.nibWidth)
        precondition(ruling.gap == original.gap && ruling.margin == original.margin && ruling.opacity == original.opacity)
        precondition(PracticeHand.allCases.filter { $0.applying(to: ruling) == ruling } == [hand])
        let persisted = try JSONDecoder().decode(CalligraphyRuling.self, from: JSONEncoder().encode(ruling))
        precondition(persisted == ruling)
    }
    print("PASS: Medieval practice proportions preserve page preferences and round trip as editable ruling")
}
try practiceHandTest()

func colorHexTest() {
    for value in 0...255 {
        let double = Double(value) / 255
        precondition(ColorHex.channel(double) == value)
        // Float precision, as when a color passes through UIColor on 32-bit paths.
        precondition(ColorHex.channel(Double(Float(double))) == value)
        precondition(ColorHex.channel(double - 0.0001) == value && ColorHex.channel(double + 0.0001) == value)
    }
    precondition(ColorHex.string(red: Double(0xB9) / 255, green: Double(0x3D) / 255, blue: Double(0x42) / 255) == "B93D42")
    precondition(ColorHex.string(red: -0.5, green: 1.5, blue: .nan) == "00FF00")
    var hex = "B93D42"
    for _ in 0..<20 {
        let value = UInt32(hex, radix: 16)!
        hex = ColorHex.string(red: Double(value >> 16 & 255) / 255 - 1e-7,
                              green: Double(value >> 8 & 255) / 255 - 1e-7,
                              blue: Double(value & 255) / 255 - 1e-7)
    }
    precondition(hex == "B93D42")
    print("PASS: ink hex rounding, clamping and repeated save without drift")
}
colorHexTest()

func toolResumeTest() {
    let ink = ToolResume.encodeInk(red: Double(0xB9) / 255, green: Double(0x3D) / 255, blue: Double(0x42) / 255)
    guard let decoded = ToolResume.decodeInk(ink) else { preconditionFailure("ink did not decode") }
    precondition(ColorHex.string(red: decoded.red, green: decoded.green, blue: decoded.blue) == "B93D42")
    let p3 = ToolResume.decodeInk(ToolResume.encodeInk(red: 1.0930, green: -0.2267, blue: -0.1501))
    precondition(p3 != nil && abs(p3!.red - 1.093) < 1e-6 && abs(p3!.green + 0.2267) < 1e-6)
    for bad in ["", "1,2", "a,b,c", "0.1,0.2,nan", "0.1,0.2,inf", "9,0,0", "0.1,0.2,0.3,0.4", "0.1,,0.3"] {
        precondition(ToolResume.decodeInk(bad) == nil, "accepted \(bad)")
    }
    precondition(ToolResume.tool(eraser: true, smudge: false) == .eraser)
    precondition(ToolResume.tool(eraser: true, smudge: true) == .smudge)
    precondition(ToolResume.tool(eraser: false, smudge: false) == .pen)
    precondition(ToolResume.decodeTool("eraser") == .eraser && ToolResume.decodeTool("unknown") == .pen && ToolResume.decodeTool("") == .pen)
    print("PASS: ink and tool resume encoding, extended-range colors, malformed values and default tool")
}
toolResumeTest()

func passageMemoryTest() {
    let book = UUID(), other = UUID(), page = UUID(), removed = UUID()
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let passage = StoredPassage(pageID: page, x: 210.5, y: 388, scale: 2.4, angle: 0.3, updated: now)
    var store = PassageMemory.remember(passage, for: book, in: [:])
    let decoded = PassageMemory.decode(PassageMemory.encode(store))
    precondition(decoded == store)
    precondition(PassageMemory.passage(for: book, currentPage: page, pages: [page], in: decoded) == passage)
    // Fallbacks: another page is current, or the page was removed, or the notebook is unknown.
    precondition(PassageMemory.passage(for: book, currentPage: UUID(), pages: [page], in: decoded) == nil)
    precondition(PassageMemory.passage(for: book, currentPage: page, pages: [removed], in: decoded) == nil)
    precondition(PassageMemory.passage(for: other, currentPage: page, pages: [page], in: decoded) == nil)
    // Independent notebooks.
    let second = StoredPassage(pageID: page, x: 1, y: 2, scale: 1, angle: 0, updated: now.addingTimeInterval(5))
    store = PassageMemory.remember(second, for: other, in: store)
    precondition(store[book] == passage && store[other] == second)
    // Clearing a fitted notebook, and rejecting invalid values.
    precondition(PassageMemory.remember(nil, for: book, in: store)[book] == nil)
    for bad in [StoredPassage(pageID: page, x: .nan, y: 0, scale: 1, angle: 0, updated: now),
                StoredPassage(pageID: page, x: 0, y: 0, scale: 0, angle: 0, updated: now),
                StoredPassage(pageID: page, x: 0, y: 0, scale: 1, angle: .infinity, updated: now)] {
        precondition(!bad.isValid && PassageMemory.remember(bad, for: book, in: [:]).isEmpty)
    }
    // Damaged stores degrade to empty or drop only bad entries.
    precondition(PassageMemory.decode(Data("not json".utf8)).isEmpty && PassageMemory.decode(Data()).isEmpty)
    let mixed = Data("""
    {"\(book)":{"pageID":"\(page)","x":1,"y":2,"scale":1.5,"angle":0,"updated":0},
     "not-a-uuid":{"pageID":"\(page)","x":1,"y":2,"scale":1.5,"angle":0,"updated":0},
     "\(other)":{"pageID":"\(page)","x":1,"y":2,"scale":-3,"angle":0,"updated":0}}
    """.utf8)
    precondition(Array(PassageMemory.decode(mixed).keys) == [book])
    // Pruning keeps the most recent notebooks.
    var many: [UUID: StoredPassage] = [:]
    var newest = UUID()
    for index in 0...(PassageMemory.limit + 5) {
        newest = UUID()
        many = PassageMemory.remember(StoredPassage(pageID: page, x: 0, y: 0, scale: 1, angle: 0,
                                                    updated: now.addingTimeInterval(Double(index))), for: newest, in: many)
    }
    precondition(many.count == PassageMemory.limit && many[newest] != nil)
    print("PASS: passage memory round trip, independent notebooks, removed-page fallback, invalid values and pruning")
}
passageMemoryTest()

func notebookCopyTest() throws {
    // Copy names: one suffix, numbered past names already in the Library, case-insensitive.
    precondition(NotebookNaming.copyTitle("Botany", existing: ["Botany"]) == "Botany copy")
    precondition(NotebookNaming.copyTitle("Botany", existing: ["Botany", "botany COPY"]) == "Botany copy 2")
    precondition(NotebookNaming.copyTitle("Botany copy 2", existing: ["Botany copy", "Botany copy 2", "Botany copy 3"]) == "Botany copy 4")
    precondition(NotebookNaming.copyTitle("Botany copy", existing: ["Botany copy"]) == "Botany copy 2")
    precondition(NotebookNaming.copyTitle("Model T copy edition", existing: []) == "Model T copy edition copy")
    precondition(NotebookNaming.copyTitle("   ", existing: []) == "Untitled notebook copy")
    precondition(NotebookNaming.copyTitle(String(repeating: "x", count: 400), existing: []).count <= NotebookNaming.maximumLength)
    // Rename: trimmed, capped, blank or unchanged names change nothing.
    precondition(NotebookNaming.rename("  Herbarium  ", current: "Botany") == "Herbarium")
    precondition(NotebookNaming.rename(" \n ", current: "Botany") == nil && NotebookNaming.rename("Botany", current: "Botany") == nil)
    precondition(NotebookNaming.rename(String(repeating: "y", count: 300), current: "")?.count == NotebookNaming.maximumLength)

    // An independent copy: new identity, own internal links, outside links kept, fresh revisions.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let outside = PageAddress(notebookID: UUID(), pageID: UUID())
    var source = DomainDocument(); source.title = "Botany"
    source.pages[0].layers = [.vectorInk()]
    var history = try DomainHistory(document: source)
    try history.execute([.renameDocument("Botany")])
    var edited = history.document
    edited.pages[0].links = [PageAddress(notebookID: edited.id, pageID: edited.pages[0].id), outside]
    try history.execute([.replacePage(edited.pages[0])])
    source = history.document
    let sourcePackage = DomainPackage(root: root.appendingPathComponent(source.id.uuidString + ".grimoire"))
    try sourcePackage.save(source)

    let copy = try sourcePackage.load().independentCopy(title: "Botany copy")
    precondition(copy.id != source.id && copy.revision == 0 && copy.title == "Botany copy")
    precondition(copy.pages.map(\.id) == source.pages.map(\.id) && copy.pages[0].layers == source.pages[0].layers)
    precondition(copy.pages[0].links == [PageAddress(notebookID: copy.id, pageID: copy.pages[0].id), outside])
    let copyPackage = DomainPackage(root: root.appendingPathComponent(copy.id.uuidString + ".grimoire"))
    try copyPackage.save(copy)

    // Editing and renaming the original leaves the copy as it was.
    var originalPage = source.pages[0]; originalPage.name = "Changed after copying"
    try history.execute([.replacePage(originalPage)])
    try sourcePackage.save(history.document.renamed(to: "Herbarium"))
    let reloadedSource = try sourcePackage.load(), reloadedCopy = try copyPackage.load()
    precondition(reloadedSource.title == "Herbarium" && reloadedSource.pages[0].name == "Changed after copying")
    precondition(reloadedSource.revision == history.document.revision + 1)
    precondition(reloadedCopy == copy && reloadedCopy.pages[0].name != "Changed after copying")
    // A rename of a closed notebook is a new saved revision; the old one stays recoverable.
    let renamedCopy = try reloadedCopy.renamed(to: "Field notes")
    try copyPackage.save(renamedCopy)
    let renamedLoaded = try copyPackage.load(), recovered = try copyPackage.recover(id: copy.id)
    precondition(renamedLoaded.title == "Field notes" && renamedCopy.revision == 1 && recovered.id == copy.id)
    print("PASS: notebook copy names, rename rules, independent copies with remapped links, rename of saved notebooks")
}
try notebookCopyTest()

func notebookPageDefaultsTest() throws {
    var original = DomainDocument()
    original.pages[0].paperStyle = "Ruled"
    original.pages[0].paperSpacing = 26
    original.pages[0].paperFinish = "Cotton"
    let first = original.pages[0]
    let baseline = try JSONEncoder().encode(original)
    let legacy = try JSONDecoder().decode(DomainDocument.self, from: baseline)
    precondition(legacy.newPageFormat == nil && legacy.newPagePaper == nil)
    let inherited = legacy.newPage(following: first, layers: []).page
    precondition(inherited.paperStyle == "Ruled" && inherited.paperSpacing == 26)
    precondition(NotebookPageFormat.matching(inherited) == NotebookPageFormat())

    for size in NotebookPageFormat.Size.allCases {
        for landscape in [true, false] {
            let format = NotebookPageFormat(size: size, landscape: landscape)
            var resized = first
            format.apply(to: &resized)
            precondition(resized.id == first.id && resized.layers == first.layers)
            precondition(NotebookPageFormat.matching(resized) == format)
            precondition((resized.width > resized.height) == landscape)
            for dpi in RasterLimits.supportedDPI {
                resized.printDPI = dpi
                precondition(resized.rasterPixels != nil)
            }
        }
    }

    var defaults = original
    defaults.newPageFormat = NotebookPageFormat(size: .a5, landscape: true)
    defaults.newPagePaper = PaperPreset(style: "Grid", spacing: 20)
    defaults.paperFinish = "Kraft"
    var history = try DomainHistory(document: original)
    try history.execute([.restoreDocument(defaults)])
    precondition(history.document.pages == original.pages)
    history.undo()
    precondition(history.document.newPageFormat == nil && history.document.newPagePaper == nil)
    history.redo()
    let created = history.document.newPage(following: first, layers: [.vectorInk()]).page
    try history.execute([.addPage(created)])
    precondition(history.document.pages[0] == first)
    let added = history.document.pages[1]
    precondition(added.paperFinish == "Kraft" && added.paperStyle == "Grid" && added.paperSpacing == 20)
    precondition(NotebookPageFormat.matching(added) == defaults.newPageFormat)
    let explicit = defaults.newPage(following: first, layers: [], template: PaperPreset(style: "Dotted", spacing: 18)).page
    precondition(explicit.paperStyle == "Dotted" && explicit.paperSpacing == 18)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    try package.save(history.document)
    let reloaded = try package.load()
    precondition(reloaded == history.document)
    var invalid = defaults
    invalid.newPagePaper = PaperPreset(style: "Ruled", spacing: -1)
    do { try invalid.validate(); preconditionFailure("invalid default spacing") } catch DomainError.invalid {}
    print("PASS: scoped notebook paper and size, legacy inheritance, undo, templates and reload")
}
try notebookPageDefaultsTest()

func pageOrganizationTest() throws {
    // GRI-602: pages with different paper and setup survive reorder, undo, section moves,
    // duplication, save and reopen, and a backup round trip.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let studies = NotebookSection(name: "Studies"), finals = NotebookSection(name: "Finals")
    var doc = DomainDocument(); doc.title = "Uncial practice"
    doc.sections = [studies, finals]
    var ruling = CalligraphyRuling(); ruling.xHeight = 4; ruling.slant = 0
    doc.pages[0].name = "Alphabet"; doc.pages[0].sectionID = studies.id
    doc.pages[0].paperStyle = "Ruled"; doc.pages[0].paperSpacing = 28; doc.pages[0].ruling = ruling
    doc.pages[0].layers = [.vectorInk()]
    var history = try DomainHistory(document: doc)
    let first = history.document.pages[0]

    // 1. Inherited: Add page copies the previous page's paper and section, not its content.
    let inherited = history.document.newPage(following: first, layers: [.vectorInk()])
    precondition(inherited.setupNib == nil && inherited.page.paperStyle == "Ruled" && inherited.page.paperSpacing == 28)
    precondition(inherited.page.ruling == ruling && inherited.page.sectionID == studies.id && inherited.page.links == nil)
    var second = inherited.page; second.name = "Words"
    try history.execute([.addPage(second), .selectPage(second.id)])

    // 2. Named setup as the notebook default: its paper and nib win over the previous page.
    var gridPage = DomainPage(); gridPage.paperStyle = "Grid"; gridPage.paperSpacing = 20
    var setupRuling = CalligraphyRuling(); setupRuling.nibWidth = 5
    gridPage.ruling = setupRuling
    var nibLayer = DomainLayer.vectorInk(); nibLayer.brushSize = 7
    let setup = ManuscriptSetup(name: "Broad nib on grid", page: gridPage, pen: nibLayer, color: [0.6, 0.1, 0.1, 1])
    var withSetup = history.document; withSetup.setups = [setup]; withSetup.defaultSetupID = setup.id
    try history.execute([.restoreDocument(withSetup)])
    let fromSetup = history.document.newPage(following: second, layers: [.vectorInk()])
    precondition(fromSetup.page.paperStyle == "Grid" && fromSetup.page.paperSpacing == 20 && fromSetup.page.ruling == setupRuling)
    precondition(fromSetup.page.layers.count == 1 && fromSetup.page.layers[0].id == fromSetup.setupNib)
    precondition(fromSetup.page.layers[0].brushSize == 7 && fromSetup.page.layers[0].fromManuscriptSetup == true)
    var third = fromSetup.page; third.name = "Heading"; third.bookmarked = true
    try history.execute([.addPage(third)])

    // 3. Explicit template: chosen paper and background replace the setup's paper; the nib stays.
    let template = history.document.newPage(following: third, layers: [], template: PaperPreset(style: "Dotted", spacing: 18), image: Data([9, 9]))
    precondition(template.page.paperStyle == "Dotted" && template.page.paperSpacing == 18 && template.page.paperBackground == Data([9, 9]))
    precondition(template.setupNib != nil && template.page.sectionID == studies.id)
    var fourth = template.page; fourth.name = "Border"
    try history.execute([.addPage(fourth)])
    let created = history.document.pages
    precondition(created.map(\.name) == ["Alphabet", "Words", "Heading", "Border"])

    // Reorder, then undo and redo: order changes only on request and comes back exactly.
    try history.execute([.reorderPages(fourth.id, first.id)])
    precondition(history.document.pages.map(\.name) == ["Border", "Alphabet", "Words", "Heading"])
    history.undo(); precondition(history.document.pages == created)
    history.redo(); precondition(history.document.pages.map(\.name) == ["Border", "Alphabet", "Words", "Heading"])

    // Section moves change grouping, never the page sequence used for turns and export.
    let sequence = history.document.pages.map(\.id)
    var moved = history.document.pages.first { $0.id == third.id }!; moved.sectionID = finals.id
    try history.execute([.replacePage(moved)])
    precondition(history.document.pages.map(\.id) == sequence)
    precondition(history.document.pages.filter { $0.sectionID == finals.id }.map(\.name) == ["Heading"])
    history.undo(); precondition(history.document.pages.first { $0.id == third.id }?.sectionID == studies.id)
    history.redo()

    // Duplicate lands right after its original with new IDs, unbookmarked, same paper and section.
    let original = history.document.pages.first { $0.id == third.id }!
    let copy = original.duplicated()
    try history.execute([.insertPage(copy, after: original.id)])
    let names = history.document.pages.map(\.name)
    precondition(names == ["Border", "Alphabet", "Words", "Heading", "Heading copy"])
    precondition(copy.id != original.id && copy.layers.map(\.id) != original.layers.map(\.id) && copy.layers.count == original.layers.count)
    precondition(copy.bookmarked == nil && original.hasBookmark && copy.paperStyle == "Grid" && copy.sectionID == finals.id)
    var orphan = DomainPage(); orphan.name = "Orphan"
    try history.execute([.insertPage(orphan, after: UUID())])
    precondition(history.document.pages.last?.id == orphan.id)
    try history.execute([.removePage(orphan.id)])

    // Removing a section unfiles its pages and keeps them in place.
    var unfiled = history.document; unfiled.removeSection(finals.id)
    try history.execute([.restoreDocument(unfiled)])
    precondition(history.document.pages.map(\.name) == names && history.document.pages.allSatisfy { $0.sectionID != finals.id })

    // Save, reopen, then a backup round trip.
    let finalDocument = history.document
    let books = root.appendingPathComponent("Books")
    let package = DomainPackage(root: books.appendingPathComponent(finalDocument.id.uuidString + ".grimoire"))
    try package.save(finalDocument)
    let reopened = try package.load()
    precondition(reopened == finalDocument)
    let backup = root.appendingPathComponent("Backup"), restored = root.appendingPathComponent("Restored")
    try PortableBackup.make(at: backup, notebooks: books, archives: root.appendingPathComponent("A"), brushes: root.appendingPathComponent("B"))
    let report = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A2"), brushes: root.appendingPathComponent("B2"))
    precondition(report.contains("0 failed"))
    let roundTrip = try DomainPackage(root: restored.appendingPathComponent(finalDocument.id.uuidString + ".grimoire")).load()
    precondition(roundTrip == finalDocument)
    let papers = roundTrip.pages.map { "\($0.paperStyle ?? "-") \(Int($0.paperSpacing ?? 0))" }
    precondition(papers == ["Dotted 18", "Ruled 28", "Ruled 28", "Grid 20", "Grid 20"])
    precondition(roundTrip.defaultSetupID == setup.id && roundTrip.setups == [setup] && roundTrip.sections == [studies])
    print("PASS: page organization: inherited paper, default setup, explicit template, reorder and undo, section moves keep sequence, duplicate after original, save, reopen and backup")
}
try pageOrganizationTest()

func abandonedRestoreTest() throws {
    // GRI-1103: a restore interrupted before its move leaves only a hidden stage; launch cleanup
    // removes it, never touches notebooks, and a repeated restore neither duplicates nor overwrites.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let books = root.appendingPathComponent("Books"), restored = root.appendingPathComponent("Restored")
    var doc = DomainDocument(); doc.title = "Ledger"
    try DomainPackage(root: books.appendingPathComponent(doc.id.uuidString + ".grimoire")).save(doc)
    let backup = root.appendingPathComponent("Backup")
    try PortableBackup.make(at: backup, notebooks: books, archives: root.appendingPathComponent("A"), brushes: root.appendingPathComponent("B"))
    // Simulate the interruption: a complete stage that was never moved into place.
    let stage = restored.appendingPathComponent(PortableBackup.stagePrefix + UUID().uuidString)
    try DomainPackage(root: stage).save(doc)
    var unrelated = DomainDocument(); unrelated.title = "Unrelated"
    let unrelatedPackage = DomainPackage(root: restored.appendingPathComponent(unrelated.id.uuidString + ".grimoire"))
    try unrelatedPackage.save(unrelated)
    precondition(PortableBackup.removeAbandonedStages(notebooks: restored) == 1)
    let afterCleanup = try unrelatedPackage.load()
    precondition(!fm.fileExists(atPath: stage.path) && afterCleanup == unrelated)
    precondition(PortableBackup.removeAbandonedStages(notebooks: restored) == 0)
    precondition(PortableBackup.removeAbandonedStages(notebooks: root.appendingPathComponent("Missing")) == 0)
    // Restoring twice: the first imports, the second skips; the unrelated notebook is unchanged.
    let first = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A2"), brushes: root.appendingPathComponent("B2"))
    let second = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A2"), brushes: root.appendingPathComponent("B2"))
    precondition(first.contains("0 failed") && second.contains("1 existing items skipped") && second.contains("0 failed"))
    let packages = try fm.contentsOfDirectory(atPath: restored.path).filter { $0.hasSuffix(".grimoire") }
    let afterRestore = try unrelatedPackage.load(), leftovers = try fm.contentsOfDirectory(atPath: restored.path)
    precondition(packages.count == 2 && afterRestore == unrelated)
    precondition(leftovers.allSatisfy { !$0.hasPrefix(PortableBackup.stagePrefix) })
    print("PASS: abandoned restore stages removed at launch, notebooks untouched, repeated restore skips without duplicates")
}
try abandonedRestoreTest()

func linkTargetStateTest() throws {
    // GRI-902: every unavailable link says why, using stable IDs only.
    let book = UUID(), trashedBook = UUID(), page = UUID(), removed = UUID()
    let library: Set<UUID> = [book], trashed: Set<UUID> = [trashedBook]
    let pages: (UUID) -> Set<UUID>? = { $0 == book ? [page] : nil }
    func state(_ notebook: UUID, _ pageID: UUID) -> LinkTargetState {
        LinkTargetState.of(PageAddress(notebookID: notebook, pageID: pageID), library: library, trashed: trashed, pages: pages)
    }
    precondition(state(book, page) == .available)
    precondition(state(book, removed) == .removedPage)
    precondition(state(trashedBook, page) == .recentlyDeleted)
    precondition(state(UUID(), page) == .missingNotebook)
    // A notebook listed but unreadable is reported as missing rather than opened.
    precondition(LinkTargetState.of(PageAddress(notebookID: book, pageID: page), library: library, trashed: [], pages: { _ in nil }) == .missingNotebook)
    // Restoring the notebook from Recently Deleted makes the same link available again.
    precondition(LinkTargetState.of(PageAddress(notebookID: trashedBook, pageID: page), library: [book, trashedBook], trashed: [],
                                    pages: { _ in [page] }) == .available)
    precondition([LinkTargetState.removedPage, .recentlyDeleted, .missingNotebook].allSatisfy { !$0.explanation.isEmpty && $0.explanation != "Available" })

    // End to end with real packages: trash and restore the target notebook.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let target = DomainDocument()
    try DomainPackage(root: root.appendingPathComponent(target.id.uuidString + ".grimoire")).save(target)
    let trash = NotebookTrash(notebooks: root)
    let link = PageAddress(notebookID: target.id, pageID: target.pages[0].id)
    func live() throws -> LinkTargetState {
        let ids = Set(try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) })
        let binned = Set(try trash.titles().keys)
        return LinkTargetState.of(link, library: ids, trashed: binned) { id in
            (try? DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")).load()).map { Set($0.pages.map(\.id)) }
        }
    }
    let before = try live(); try trash.moveToTrash(target.id)
    let binned = try live(); try trash.restore(target.id)
    let after = try live()
    precondition(before == .available && binned == .recentlyDeleted && after == .available)
    print("PASS: link target states for removed pages, Recently Deleted and missing notebooks; trash and restore reconnects")
}
try linkTargetStateTest()

func searchCorpusTest() throws {
    // GRI-901: known results appear after edit, rename, delete and restore; stale handwriting is ignored.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    func package(_ id: UUID) -> DomainPackage { DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")) }
    func library() -> [UUID] {
        ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
    }
    // A stand-in for the SHA-256 fingerprint the app uses: any value that changes with the artwork.
    let fingerprint: (DomainPage) -> String? = { page in (try? page.recognitionBytes()).map { "\($0.count):\($0.hashValue)" } }
    func hits(_ query: String, current: DomainDocument) -> [NotebookSearchEntry] {
        SearchCorpus.build(notebooks: root, current: current, others: library(), fingerprint: fingerprint).entries.filter { $0.matches(query) }
    }

    var herbal = DomainDocument(); herbal.title = "Herbal"; herbal.pages[0].name = "Mandrake"
    var note = DomainLayer(name: "Note", kind: .text); note.payload = Data("Gather at dawn".utf8)
    herbal.pages[0].layers = [.vectorInk(), note]
    herbal.pages[0].tags = ["roots"]
    var ledger = DomainDocument(); ledger.title = "Ledger"
    // Handwriting recorded against the current artwork is searchable from the saved record.
    var ink = VectorInkArtwork(); ink.strokes = [VectorInkStroke(samples: [VectorInkSample(x: 1, y: 2, radius: 1), VectorInkSample(x: 8, y: 3, radius: 1)], rgba: [0, 0, 0, 1])]
    ledger.pages[0].layers = [.vectorInk()]; ledger.pages[0].layers[0].payload = try JSONEncoder().encode(ink)
    try package(herbal.id).save(herbal); try package(ledger.id).save(ledger)
    try package(ledger.id).recognitionStore.save(RecognitionRecord(fingerprint: fingerprint(ledger.pages[0])!, text: "Três moedas de prata", language: "Portuguese"), page: ledger.pages[0].id)

    // Page and layer entries carry their page name, so a page-name query finds that one page.
    precondition(Set(hits("mandrake", current: ledger).map(\.pageID)) == [herbal.pages[0].id] && hits("dawn", current: ledger).map(\.kind) == ["Text"])
    precondition(hits("roots herbal", current: ledger).count == 1)
    precondition(hits("tres moedas", current: herbal).first?.kind == "Handwriting")
    // The current notebook's unsaved edits are searched, not its last save.
    var edited = herbal; edited.pages[0].name = "Wolfsbane"
    precondition(hits("wolfsbane", current: edited).contains { $0.kind == "Page" } && hits("mandrake", current: edited).isEmpty)
    // Rename is picked up on the next build.
    let renamed = try package(herbal.id).load().renamed(to: "Herbarium"); try package(herbal.id).save(renamed)
    precondition(hits("herbarium", current: ledger).count >= 1 && hits("herbal", current: ledger).isEmpty)
    // Editing the handwriting makes its old recognition stale until recognized again.
    var changed = ledger; changed.pages[0].layers[0].payload = try JSONEncoder().encode(VectorInkArtwork())
    precondition(hits("moedas", current: changed).isEmpty)
    // Deleted notebooks leave search; restoring brings them back unchanged.
    try NotebookTrash(notebooks: root).moveToTrash(herbal.id)
    precondition(hits("herbarium", current: ledger).isEmpty)
    try NotebookTrash(notebooks: root).restore(herbal.id)
    precondition(hits("dawn herbarium", current: ledger).count == 1)
    // A damaged notebook is reported, not silently dropped, and does not stop the others.
    let damaged = UUID(); try fm.createDirectory(at: root.appendingPathComponent(damaged.uuidString + ".grimoire"), withIntermediateDirectories: true)
    let corpus = SearchCorpus.build(notebooks: root, current: ledger, others: library(), fingerprint: fingerprint)
    precondition(corpus.unreadable == 1 && corpus.entries.contains { $0.matches("dawn") })
    print("PASS: search corpus follows edits, rename, stale handwriting, trash and restore, and reports unreadable notebooks")
}
try searchCorpusTest()

func guideGeometryTest() {
    // GRI-701: hand proportions in nib widths; guides stay inside the margins; visibility does not
    // change export geometry.
    var base = CalligraphyRuling(); base.nibWidth = 3; base.gap = 3; base.margin = 24
    let width = 600.0, height = 400.0
    for hand in PracticeHand.allCases {
        let ruling = hand.applying(to: base)
        precondition(ruling.valid && ruling.slant == 0)
        let segments = ruling.segments(width: width, height: height)
        let baselines = segments.filter { $0.kind == .baseline }
        let lineHeight = (ruling.ascender + ruling.xHeight + ruling.descender) * ruling.nibWidth
        let expected = Int(((height - 24 - lineHeight) - 24) / ruling.linePitch) + 1
        precondition(baselines.count == expected, "\(hand): \(baselines.count) lines, expected \(expected)")
        // First baseline sits ascender + x-height nib widths below the top margin; lines repeat at the pitch.
        precondition(abs(baselines[0].y0 - (24 + (ruling.ascender + ruling.xHeight) * 3)) < 1e-9)
        precondition(zip(baselines, baselines.dropFirst()).allSatisfy { abs(($1.y0 - $0.y0) - ruling.linePitch) < 1e-9 })
        precondition(segments.allSatisfy { min($0.x0, $0.x1) >= 24 - 1e-9 && max($0.x0, $0.x1) <= width - 24 + 1e-9 &&
                                           min($0.y0, $0.y1) >= 24 - 1e-9 && max($0.y0, $0.y1) <= height - 24 + 1e-9 })
        var hidden = ruling; hidden.visible = false
        precondition(hidden.segments(width: width, height: height) == segments)
    }
    // Pitch in nib widths: Textura 5+2+2 plus gap 3 = 12 nib widths.
    precondition(PracticeHand.allCases.map(\.rawValue) == ["Textura", "Rotunda", "Fraktur", "Uncial", "Carolingian minuscule"])
    var parallelGuides = base; parallelGuides.nibWidth = 3.8 * PenFeel.pointsPerMillimetre
    precondition(parallelGuides.valid, "a 3.8 mm nib sizes the guides")
    precondition(PracticeHand.textura.applying(to: base).linePitch == 36 && PracticeHand.uncial.applying(to: base).linePitch == 27)
    // Slanted guides lean right and stay inside the margins.
    var slanted = PracticeHand.carolingian.applying(to: base); slanted.slant = 12
    let lean = slanted.segments(width: width, height: height).filter { $0.y0 != $0.y1 }
    precondition(!lean.isEmpty && lean.allSatisfy { $0.x1 > $0.x0 && $0.y1 < $0.y0 && $0.x1 <= width - 24 + 1e-9 })
    // Invalid rulings and pages too small for one line draw nothing rather than stray lines.
    var invalid = base; invalid.nibWidth = 40
    precondition(invalid.segments(width: width, height: height).isEmpty)
    precondition(base.segments(width: 60, height: 60).isEmpty && base.segments(width: width, height: 50).isEmpty)
    print("PASS: calligraphy guide geometry for Textura, Uncial and Carolingian, margins, slant, visibility-independent export")
}
guideGeometryTest()

func diagnosticSummaryTest() throws {
    // GRI-1202: the bug-report summary states facts only, never notebook titles or content.
    precondition(DiagnosticSummary.size(0) == "0 bytes" && DiagnosticSummary.size(999) == "999 bytes")
    precondition(DiagnosticSummary.size(1_500) == "1.5 KB" && DiagnosticSummary.size(2_345_678) == "2.3 MB")
    precondition(DiagnosticSummary.size(7_100_000_000) == "7.1 GB" && DiagnosticSummary.size(-5) == "0 bytes")
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    precondition(DiagnosticSummary.bytes(under: root) == 0)
    var secret = DomainDocument(); secret.title = "Private diary"
    try DomainPackage(root: root.appendingPathComponent(secret.id.uuidString + ".grimoire")).save(secret)
    try fm.createDirectory(at: root.appendingPathComponent("extra"), withIntermediateDirectories: true)
    try Data(count: 1234).write(to: root.appendingPathComponent("extra/blob.bin"))
    let measured = DiagnosticSummary.bytes(under: root)
    precondition(measured > 1234)
    let summary = DiagnosticSummary(version: "0.2.0", build: "97", system: "iPadOS 18.5", device: "iPad14,8",
                                    notebooks: 1, recentlyDeleted: 0, libraryBytes: measured)
    precondition(summary.text.contains("Grimoire 0.2.0 (97)") && summary.text.contains("iPad14,8") && summary.text.contains("Notebooks: 1"))
    precondition(!summary.text.contains("Private diary"))
    print("PASS: diagnostic summary sizes, library measurement and no notebook titles")
}
try diagnosticSummaryTest()

func calibrationFixtureTest() throws {
    // GRI-704: a measured fixture is built, adjusted, undone, reopened and exported, and its
    // dimensions are read back from the exported SVG in millimetres.
    let tolerance = 0.01 // mm
    var document = DomainDocument()
    let pageID = document.pages[0].id
    let line = DomainLayer.measured(circle: false, millimetres: 100, angle: 30, on: document.pages[0])
    let circle = DomainLayer.measured(circle: true, millimetres: 40, angle: 30, on: document.pages[0])
    precondition(abs(line.geometryItem!.measuredMillimetres - 100) < 1e-9)
    precondition(abs(circle.geometryItem!.measuredMillimetres - 40) < 1e-9)
    precondition(DomainLayer(name: "Ink", kind: .vectorInk).geometryItem == nil)
    precondition(PhysicalLength.label(points: 72) == "25.4 mm")

    var history = try DomainHistory(document: document)
    try history.execute([.addLayer(pageID, line), .addLayer(pageID, circle)])
    let built = history.document
    // Adjust: lengthen the line to 50 mm and the circle to 25 mm, keeping centre and direction.
    var page = built.pages[0]
    for index in page.layers.indices where page.layers[index].id == line.id { page.layers[index].setMeasured(millimetres: 50) }
    for index in page.layers.indices where page.layers[index].id == circle.id { page.layers[index].setMeasured(millimetres: 25) }
    try history.execute([.replacePage(page)])
    let adjusted = history.document
    // Undo and redo restore content; each is a new revision so saves are never stale.
    history.undo(); precondition(history.document.pages == built.pages && history.document.revision > adjusted.revision)
    history.redo(); precondition(history.document.pages == adjusted.pages)
    let finished = history.document

    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try DomainPackage(root: root).save(finished)
    let reopened = try DomainPackage(root: root).load()
    precondition(reopened == finished)

    let svg = String(decoding: GeometrySVG.data(reopened.pages[0]), as: UTF8.self)
    func number(after marker: String, in text: String) -> Double? {
        guard let range = text.range(of: marker) else { return nil }
        let digits = text[range.upperBound...].prefix { "-0123456789.".contains($0) }
        return Double(digits)
    }
    guard let widthMM = number(after: "width=\"", in: svg), let viewWidth = number(after: "viewBox=\"0 0 ", in: svg)
    else { fatalError("SVG has no physical size") }
    let mmPerUnit = widthMM / viewWidth
    precondition(abs(mmPerUnit - 25.4 / 72) < 1e-6)
    let groups = svg.components(separatedBy: "<g ").dropFirst()
    guard let lineGroup = groups.first(where: { $0.contains("<path") }),
          let circleGroup = groups.first(where: { $0.contains("<ellipse") }) else { fatalError("fixture not exported") }
    guard let pathStart = lineGroup.range(of: "d=\"M ") else { fatalError("line path missing") }
    let coordinates = lineGroup[pathStart.upperBound...].prefix { $0 != "\"" }
        .split(separator: " ").compactMap { Double($0) }
    precondition(coordinates.count == 4)
    let scale = number(after: "scale(", in: lineGroup) ?? 1
    let rotation = number(after: "rotate(", in: lineGroup) ?? 0
    let length = hypot(coordinates[2] - coordinates[0], coordinates[3] - coordinates[1]) * scale * mmPerUnit
    precondition(abs(length - 50) < tolerance && abs(rotation - 30) < 1e-9)
    guard let rx = number(after: "rx=\"", in: circleGroup), let ry = number(after: "ry=\"", in: circleGroup)
    else { fatalError("circle radius missing") }
    let circleScale = number(after: "scale(", in: circleGroup) ?? 1
    precondition(abs(2 * rx * circleScale * mmPerUnit - 25) < tolerance && abs(2 * ry * circleScale * mmPerUnit - 25) < tolerance)
    print("PASS: calibration fixture built, adjusted, undone, reopened and measured in exported SVG within 0.01 mm")
}
try calibrationFixtureTest()

func layeredFixtureTest() throws {
    // GRI-803: one layered fixture is edited, merged, refused an unsupported merge, grouped,
    // saved, backed up and restored; the restored page exports the same vector SVG.
    func ink(_ x: Double, _ rgba: [Double]) throws -> DomainLayer {
        var layer = DomainLayer.vectorInk()
        layer.name = "Ink \(Int(x))"
        layer.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: [VectorInkStroke(samples: [
            VectorInkSample(x: x, y: 40, radius: 3), VectorInkSample(x: x + 30, y: 60, radius: 4)
        ], rgba: rgba)]))
        return layer
    }
    let base = try ink(20, [0, 0, 0, 1]), top = try ink(400, [0, 0, 1, 1])
    var masked = try ink(200, [1, 0, 0, 1]); masked.vectorMask = VectorLayerMask(shape: .ellipse)
    var document = DomainDocument(); document.pages[0].layers = [base, masked, top]
    var history = try DomainHistory(document: document)
    func page() -> DomainPage { history.document.pages[0] }

    // Duplicate the base layer, then merge the copy back down: strokes stay editable with unique IDs.
    var p = page(); let copy = base.cloned(); p.layers.insert(copy, at: 1)
    try history.execute([.replacePage(p)])
    p = page(); let merged = try LayerTree.mergeDown(&p.layers, id: copy.id)
    try history.execute([.replacePage(p)])
    let strokes = try VectorInkArtwork.decode(LayerTree.find(page().layers, merged)?.payload).strokes
    precondition(merged == base.id && strokes.count == 2 && Set(strokes.map(\.id)).count == 2)
    precondition(!LayerTree.contains(page().layers, copy.id) && page().layers.count == 3)

    // A merge the model cannot represent (masked layer) is refused and leaves the revision usable.
    let revision = history.document.revision, beforeFailure = history.document
    p = page()
    do { _ = try LayerTree.mergeDown(&p.layers, id: masked.id); fatalError("masked merge accepted") } catch {}
    precondition(p == page() && history.document == beforeFailure && history.document.revision == revision)

    // Group the masked and top layers with group opacity; undo and redo restore each state exactly.
    p = page(); let groupID = UUID()
    precondition(LayerTree.group(&p.layers, ids: [masked.id, top.id], id: groupID))
    LayerTree.edit(&p.layers, groupID) { $0.opacity = 0.8 }
    try history.execute([.replacePage(p)])
    let grouped = history.document
    history.undo(); precondition(history.document.pages == beforeFailure.pages)
    history.redo(); precondition(history.document.pages == grouped.pages)
    let exported = String(decoding: try VectorInkSVG.data(grouped.pages[0]), as: UTF8.self)
    precondition(exported.components(separatedBy: "<path id=\"stroke-").count - 1 == 4)
    precondition(exported.contains("clip-path=\"url(#mask-\(masked.id.uuidString))\"") && exported.contains("opacity=\"0.80000\""))

    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let books = root.appendingPathComponent("Books"), backup = root.appendingPathComponent("Backup")
    let empty = root.appendingPathComponent("Empty"), restored = root.appendingPathComponent("Restored")
    try fm.createDirectory(at: empty, withIntermediateDirectories: true)
    let package = DomainPackage(root: books.appendingPathComponent(grouped.id.uuidString + ".grimoire"))
    try package.save(grouped)
    let reopened = try package.load(); precondition(reopened == grouped)
    try PortableBackup.make(at: backup, notebooks: books, archives: empty, brushes: empty)
    let report = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A"),
                                            brushes: root.appendingPathComponent("B"))
    precondition(report.contains("0 failed"))
    let back = try DomainPackage(root: restored.appendingPathComponent(grouped.id.uuidString + ".grimoire")).load()
    precondition(back == grouped)
    let again = String(decoding: try VectorInkSVG.data(back.pages[0]), as: UTF8.self)
    precondition(again == exported)
    print("PASS: layered fixture duplicated, merged, refused a masked merge, grouped, restored from backup and re-exported identically")
}
try layeredFixtureTest()

func assetRecoveryTest() throws {
    // GRI-903: source asset, independent copy and linked instance keep their update behaviour
    // through backup and restore; on an install without the master the link is reported
    // missing, and the master can be rebuilt from the instance without changing its artwork.
    var ink = DomainLayer.vectorInk(); ink.name = "Seal"
    ink.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: [
        VectorInkStroke(samples: [VectorInkSample(x: 10, y: 10, radius: 2), VectorInkSample(x: 30, y: 12, radius: 3)], rgba: [0.5, 0, 0, 1]),
        VectorInkStroke(samples: [VectorInkSample(x: 12, y: 30, radius: 2)], rgba: [0, 0, 0, 1])
    ]))
    let master = ReusableAsset(name: "Seal", layer: ink)
    let copy = master.instance()
    var linked = try master.linkedInstance(); linked.transform = LayerTransform(x: 20)
    var group = DomainLayer(name: "Group", kind: .group); group.children = [linked]
    var document = DomainDocument(); document.pages[0].layers = [copy, group]
    precondition(copy.assetID == nil && linked.assetID == master.id)
    precondition(document.missingLinkedAssets(in: [master]).isEmpty)
    precondition(document.missingLinkedAssets(in: []) == [master.id])
    do { _ = try ReusableAsset.recovered(from: copy); fatalError("independent copy recovered as master") } catch {}

    // Backup and restore onto a separate install: the master comes along and nothing is missing.
    let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let books = root.appendingPathComponent("Books"), empty = root.appendingPathComponent("Empty")
    let other = root.appendingPathComponent("Other"), backup = root.appendingPathComponent("Backup")
    try fm.createDirectory(at: empty, withIntermediateDirectories: true)
    try DomainPackage(root: books.appendingPathComponent(document.id.uuidString + ".grimoire")).save(document)
    try AssetLibrary(notebooks: books).save([master])
    try PortableBackup.make(at: backup, notebooks: books, archives: empty, brushes: empty)
    let report = try PortableBackup.restore(from: backup, notebooks: other, archives: root.appendingPathComponent("A"),
                                            brushes: root.appendingPathComponent("B"))
    precondition(report.contains("0 failed"))
    let restored = try DomainPackage(root: other.appendingPathComponent(document.id.uuidString + ".grimoire")).load()
    let restoredAssets = try AssetLibrary(notebooks: other).load()
    precondition(restored == document && restoredAssets == [master])
    precondition(restored.missingLinkedAssets(in: restoredAssets).isEmpty)

    // The master is deleted (or never arrived): the link is reported, then rebuilt from the instance.
    precondition(restored.missingLinkedAssets(in: []) == [master.id])
    let rebuilt = try ReusableAsset.recovered(from: linked)
    precondition(rebuilt.id == master.id && rebuilt.layer.assetID == nil && rebuilt.layer.id != linked.id)
    let rebuiltInk = try VectorInkArtwork.decode(rebuilt.layer.payload), masterInk = try VectorInkArtwork.decode(master.layer.payload)
    precondition(rebuiltInk == masterInk)
    let unchanged = try restored.updatesForLinkedAssets([rebuilt])
    precondition(unchanged.isEmpty)
    precondition(restored.missingLinkedAssets(in: [rebuilt]).isEmpty)

    // Editing the rebuilt master updates the linked instance only, keeping its IDs and transform.
    var edited = rebuilt
    var artwork = try VectorInkArtwork.decode(edited.layer.payload)
    artwork.strokes[0].samples[0].x = 44
    edited.layer.payload = try JSONEncoder().encode(artwork)
    let updates = try restored.updatesForLinkedAssets([edited])
    precondition(updates.count == 1)
    let updatedLinked = updates[0].layers[1].children[0], before = try VectorInkArtwork.decode(linked.payload)
    let after = try VectorInkArtwork.decode(updatedLinked.payload)
    precondition(after.strokes.map(\.id) == before.strokes.map(\.id) && after.strokes[0].samples[0].x == 44)
    precondition(updatedLinked.transform?.x == 20 && updates[0].layers[0] == copy)
    print("PASS: asset copy and linked instance survive backup restore; a missing master is reported and rebuilt from its instance")
}
try assetRecoveryTest()

func benchmarkFixtureTest() throws {
    // Same seed, same strokes: runs on different iPads and builds measure identical work.
    let first = try BenchmarkFixture.notebook(pages: 10), second = try BenchmarkFixture.notebook(pages: 10)
    precondition(first.pages.count == 10 && first.selectedPageID == first.pages[0].id)
    for (a, b) in zip(first.pages, second.pages) {
        let left = try VectorInkArtwork.decode(a.layers[0].payload), right = try VectorInkArtwork.decode(b.layers[0].payload)
        precondition(left.strokes.map(\.samples) == right.strokes.map(\.samples))
    }
    let typical = try VectorInkArtwork.decode(first.pages[0].layers[0].payload)
    let dense = try VectorInkArtwork.decode(first.pages[9].layers[0].payload)
    precondition(typical.strokes.count == 12 && typical.strokes[0].samples.count == 120)
    precondition(dense.strokes.count == 36 && dense.strokes[0].samples.count == 380)
    let size = BenchmarkFixture.size(pages: 10)
    precondition(size.strokes == 9 * 12 + 36 && size.samples == 9 * 12 * 120 + 36 * 380)
    let other = try BenchmarkFixture.notebook(pages: 1, seed: 7)
    let otherInk = try VectorInkArtwork.decode(other.pages[0].layers[0].payload)
    precondition(otherInk.strokes[0].samples != typical.strokes[0].samples)

    // An edit changes one page and bumps the revision, so the package saves incrementally.
    var edited = first
    try BenchmarkFixture.edit(&edited, page: 3, run: 5)
    precondition(edited.revision == first.revision + 1)
    precondition(edited.pages[3] != first.pages[3] && edited.pages[4] == first.pages[4])
    try edited.validate()

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("benchmark-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    try package.save(first)
    try package.save(edited)
    let reopened = try package.load()
    precondition(reopened == edited)

    let measure = BenchmarkMeasure(name: "Open", milliseconds: [5, 1, 4, 2, 3, 10, 6, 8, 7, 9])
    precondition(measure.median == 5.5 && measure.p95 == 10 && measure.best == 1 && measure.worst == 10)
    precondition(BenchmarkMeasure(name: "Odd", milliseconds: [3, 1, 2]).median == 2)
    precondition(BenchmarkMeasure(name: "None", milliseconds: []).median == 0)
    precondition(measure.line == "Open: median 5.5 ms · p95 10.0 ms · best 1.0 ms · worst 10.0 ms · runs 10")
    precondition(BenchmarkMeasure.format(1520) == "1.52 s")
    print("PASS: benchmark fixtures are repeatable, save incrementally and summarize timings by median, p95 and worst")
}
try benchmarkFixtureTest()

func pencilCapabilityTest() {
    var report = PencilCapabilityReport()
    precondition(report.items.count == 9 && report.items.allSatisfy { if case .notSeen = $0.result { return true }; return false })

    // A light-to-firm, upright-to-side stroke with roll passes pressure, tilt and roll.
    report.beginPencilStroke()
    for step in 0...10 {
        let t = Double(step) / 10
        report.pencilSample(pressure: 0.1 + 0.8 * t, altitude: 1.5 - 0.9 * t, azimuth: t * 2 * .pi - 0.01, roll: t)
    }
    report.pencilSample(pressure: .nan, altitude: 1, azimuth: 0, roll: nil)
    precondition(report.pencilSamples == 11)
    let byName = Dictionary(uniqueKeysWithValues: report.items.map { ($0.name, $0.result) })
    precondition(byName["Pencil contact"] == .passed("1 strokes, 11 samples"))
    precondition(byName["Pressure"] == .passed("10%–90% of full force"))
    precondition(byName["Tilt"] == .passed("34°–86° from the screen, 4 of 4 directions"))
    precondition(byName["Barrel roll"] == .passed("57° of rotation"))

    // Narrow ranges guide the tester instead of passing.
    var flat = PencilCapabilityReport()
    flat.beginPencilStroke()
    flat.pencilSample(pressure: 0.5, altitude: 1.0, azimuth: 0, roll: nil)
    flat.pencilSample(pressure: 0.6, altitude: 1.1, azimuth: 0, roll: nil)
    let flatItems = Dictionary(uniqueKeysWithValues: flat.items.map { ($0.name, $0.result) })
    precondition(flatItems["Pressure"] == .notSeen("only 50%–60%; press lightly, then firmly"))
    precondition(flatItems["Barrel roll"] == .notSeen("no roll reported; only Apple Pencil Pro reports it"))

    // Hardware without a sensor is documented, not failed.
    flat.rollAvailable = false
    flat.squeezeAvailable = false
    precondition(flat.items.first { $0.name == "Squeeze" }?.result == .unsupported("needs iPadOS 17.5 and Apple Pencil Pro"))
    precondition(flat.text.contains("n/a Barrel roll: needs iPadOS 17.5 and Apple Pencil Pro"))

    // Hover needs three heights; gestures count; any finger ink fails arbitration.
    report.hover(height: 0.05); report.hover(height: 0.5)
    precondition(report.items.first { $0.name == "Hover" }?.result == .notSeen("raise and lower the tip slowly above the screen"))
    report.hover(height: 0.95)
    precondition(report.items.first { $0.name == "Hover" }?.result == .passed("3 samples across 3 heights"))
    report.doubleTap(); report.squeeze(); report.prediction(gap: 2.25)
    report.fingerTouch(leftInk: false)
    precondition(report.items.first { $0.name == "Finger leaves no ink" }?.result == .passed("1 finger touches, no ink"))
    report.fingerTouch(leftInk: true)
    precondition(report.items.first { $0.name == "Finger leaves no ink" }?.result == .notSeen("1 of 2 finger touches left ink"))
    precondition(report.text.contains("✓ Predicted ink: 1 predictions, largest gap 2.2 pt") || report.text.contains("✓ Predicted ink: 1 predictions, largest gap 2.3 pt"))
    print("PASS: Pencil check reports pressure, tilt, roll, hover, gestures and finger arbitration, and marks missing sensors as not applicable")
}
pencilCapabilityTest()

func exportNamingTest() {
    precondition(ExportNaming.filename(title: "Herbarium", scope: .notebook) == "Herbarium")
    precondition(ExportNaming.filename(title: "Herbarium", scope: .pages(2...5)) == "Herbarium – pages 2–5")
    precondition(ExportNaming.filename(title: "Herbarium", scope: .pages(3...3)) == "Herbarium – page 3")
    precondition(ExportNaming.filename(title: "Herbarium", scope: .page(3, variant: nil)) == "Herbarium – page 3")
    precondition(ExportNaming.filename(title: "Herbarium", scope: .page(3, variant: "16-bit")) == "Herbarium – page 3 16-bit")
    // Separators and reserved characters never reach the file system; hidden and empty names are avoided.
    precondition(ExportNaming.clean("Notes 2026/12: draft?") == "Notes 2026-12- draft")
    precondition(ExportNaming.clean("  ..hidden\tname\n.  ") == "hidden name")
    precondition(ExportNaming.clean("<*>") == ExportNaming.fallback && ExportNaming.clean("") == ExportNaming.fallback)
    // A long title is shortened, never the part that says what the file holds.
    let long = ExportNaming.filename(title: String(repeating: "a", count: 300), scope: .page(12, variant: "geometry"))
    precondition(long.count == ExportNaming.maximumLength && long.hasSuffix(" – page 12 geometry"))
    print("PASS: export file names name the page or range and variant, and are safe for Files")
}
exportNamingTest()

func quickSwitchTest() {
    // Letters must appear in order; case and accents do not matter.
    precondition(QuickSwitch.matches("hrb", in: "Herbarium") == [0, 2, 3])
    precondition(QuickSwitch.matches("bhr", in: "Herbarium") == nil)
    precondition(QuickSwitch.matches("cafe", in: "Café notes") != nil)
    // Prefixes and word starts outrank scattered letters; exact names rank first.
    let prefix = QuickSwitch.score("herb", "Herbarium") ?? 0
    let scattered = QuickSwitch.score("herb", "The weather book") ?? 0
    precondition(prefix > scattered)
    let wordStart = QuickSwitch.score("sk", "Herbarium sketches") ?? 0
    let middle = QuickSwitch.score("sk", "Basket") ?? 0
    precondition(wordStart > middle)
    precondition((QuickSwitch.score("Ink", "Ink") ?? 0) > (QuickSwitch.score("Ink", "Ink studies") ?? 0))

    let a = UUID(), b = UUID(), p1 = UUID(), p2 = UUID(), p3 = UUID()
    let entries = [
        NotebookSearchEntry(notebookID: a, pageID: p1, notebook: "Herbarium", page: "Ferns", kind: "Page", title: "Ferns", content: ""),
        NotebookSearchEntry(notebookID: a, pageID: p2, notebook: "Herbarium", page: "", kind: "Page", title: "", content: ""),
        NotebookSearchEntry(notebookID: a, pageID: p2, notebook: "Herbarium", page: "", kind: "Text", title: "Caption", content: "fern"),
        NotebookSearchEntry(notebookID: b, pageID: p3, notebook: "Lettering", page: "Uncial", kind: "Page", title: "Uncial", content: ""),
    ]
    let items = QuickSwitch.items(from: entries, recent: [b, a])
    // Recent notebooks first, then pages; untitled pages get their number; layers are not listed.
    precondition(items.map(\.title) == ["Lettering", "Herbarium", "Ferns", "Page 2", "Uncial"])
    precondition(items[1].subtitle == "2 pages" && items[0].subtitle == "1 page")
    // No query: notebooks, then the current notebook's pages.
    precondition(QuickSwitch.rank("", items: items, current: a).map(\.title) == ["Lettering", "Herbarium", "Ferns", "Page 2"])
    // A query finds pages across notebooks; a notebook outranks a page of the same strength.
    precondition(QuickSwitch.rank("unc", items: items, current: a).first?.title == "Uncial")
    precondition(QuickSwitch.rank("zzz", items: items, current: a).isEmpty)
    // The open notebook leads the recent list and is usually in it again: no crash (E17), and
    // the first place wins.
    let repeated = QuickSwitch.items(from: entries, recent: [a, b, a])
    precondition(repeated.map(\.title).prefix(2) == ["Herbarium", "Lettering"])
    let firstWins = Dictionary(keepingFirst: [("x", 1), ("y", 2), ("x", 3)])
    precondition(firstWins == ["x": 1, "y": 2])
    print("PASS: quick switcher matches in order, ranks prefixes and recent notebooks, lists every page")
}
quickSwitchTest()

func highlighterTest() {
    var page = DomainPage()
    page.layers = [DomainLayer(name: "Sketch", kind: .raster), .vectorInk()]
    let ink = page.layers[1].id
    let id = Highlighter.ensure(on: &page, below: ink)
    // The highlighter sits directly below the ink, translucent and multiplied, with even width.
    precondition(page.layers.map(\.name) == ["Sketch", "Highlighter", "Vector ink"])
    let layer = page.layers[1]
    precondition(layer.id == id && Highlighter.isHighlighter(layer))
    precondition(layer.opacity < 1 && LayerBlend.resolve(layer.blendMode) == .multiply)
    precondition(layer.vectorBrushProfile?.pressureEnabled == false)
    precondition(WorkspaceToolMode.acceptsWriting(layer))
    // Calling again reuses the same layer and shows it if it was hidden.
    page.layers[1].visible = false
    precondition(Highlighter.ensure(on: &page, below: ink) == id && page.layers.count == 3 && page.layers[1].visible)
    // Without a named ink layer it goes below the first ink layer; with none, on top.
    var other = DomainPage()
    other.layers = [DomainLayer(name: "Photo", kind: .image), .vectorInk()]
    Highlighter.ensure(on: &other, below: nil)
    precondition(other.layers.map(\.name) == ["Photo", "Highlighter", "Vector ink"])
    var empty = DomainPage()
    empty.layers = [DomainLayer(name: "Photo", kind: .image)]
    Highlighter.ensure(on: &empty, below: nil)
    precondition(empty.layers.last?.name == "Highlighter")
    print("PASS: highlighter layer sits below the ink, translucent and multiplied, and is reused")
}
highlighterTest()

func commandPaletteTest() {
    let entries = [
        CommandEntry(id: "add", title: "Add page", section: "Page"),
        CommandEntry(id: "export", title: "Export notebook", section: "Notebook", keywords: ["share", "pdf"]),
        CommandEntry(id: "grid", title: "Grid paper", section: "Paper"),
        CommandEntry(id: "layers", title: "Layers", section: "Panels"),
    ]
    // Titles match first; other words for an action find it too.
    precondition(CommandRanking.rank("exp", entries, recent: []).first?.id == "export")
    precondition(CommandRanking.rank("pdf", entries, recent: []).first?.id == "export")
    precondition(CommandRanking.rank("paper grid", entries, recent: []).first?.id == "grid")
    precondition(CommandRanking.rank("zzz", entries, recent: []).isEmpty)
    // With no query, recent commands come first, most recent first.
    precondition(CommandRanking.rank("", entries, recent: ["layers", "grid"]).map(\.id) == ["layers", "grid", "add", "export"])
    precondition(CommandRanking.remember("add", in: ["grid", "add", "layers"]) == ["add", "grid", "layers"])

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let date = Date(timeIntervalSince1970: 1_797_292_800) // 15 December 2026, 00:00 UTC
    let title = DailyNote.title(for: date, calendar: calendar, locale: Locale(identifier: "en_GB"))
    precondition(title.contains("Tuesday") && title.contains("15") && title.contains("December") && title.contains("2026"), title)
    let a = UUID(), b = UUID(), gone = UUID()
    let names = [a: "Herbarium", b: " journal "]
    var reads = 0
    let found = DailyNote.notebook(ids: [a, b], remembered: gone) { reads += 1; return names[$0] ?? "" }
    precondition(found == b && reads == 2)
    reads = 0
    precondition(DailyNote.notebook(ids: [a, b], remembered: a) { _ in reads += 1; return "" } == a && reads == 0)
    var document = DomainDocument()
    document.pages[0].name = title
    precondition(DailyNote.page(in: document, titled: title) == document.pages[0].id)
    precondition(DailyNote.page(in: document, titled: "Monday") == nil)
    print("PASS: command palette ranks titles, other words and recent commands; daily note finds today's page")
}
commandPaletteTest()

func backupReminderTest() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let now = Date(timeIntervalSince1970: 1_797_336_000) // 15 December 2026, 12:00 UTC
    let day = 86_400.0
    precondition(BackupReminder.text(last: nil, now: now, calendar: calendar) == "Not backed up yet")
    precondition(BackupReminder.text(last: now.addingTimeInterval(-3_600), now: now, calendar: calendar) == "Backed up today")
    precondition(BackupReminder.text(last: now.addingTimeInterval(-day), now: now, calendar: calendar) == "Backed up yesterday")
    precondition(BackupReminder.text(last: now.addingTimeInterval(-5 * day), now: now, calendar: calendar) == "Backed up 5 days ago")
    precondition(BackupReminder.isDue(last: nil, now: now, calendar: calendar))
    precondition(!BackupReminder.isDue(last: now.addingTimeInterval(-13 * day), now: now, calendar: calendar))
    precondition(BackupReminder.isDue(last: now.addingTimeInterval(-14 * day), now: now, calendar: calendar))
    precondition(BackupReminder.date(stored: 0) == nil && BackupReminder.date(stored: 10) != nil)
    print("PASS: backup reminder reads today, yesterday or days ago, and is due after two weeks")
}
backupReminderTest()

func unlinkedMentionsTest() {
    let book = UUID(), target = UUID(), a = UUID(), b = UUID(), c = UUID()
    let here = PageAddress(notebookID: book, pageID: target)
    let entries = [
        NotebookSearchEntry(notebookID: book, pageID: a, layerID: UUID(), notebook: "Herbarium", page: "Ferns", kind: "Text", title: "Note", content: "Compare with the maidenhair in Moss studies before pressing."),
        NotebookSearchEntry(notebookID: book, pageID: a, layerID: UUID(), notebook: "Herbarium", page: "Ferns", kind: "Text", title: "Note 2", content: "moss studies again"),
        NotebookSearchEntry(notebookID: book, pageID: b, notebook: "Herbarium", page: "Lichens", kind: "Handwriting", title: "Recognized handwriting", content: "see MOSS STUDIES"),
        NotebookSearchEntry(notebookID: book, pageID: c, notebook: "Herbarium", page: "Moss studies", kind: "Page", title: "Moss studies", content: ""),
        NotebookSearchEntry(notebookID: book, pageID: target, layerID: UUID(), notebook: "Herbarium", page: "Moss studies", kind: "Text", title: "Self", content: "Moss studies"),
    ]
    let found = UnlinkedMentions.find(title: "Moss studies", target: here, entries: entries, linked: [])
    // Typed text and handwriting count once per page; page names and the page itself do not.
    precondition(found.map(\.page) == ["Ferns", "Lichens"])
    precondition(found[0].snippet.contains("Moss studies") && found[0].snippet.hasPrefix("…") == false)
    // Pages already linked are not repeated.
    let linked = UnlinkedMentions.find(title: "Moss studies", target: here, entries: entries,
                                       linked: [PageAddress(notebookID: book, pageID: a)])
    precondition(linked.map(\.page) == ["Lichens"])
    // Generic and very short titles are not searched.
    precondition(UnlinkedMentions.find(title: "Page", target: here, entries: entries, linked: []).isEmpty)
    precondition(!UnlinkedMentions.searchable("ab") && UnlinkedMentions.searchable("Moss studies"))
    let long = String(repeating: "a", count: 100) + "Moss studies" + String(repeating: "b", count: 100)
    let cut = UnlinkedMentions.snippet(long, around: long.range(of: "Moss studies")!)
    precondition(cut.hasPrefix("…") && cut.hasSuffix("…") && cut.count == 12 + 80 + 2)
    print("PASS: unlinked mentions find each page that names this one, once, with a snippet")
}
unlinkedMentionsTest()

func brushImportReportTest() {
    // Values from a set of parallel pens: three stacked shapes behind a thin nib, flow 0.9.
    let parallel = ["shapeCount": "0.5", "shapeScatter": "0.0", "shapeCountJitter": "0.0", "shapeRandomise": "false",
                    "dynamicsGlazedFlow": "0.9", "grainDepth": "0.607", "renderingMaxTransfer": "true",
                    "textureContrast": "0.22", "blendMode": "0", "dynamicsMix": "0.0", "dynamicsLoad": "0.01",
                    "minOpacity": "0.0", "maxOpacity": "1.0", "paintOpacity": "1.0"]
    precondition(BrushImportReport.procreateStampCount(parallel) == 8 && BrushImportReport.stacksInPlace(parallel))
    precondition(BrushImportReport.procreateFlow(parallel) == 0.9)
    precondition(BrushImportReport.stackedFlow(0.9, count: 8) > 0.9999 && BrushImportReport.stackedFlow(0.5, count: 1) == 0.5)
    precondition(BrushImportReport.procreateGrainDepth(parallel) == "0.607")
    precondition(BrushImportReport.procreateGrainDepth(["textureDepth": "0.3", "grainDepth": "0.9"]) == "0.3")
    // The older key still reads, and the newer one wins.
    precondition(BrushImportReport.procreateFlow(["dynamicsGlazeFlow": "0.4"]) == 0.4)
    precondition(BrushImportReport.procreateFlow(["dynamicsGlazeFlow": "0.4", "dynamicsGlazedFlow": "0.7"]) == 0.7)
    precondition(BrushImportReport.procreateFlow([:]) == 1)
    // Opacity sits between the brush's minimum and maximum.
    let sketch = BrushImportReport.procreateOpacity(["minOpacity": "0.01", "maxOpacity": "0.698", "paintOpacity": "0.77"])
    precondition(abs(sketch - (0.01 + 0.688 * 0.77)) < 1e-9)
    precondition(BrushImportReport.procreateOpacity(parallel) == 1 && BrushImportReport.procreateOpacity(["minOpacity": "0", "maxOpacity": "0", "paintOpacity": "0"]) == 0.05)
    let titles = BrushImportReport.procreate(parallel).map(\.title)
    // Intense glaze is reproduced now (KAN-84); intense blending on its own is still reported.
    precondition(!titles.contains("Rendering mode") && titles.contains("Grain brightness and contrast") && !titles.contains("Wet mixing"))
    precondition(BrushImportReport.procreate(["renderingModulatedTransfer": "true"]).map(\.title) == ["Rendering mode"])
    precondition(!titles.contains("Shape count") && !titles.contains("Blend mode"))
    var scattered = parallel; scattered["shapeScatter"] = "0.4"; scattered["blendMode"] = "1"
    let scatteredTitles = BrushImportReport.procreate(scattered).map(\.title)
    precondition(scatteredTitles.contains("Shape count") && scatteredTitles.contains("Blend mode"))
    precondition(BrushImportReport.procreate(["paintSize": "0.2", "dynamicsPressureHue": "0.0"]).isEmpty)
    precondition(BrushImportReport.procreate(["dynamicsPressureHue": "0.3"]).map(\.title) == ["Colour dynamics"])
    precondition(BrushImportReport.procreate(["dynamicsJitterHue": "0.2"]).map(\.title) == ["Colour dynamics"])
    precondition(BrushImportReport.procreate(["dynamicsJitterSize": "0.2", "dynamicsJitterOpacity": "0.3"]).isEmpty)
    let summary = BrushImportReport.summary([BrushImportReport.procreate(parallel), BrushImportReport.procreate(scattered), []])
    precondition(summary?.hasPrefix("2 brushes use settings") == true && summary?.contains("grain brightness and contrast (2)") == true)
    precondition(BrushImportReport.summary([[], []]) == nil)
    print("PASS: brush import reads current flow and grain keys, stacks shape count, and reports what is not reproduced")
}
brushImportReportTest()

func fillHelpersTest() {
    // A 5×1 strip with the middle pixel set grows one pixel each side.
    let grown = ReferenceFill.grow([0, 0, 255, 0, 0], width: 5, height: 1, by: 1)
    precondition(grown == [0, 255, 255, 255, 0])
    precondition(ReferenceFill.grow([0, 0, 255, 0, 0], width: 5, height: 1, by: 0) == [0, 0, 255, 0, 0])
    let painted = ReferenceFill.paint([255, 0], red: 1, green: 0, blue: 0, alpha: 0.5)
    precondition(painted == [128, 0, 0, 128, 0, 0, 0, 0])
    let base: [UInt8] = [0, 0, 255, 255, 0, 0, 255, 255]
    let over = ReferenceFill.over(painted, base)!
    precondition(Array(over[0..<4]) == [128, 0, 127, 255] && Array(over[4..<8]) == [0, 0, 255, 255])
    precondition(ReferenceFill.over([0, 0, 0, 0], base) == nil)
    print("PASS: fill masks grow under line edges and composite over existing paint")
}
fillHelpersTest()

func vectorNibTest() {
    // A tall, thin tip turned a quarter back lies flat; round tips are not nibs.
    let nib = VectorNib.fromTip(width: 12, height: 266, offset: -Double.pi / 2, followsAzimuth: true)!
    precondition(abs(nib.angle) < 1e-12 && nib.followsAzimuth && abs(nib.thickness - 12.0 / 266) < 1e-12 && nib.valid)
    precondition(VectorNib.fromTip(width: 200, height: 180, offset: 0, followsAzimuth: true) == nil)
    precondition(VectorNib.fromTip(width: 0, height: 10, offset: 0, followsAzimuth: false) == nil)
    precondition(abs(nib.direction(azimuth: 0.5) - 0.5) < 1e-12)
    precondition(!VectorNib(angle: 0, followsAzimuth: false, thickness: 0).valid)
    let flat = VectorNib(angle: 0, followsAzimuth: false, thickness: 0.05)
    func extent(_ samples: [VectorInkSample]) -> (Double, Double, Int) {
        var minY = Double.infinity, maxY = -Double.infinity, minX = Double.infinity, maxX = -Double.infinity, count = 0
        flat.polygons(samples) { q in
            count += 1
            var area = 0.0
            for (a, b) in zip(q, q.dropFirst() + [q[0]]) { area += a.x * b.y - b.x * a.y }
            precondition(area > 0, "every polygon winds the same way")
            for p in q { minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y) }
        }
        return (maxX - minX, maxY - minY, count)
    }
    // Moving across a horizontal nib paints its full width; moving along it leaves a hairline.
    let down = extent((0...10).map { VectorInkSample(x: 50, y: Double($0) * 10, radius: 10) })
    precondition(abs(down.0 - 20) < 1e-9 && down.1 > 100 && down.2 == 11 + 10)
    let across = extent((0...10).map { VectorInkSample(x: Double($0) * 10, y: 50, radius: 10) })
    precondition(abs(across.1 - 1) < 1e-9 && across.2 == 11, "swept area along the nib is empty and skipped")
    // A stroke following the Pencil turns the nib with each sample's azimuth.
    let turning = VectorNib(angle: 0, followsAzimuth: true, thickness: 0.05)
    var tall = 0.0
    turning.polygons([VectorInkSample(x: 0, y: 0, radius: 10, azimuth: Double.pi / 2)]) { q in tall = (q.map(\.y).max() ?? 0) - (q.map(\.y).min() ?? 0) }
    precondition(abs(tall - 20) < 1e-9)
    // Strokes keep the nib through encoding, invalid nibs are refused, and SVG has no round joins.
    var profile = VectorBrushProfile(name: "Parallel", size: 12, opacity: 1, pressureGamma: 1, response: 0.05, pressureEnabled: true, curve: nil)
    profile.nib = flat
    let stroke = VectorInkStroke(samples: (0...5).map { VectorInkSample(x: 10, y: 10 + Double($0) * 5, radius: 6) }, rgba: [0, 0, 0, 1], brushProfile: profile)
    precondition(stroke.valid)
    var bad = stroke; bad.brushProfile?.nib?.thickness = 2
    precondition(!bad.valid)
    let data = try! JSONEncoder().encode(VectorInkArtwork(strokes: [stroke]))
    precondition(try! VectorInkArtwork.decode(data).strokes[0].brushProfile?.nib == flat)
    let old = try! JSONDecoder().decode(VectorBrushProfile.self, from: Data(#"{"name":"Pen","size":3,"opacity":1,"pressureGamma":1,"response":1,"pressureEnabled":true}"#.utf8))
    precondition(old.nib == nil)
    print("PASS: flat vector nibs sweep full width across the nib, a hairline along it, and turn with the Pencil")
}
vectorNibTest()

func liveEraseTest() {
    let a = VectorInkStroke(samples: (0...10).map { VectorInkSample(x: Double($0) * 10, y: 10, radius: 2) }, rgba: [0, 0, 0, 1])
    let b = VectorInkStroke(samples: (0...10).map { VectorInkSample(x: Double($0) * 10, y: 80, radius: 2) }, rgba: [0, 0, 0, 1])
    var art = VectorInkArtwork(strokes: [a, b])
    // Applying an eraser path a segment at a time matches applying it whole, and names what changed.
    let path = [LassoPoint(x: 50, y: 0), LassoPoint(x: 50, y: 20), LassoPoint(x: 52, y: 40)]
    var whole = art; let wholeHit = whole.erase(path: path, radius: 3)
    var hits = Set<UUID>()
    for i in path.indices { hits.formUnion(art.erase(path: Array(path[max(0, i - 1)...i]), radius: 3)) }
    precondition(wholeHit == [a.id] && hits == [a.id])
    precondition(art.strokes.count == whole.strokes.count && art.strokes.count == 3)
    precondition(art.strokes.map { $0.samples.count } == whole.strokes.map { $0.samples.count })
    precondition(art.erase(path: [LassoPoint(x: 500, y: 500)], radius: 3).isEmpty)
    print("PASS: vector erasing applies while the Pencil moves and reports only the strokes it cut")
}
liveEraseTest()

func colorAdjustmentTest() {
    let neutral = ColorAdjustment()
    precondition(!neutral.changed && !neutral.curved)
    precondition(neutral.curvePoints.map { $0.y } == [0, 0.25, 0.5, 0.75, 1])
    var off = neutral; off.gradientStrength = 0.4
    precondition(!off.changed, "a strength with the gradient map off changes nothing")
    off.gradientMap = true
    precondition(off.changed)
    var lifted = neutral; lifted.shadows = 0.5
    precondition(lifted.curved && lifted.changed && lifted.curvePoints[0].y == 0.2 && lifted.curvePoints[4].y == 1)
    var crushed = neutral; crushed.highlights = -0.5; crushed.shadows = 0.5
    let ys = crushed.curvePoints.map { $0.y }
    precondition(zip(ys, ys.dropFirst()).allSatisfy { $0 <= $1 } && ys.allSatisfy { (0...1).contains($0) })
    var hue = neutral; hue.hue = 30
    precondition(hue.changed && !hue.curved)
    print("PASS: colour adjustments are neutral by default and curves keep tones in order")
}
colorAdjustmentTest()

func pageTemplateTest() throws {
    // Placeholders: names in order, no repeats, unknown ones left alone.
    precondition(TemplatePlaceholders.names(in: "{{Book}} – {{date}} {{book}} {{ bad! }} {{Chapter") == ["Book", "date"])
    precondition(TemplatePlaceholders.fill("{{Book}} · {{x}} · {{missing}}", { $0 == "Book" ? "Dune" : ($0 == "x" ? "1" : nil) }) == "Dune · 1 · {{missing}}")
    precondition(TemplatePlaceholders.validName("Page in book") && !TemplatePlaceholders.validName(" Book") && !TemplatePlaceholders.validName("a{b"))
    // Moon: the reference instant is new; half a cycle later is full.
    precondition(MoonPhase.name(at: MoonPhase.reference) == "New moon")
    let full = MoonPhase.reference.addingTimeInterval(MoonPhase.synodicDays / 2 * 86_400)
    precondition(MoonPhase.name(at: full) == "Full moon" && MoonPhase.illumination(at: full) > 0.999)
    precondition(MoonPhase.name(at: MoonPhase.reference.addingTimeInterval(MoonPhase.synodicDays / 4 * 86_400)) == "First quarter")
    // A page with fields becomes a template, then a filled-in page with fresh identities.
    var source = DomainPage()
    source.name = "{{Book}} · {{Chapter}}"
    source.links = [PageAddress(notebookID: UUID(), pageID: UUID())]
    source.bookmarked = true
    source.properties = ["Old": "value"]
    var text = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Chapter}}\n*{{Book}}* · {{moon}} · page {{page}} of {{notebook}}".utf8))
    text.textBox = TextBoxStyle(x: 40, y: 40, width: 400)
    var linked = DomainLayer(name: "Border", kind: .raster)
    linked.assetID = UUID()
    source.layers.append(text)
    source.layers.append(linked)
    source.attachments = [PageAttachment(kind: .note, x: 10, y: 10, width: 100, height: 100, text: "Ask about {{Chapter}}")]
    let template = PageTemplate(name: "Chapter notes", collection: "Books", from: source)
    precondition(template.valid && template.page.links == nil && template.page.bookmarked == nil && template.page.properties == nil)
    precondition(template.fields == ["Book", "Chapter"])
    var previous = DomainPage(); previous.properties = ["book": "Dune", "Mood": "calm"]
    precondition(template.prefill(from: previous) == ["Book": "Dune"])
    let context = TemplateContext(date: full, dateText: "1 Jan", timeText: "9:00", weekdayText: "Monday", pageNumber: 7, notebook: "Reading")
    let page = template.instantiate(context: context, values: ["Book": "Dune", "Chapter": "Arrakis"])
    precondition(page.id != source.id && page.name == "Dune · Arrakis" && page.templateID == template.id)
    precondition(page.properties == ["Book": "Dune", "Chapter": "Arrakis", "Moon": "Full moon"], "fields and the moon it was made under")
    let filled = String(data: page.layers[1].payload!, encoding: .utf8)!
    precondition(filled == "# Arrakis\n*Dune* · Full moon · page 7 of Reading")
    precondition(page.layers.map(\.id) != source.layers.map(\.id) && page.layers[2].assetID == linked.assetID)
    precondition(page.attachments?.first?.text == "Ask about Arrakis" && page.attachments?.first?.id != source.attachments?.first?.id)
    // The page can become a template again with its fields back.
    let again = PageTemplate.restoringFields(in: page, from: template)
    precondition(again.name == source.name && String(data: again.layers[1].payload!, encoding: .utf8) == String(data: text.payload!, encoding: .utf8))
    precondition(again.layers[1].templateText == nil && PageTemplate(name: "Again", collection: "Books", from: again).fields == ["Book", "Chapter"])
    // Empty fields are not stored; properties are validated and searchable.
    let blank = template.instantiate(context: context, values: [:])
    precondition(blank.properties == ["Moon": "Full moon"])
    var document = DomainDocument(title: "Reading", pages: [page])
    try document.validate()
    precondition(document.indexEntries().contains { $0.kind == "Page" && $0.content.contains("Book: Dune") })
    document.pages[0].properties = ["bad{key": "x"]
    do { try document.validate(); fatalError("invalid property key accepted") } catch {}
    // The library keeps one file per template and refuses invalid ones.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("templates-\(UUID().uuidString)")
    let library = TemplateLibrary(folder: folder)
    try library.save(template)
    for starter in StarterTemplates.all { try library.save(starter) }
    precondition(library.load().count == 1 + StarterTemplates.all.count)
    for starter in StarterTemplates.all { try library.save(starter) }
    precondition(library.load().count == 1 + StarterTemplates.all.count, "starters replace themselves")
    precondition(Set(StarterTemplates.all.map(\.collection)) == Set(StarterTemplates.collections))
    precondition(StarterTemplates.all.allSatisfy { $0.valid && $0.page.layers.allSatisfy { $0.textBox?.valid ?? true } })
    precondition(StarterTemplates.all.first { $0.name == "Spell or ritual" }!.fields == ["Working", "Intent"])
    precondition(Set(StarterTemplates.all.map(\.id)).count == StarterTemplates.all.count, "starter ids are unique")
    let standUp = StarterTemplates.all.first { $0.name == "Stand-up" }!
    precondition(standUp.fields == ["Project key"])
    let standUpContext = TemplateContext(date: Date(), dateText: "16 Dec", timeText: "09:00", weekdayText: "Wednesday", pageNumber: 1, notebook: "Work")
    let standUpPage = standUp.instantiate(context: standUpContext, values: ["Project key": "GRI"])
    let standUpTexts = standUpPage.layers.compactMap { $0.payload.flatMap { String(data: $0, encoding: .utf8) } }
    precondition(standUpTexts.contains { $0.contains("- [ ] GRI-") } && standUpPage.properties?["Project key"] == "GRI")
    precondition(standUp.prefill(from: standUpPage) == ["Project key": "GRI"], "the project key carries to the next stand-up")
    precondition(StarterTemplates.all.first { $0.name == "Habit tracker" }!.field("Month").kind == .choice)
    precondition(StarterTemplates.all.filter { $0.collection == "Planning" }.count == 4)
    var unnamed = template; unnamed.name = "  "
    do { try library.save(unnamed); fatalError("unnamed template saved") } catch {}
    try library.delete(template.id)
    precondition(library.load().count == StarterTemplates.all.count)
    try? FileManager.default.removeItem(at: folder)
    print("PASS: page templates fill placeholders, store fields as searchable properties, and keep components linked")
}
try pageTemplateTest()

func templateUpdateTest() throws {
    var source = DomainPage()
    source.paperStyle = "Lined"
    var heading = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Working}}".utf8))
    heading.textBox = TextBoxStyle(x: 40, y: 40, width: 400)
    var moon = DomainLayer(name: "Moon", kind: .raster); moon.assetID = UUID()
    var sigil = DomainLayer(name: "Sigil", kind: .raster); sigil.assetID = UUID()
    source.layers = [heading, moon, sigil]
    let first = PageTemplate(name: "Ritual", collection: "Grimoire", from: source)
    let context = TemplateContext(date: Date(), dateText: "1 Jan", timeText: "9:00", weekdayText: "Monday", pageNumber: 2, notebook: "Shadows")
    var made = first.instantiate(context: context, values: ["Working": "Clarity"])
    precondition(made.layers.map(\.templateLayerID) == first.page.layers.map { Optional($0.id) } && made.templateParts == first.layerIDs)
    // The person writes over the heading, adds ink, and removes the sigil.
    made.layers[0].payload = Data("# Clarity at the full moon".utf8)
    let ink = DomainLayer(name: "Ink", kind: .vectorInk)
    made.layers.append(ink)
    made.layers.removeAll { $0.templateLayerID == sigil.id }
    // The template is redesigned: dotted paper, heading moved, moon dropped, a notes box added.
    var redesigned = PageTemplate.restoringFields(in: made, from: first)
    precondition(redesigned.layers.map(\.id).prefix(2) == [heading.id, moon.id], "layers keep their template identity")
    redesigned.paperStyle = "Dotted"
    redesigned.layers[0].textBox = TextBoxStyle(x: 80, y: 60, width: 500)
    redesigned.layers.removeAll { $0.id == moon.id }
    var notes = DomainLayer(name: "Notes", kind: .text, payload: Data("{{moon}} · {{Working}}".utf8))
    notes.textBox = TextBoxStyle(x: 40, y: 300, width: 400)
    redesigned.layers.insert(notes, at: 1)
    let second = PageTemplate(id: first.id, name: "Ritual", collection: "Grimoire", from: redesigned)
    let updated = second.updating(made, context: context)
    precondition(updated.paperStyle == "Dotted")
    precondition(String(data: updated.layers[0].payload!, encoding: .utf8) == "# Clarity at the full moon", "writing stays")
    precondition(updated.layers[0].textBox == TextBoxStyle(x: 80, y: 60, width: 500), "the box follows the template")
    precondition(!updated.layers.contains { $0.templateLayerID == moon.id }, "a dropped component goes")
    precondition(!updated.layers.contains { $0.templateLayerID == sigil.id }, "a part the person removed stays removed")
    let added = updated.layers.filter { $0.templateLayerID == notes.id }
    precondition(added.count == 1 && added[0].id != notes.id)
    precondition(String(data: added[0].payload!, encoding: .utf8)!.hasSuffix("· Clarity"), "new parts use the page's own values")
    precondition(updated.layers.contains { $0.id == ink.id }, "the person's own layers stay")
    precondition(updated.templateParts == second.layerIDs)
    // Updating twice changes nothing more; other templates leave the page alone.
    precondition(second.updating(updated, context: context) == updated)
    let other = PageTemplate(name: "Other", collection: "Work", from: redesigned)
    precondition(other.updating(made, context: context) == made)
    // The page the template was saved from does not receive its own layers twice.
    var own = made; own.templateID = second.id
    let ownTemplate = PageTemplate(id: second.id, name: "Ritual", collection: "Grimoire", from: PageTemplate.restoringFields(in: own, from: first))
    precondition(ownTemplate.updating(own, context: context).layers.count == own.layers.count)
    print("PASS: pages follow template changes to paper, boxes and components, keeping what was written")
}
try templateUpdateTest()

func readingSplitTest() {
    let book = UUID(), notebook = UUID()
    let original = ReadingSplit(book: book, notebook: notebook, width: 0.45, height: 0.5, below: false)
    var adjusted = original
    adjusted.zoom = 2.25
    for layout in ReadingSplit.Layout.allCases {
        adjusted.apply(layout)
        precondition(ReadingSplit.widths.contains(adjusted.width) && ReadingSplit.heights.contains(adjusted.height))
        precondition(adjusted.zoom == 2.25 && adjusted.width == layout.notesShare)
    }
    let hit = NotebookSearchEntry(notebookID: notebook, pageID: UUID(), notebook: "Diary", page: "Today",
                                  kind: "Text", title: "", content: String(repeating: "🌱\n", count: 180) + "Café by the river")
    let snippet = hit.excerpt(for: "diary cafe")
    precondition(snippet.contains("Café") && !snippet.contains("\n") && snippet.count <= 152)
    adjusted.width = 0.64
    adjusted.height = 0.57
    adjusted.below = true
    let otherBook = ReadingSplit(book: UUID(), notebook: notebook, width: 0.5, height: 0.6, below: false)
    let otherNotes = ReadingSplit(book: book, notebook: UUID(), width: 0.42, height: 0.55, below: true)
    let first = adjusted.saving(to: Data())
    precondition(otherBook.restored(from: first) == otherBook)
    precondition(otherNotes.restored(from: first) == otherNotes)
    let saved = otherNotes.saving(to: otherBook.saving(to: first))
    precondition(original.restored(from: saved) == adjusted)
    let reset = original.saving(to: saved)
    precondition(adjusted.restored(from: reset) == original)
    precondition(original.restored(from: Data([0xff])) == original)
    var bounded = first
    for _ in 0..<64 {
        let pair = ReadingSplit(book: UUID(), notebook: notebook, width: 0.6, height: 0.5, below: false)
        bounded = pair.saving(to: bounded)
    }
    let retained = try! JSONDecoder().decode([ReadingSplit].self, from: bounded)
    precondition(retained.count == 64 && !retained.contains(adjusted), "evict the oldest pair")
    let refreshed = try! JSONDecoder().decode([ReadingSplit].self, from: original.saving(to: reset))
    precondition(refreshed.count == 3 && refreshed.first == original, "move an existing pair to the front without duplicating it")
    print("PASS: independent divider positions and portrait layout per reading pair")
}
readingSplitTest()

func reflowBookTest() throws {
    // HTML: entities, attributes, comments and script bodies.
    let tokens = HTMLScanner.tokens("<!-- c --><p class=\"a\" id=x>Caf&eacute; &amp; tea&#8212;<i>now</i><br/></p><script>if (a<b) {}</script>")
    precondition(tokens.first == .start("p", ["class": "a", "id": "x"], selfClosing: false))
    precondition(tokens.contains(.text("Café & tea—")) && tokens.contains(.start("br", [:], selfClosing: true)))
    precondition(!tokens.contains { if case let .text(t) = $0 { return t.contains("a<b") }; return false }, "script is not text")
    precondition(HTMLScanner.decode("&unknown; &#x41;") == "&unknown; A")

    // EPUB: container, package, spine order, headings, emphasis, quotes, lists and images.
    let files: [String: String] = [
        "META-INF/container.xml": "<?xml version=\"1.0\"?><container><rootfiles><rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>",
        "OEBPS/content.opf": """
        <package><metadata><dc:title>The Silent Hours</dc:title><dc:creator>A. Writer</dc:creator></metadata>
        <manifest><item id="c2" href="text/two.xhtml" media-type="application/xhtml+xml"/>
        <item id="c1" href="text/one%20a.xhtml" media-type="application/xhtml+xml"/>
        <item id="css" href="style.css" media-type="text/css"/></manifest>
        <spine><itemref idref="c1"/><itemref idref="css"/><itemref idref="c2"/></spine></package>
        """,
        "OEBPS/text/one a.xhtml": """
        <html><head><title>Skip me</title><style>p{}</style></head><body>
        <h1>IV · The   Silent
        Hours</h1>
        <p>The old practitioners kept <em>two</em> hands.</p>
        <blockquote><p>Nothing is learned in the hour of the rite.</p></blockquote>
        <ul><li>First</li><li><b>Second</b></li></ul>
        <p><img src="../images/moon.png" alt="Moon"/></p><hr/>
        <p>Line one<br/>line two&nbsp;end</p></body></html>
        """,
        "OEBPS/text/two.xhtml": "<html><body><p>Second chapter text.</p></body></html>",
    ]
    var archive = files.mapValues { Data($0.utf8) }
    archive["OEBPS/images/moon.png"] = Data([0x89, 0x50, 0x4E, 0x47])
    let (book, images) = try EPUBImport.book(title: "file") { archive[$0] }
    precondition(book.title == "The Silent Hours" && book.author == "A. Writer" && book.source == .epub)
    precondition(book.chapters.count == 2 && book.chapters[0].title == "IV · The Silent Hours" && book.chapters[1].blocks.map(\.text) == ["Second chapter text."])
    let blocks = book.chapters[0].blocks
    precondition(blocks[0].kind == .heading && blocks[0].level == 1)
    precondition(blocks[1].text == "The old practitioners kept two hands." && blocks[1].runs.contains { $0.text == "two" && $0.italic == true })
    precondition(blocks[2].kind == .quote && blocks[2].text == "Nothing is learned in the hour of the rite.")
    precondition(blocks[3].kind == .listItem && blocks[3].text == "First" && blocks[3].marker == "•" && blocks[3].level == 1)
    precondition(blocks[4].text == "Second" && blocks[4].runs.last?.bold == true)
    precondition(blocks[5].kind == .image && blocks[5].image == "image1.png" && images["image1.png"]?.count == 4)
    precondition(blocks[6].kind == .separator && blocks[7].text == "Line one\nline two\u{00A0}end")
    precondition(!blocks.contains { $0.text.contains("Skip me") })
    var locked = archive
    locked["META-INF/encryption.xml"] = Data("<encryption><EncryptedData><CipherData><CipherReference URI=\"OEBPS/text/two.xhtml\"/></CipherData></EncryptedData></encryption>".utf8)
    do { _ = try EPUBImport.book(title: "x") { locked[$0] }; fatalError("DRM book accepted") } catch EPUBImport.Failure.protected {}
    var fonts = archive
    fonts["META-INF/encryption.xml"] = Data("<encryption><CipherReference URI=\"fonts/a.otf\"/></encryption>".utf8)
    _ = try EPUBImport.book(title: "x") { fonts[$0] }
    do { _ = try EPUBImport.book(title: "x") { _ in nil }; fatalError("non-EPUB accepted") } catch EPUBImport.Failure.notEPUB {}
    precondition(EPUBImport.resolve("../a/./b.png#x", against: "OEBPS/text") == "OEBPS/a/b.png")

    // Positions and excerpts survive any typography: they point into the text.
    let start = BookPosition(chapter: 0, block: 1, offset: 4), end = BookPosition(chapter: 0, block: 2, offset: 7)
    precondition(book.excerpt(from: end, to: start) == "old practitioners kept two hands.\nNothing")
    precondition(book.clamped(BookPosition(chapter: 0, block: 1, offset: 999))?.offset == blocks[1].text.count && book.clamped(BookPosition(chapter: 9, block: 0, offset: 0)) == nil)

    // PDF: running heads, page numbers, headings, mended words and paragraphs over page breaks.
    func line(_ text: String, _ page: Int, _ y: Double, size: Double = 11, x: Double = 72, width: Double = 450, bold: Bool = false) -> PDFTextLine {
        PDFTextLine(text: text, size: size, bold: bold, x: x, y: y, width: width, page: page, pageWidth: 612, pageHeight: 792)
    }
    var lines: [PDFTextLine] = []
    for page in 0..<4 {
        lines.append(line("THE SILENT HOURS", page, 40, size: 9))
        lines.append(line("\(page + 10)", page, 760, size: 9, x: 300, width: 12))
    }
    lines += [
        line("Chapter One", 0, 100, size: 20, width: 200),
        line("The old practitioners kept their books in two hands, one for what was re-", 0, 140),
        line("ceived and one for what was tried.", 0, 154, width: 220),
        line("A working became knowledge once written twice, first as instruction and", 0, 180, x: 90, width: 432),
        line("then as account, which is why the account was kept on the", 0, 194),
        line("facing page and never merged.", 1, 100, width: 180),
        line("Chapter Two", 2, 100, size: 20, width: 200),
        line("Later copyists merged the two.", 2, 140, width: 200),
        line("Section", 3, 100, size: 14, width: 100, bold: true),
        line("End.", 3, 130, width: 40),
    ]
    let chapters = PDFReflow.chapters(from: lines, title: "Book")
    precondition(chapters.count == 2 && chapters[0].title == "Chapter One" && chapters[1].title == "Chapter Two")
    let first = chapters[0].blocks
    precondition(first.map(\.kind) == [.heading, .paragraph, .paragraph] && first[0].level == 1)
    precondition(first[1].text == "The old practitioners kept their books in two hands, one for what was received and one for what was tried.")
    precondition(first[2].text.hasSuffix("kept on the facing page and never merged.") && first[2].sourcePage == 1)
    precondition(!chapters.flatMap(\.blocks).contains { $0.text.contains("SILENT") || $0.text.contains("10") })
    precondition(chapters[1].blocks.contains { $0.kind == .heading && $0.level == 2 && $0.text == "Section" })
    let reflowed = ReflowBook(title: "Book", source: .pdf, chapters: chapters)
    precondition(reflowed.valid && reflowed.sourcePage(at: BookPosition(chapter: 1, block: 2, offset: 0)) == 4)
    precondition(reflowed.position(forSourcePage: 3) == BookPosition(chapter: 1, block: 0, offset: 0))
    precondition(PDFReflow.isPageNumber("xiv") && PDFReflow.isPageNumber("Page 3 of 10") && !PDFReflow.isPageNumber("Chapter 3"))

    // The library keeps the book, its images and what changes while reading.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("books-\(UUID().uuidString)")
    let library = BookLibrary(folder: folder)
    try library.save(book, images: images, original: Data("%PDF".utf8))
    precondition(library.load(book.id) == book && library.load(UUID()) == nil)
    precondition(library.imageURL(book.id, "image1.png").map { FileManager.default.fileExists(atPath: $0.path) } == true)
    precondition(library.imageURL(book.id, "../book.json") == nil)
    var state = library.state(book.id)
    precondition(state == BookState())
    state.typography = BookTypography(family: "Georgia", size: 22)
    state.annotations = [BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: start, end: end, excerpt: book.excerpt(from: start, to: end), created: Date(timeIntervalSince1970: 1_700_000_000))]
    state.position = end
    try library.saveState(state, for: book.id)
    precondition(library.state(book.id) == state)
    var bad = state; bad.typography?.size = 200
    do { try library.saveState(bad, for: book.id); fatalError("invalid typography saved") } catch {}
    var unnamed = book; unnamed.title = " "
    do { try library.save(unnamed, images: [:]); fatalError("untitled book saved") } catch {}
    try library.delete(book.id)
    precondition(library.load(book.id) == nil)
    try? FileManager.default.removeItem(at: folder)
    print("PASS: EPUB and PDF become reflowable books whose marks point into the text")
}
try reflowBookTest()

func pageIndexTest() throws {
    func ritual(_ name: String, _ properties: [String: String], template: UUID?) -> DomainPage {
        var p = DomainPage(); p.name = name; p.properties = properties; p.templateID = template; return p
    }
    let spell = UUID(), other = UUID()
    let pages = [
        ritual("Clear Speech", ["Element": "Air", "Moon": "First quarter", "Outcome": "Good meeting"], template: spell),
        ritual("Hearth Protection", ["element": "Fire", "Moon": "Waxing gibbous"], template: spell),
        ritual("Meeting notes", ["Element": "Air"], template: other),
        ritual("Full Moon Clarity", ["Element": "Air", "Moon": "Full moon"], template: spell),
        ritual("Seed Blessing", ["Moon": "New moon"], template: spell),
    ]
    var document = DomainDocument(title: "Shadows", pages: pages)
    var query = PageIndexQuery(title: "Workings", templateID: spell, columns: ["Element", "Moon"])
    precondition(query.valid)
    var rows = PageIndex.rows(document, query)
    precondition(rows.map(\.name) == ["Clear Speech", "Hearth Protection", "Full Moon Clarity", "Seed Blessing"], "notebook order, one template")
    precondition(rows[1].values == ["Fire", "Waxing gibbous"] && rows[3].values == ["", "New moon"], "keys match in any case")
    query.conditions = [PageIndexQuery.Condition(key: "Element", match: .equals, value: "air")]
    precondition(PageIndex.rows(document, query).map(\.name) == ["Clear Speech", "Full Moon Clarity"])
    query.conditions = [PageIndexQuery.Condition(key: "Moon", match: .contains, value: "moon")]
    precondition(PageIndex.rows(document, query).map(\.name) == ["Full Moon Clarity", "Seed Blessing"])
    query.conditions = [PageIndexQuery.Condition(key: "Outcome", match: .present)]
    precondition(PageIndex.rows(document, query).map(\.name) == ["Clear Speech"])
    // Sorted, missing values last; grouped in first-seen order.
    query.conditions = []
    query.sortBy = "Element"
    rows = PageIndex.rows(document, query)
    precondition(rows.map(\.name) == ["Clear Speech", "Full Moon Clarity", "Hearth Protection", "Seed Blessing"], "stable sort")
    query.sortBy = nil
    query.groupBy = "Element"
    rows = PageIndex.rows(document, query)
    precondition(rows.map(\.name) == ["Clear Speech", "Full Moon Clarity", "Hearth Protection", "Seed Blessing"])
    let text = PageIndex.text(query, rows: rows)
    precondition(text.hasPrefix("# Workings\n*4 pages*") && text.contains("### Air\n- **Clear Speech** — Air · First quarter"))
    precondition(text.contains("### No Element\n- **Seed Blessing** — New moon"))
    // Without a template or condition an index lists nothing, rather than every page.
    precondition(PageIndex.rows(document, PageIndexQuery(title: "All")).isEmpty)
    // The index page writes its list into one generated text box and keeps everything else.
    query.groupBy = nil
    var index = PageIndex.page(query, in: document)
    precondition(index.indexQuery == query && index.layers.filter { $0.indexText == true }.count == 1 && index.layers.contains { $0.kind == .vectorInk })
    document.pages.append(index)
    try document.validate()
    precondition(PageIndex.rows(document, query, excluding: index.id).count == 4, "index pages are not listed")
    document.pages[0].properties?["Element"] = "Water"
    query.columns = ["Element"]
    index.indexQuery = query
    let refreshed = PageIndex.refreshed(index, in: document)
    let body = String(data: refreshed.layers.first { $0.indexText == true }!.payload!, encoding: .utf8)!
    precondition(body.contains("**Clear Speech** — Water") && refreshed.layers.count == index.layers.count)
    precondition(PageIndex.refreshed(refreshed, in: document) == refreshed)
    precondition(PageIndex.suggestedKeys(document, templateID: spell).first == "Moon")
    var bad = query; bad.columns = ["bad{key"]
    precondition(!bad.valid)
    print("PASS: index pages list pages by template and properties, sorted or grouped, as text on the page")
}
try pageIndexTest()

func librarySpaceTest() {
    let work = UUID(), reading = UUID(), grimoire = UUID(), unlabelled = UUID(), gone = UUID()
    var stored = "{}"
    stored = LibrarySpace.assigning(stored, id: work, to: .work)
    stored = LibrarySpace.assigning(stored, id: reading, to: .reading)
    stored = LibrarySpace.assigning(stored, id: grimoire, to: .grimoire)
    stored = LibrarySpace.assigning(stored, id: unlabelled, to: .work)
    stored = LibrarySpace.assigning(stored, id: unlabelled, to: nil)
    let list = SpaceList()
    let spaces = LibrarySpace.decode(stored, in: list)
    precondition(spaces == [work: .work, reading: .reading, grimoire: .grimoire])
    precondition(LibrarySpace.decode("not json", in: list).isEmpty)
    precondition(LibrarySpace.decode("{\"x\":\"Work\",\"\(work.uuidString)\":\"Garden\"}", in: list).isEmpty)
    let recent = [gone, grimoire, work, reading, unlabelled].map(\.uuidString) + ["junk"]
    let available = [work, reading, grimoire, unlabelled]
    precondition(LibrarySpace.continuing(recent: recent, available: available, spaces: spaces, in: nil) == [grimoire, work, reading])
    precondition(LibrarySpace.continuing(recent: recent, available: available, spaces: spaces, in: .work) == [work])
    precondition(LibrarySpace.continuing(recent: recent, available: available, spaces: spaces, in: .reading, limit: 1) == [reading])
    print("PASS: notebooks carry Work, Reading or Grimoire labels, and Continue follows the chosen space")
}
librarySpaceTest()

func pencilShortcutTest() {
    var dial = PencilDial()
    precondition(dial.update(roll: 0.1) == 0)
    precondition(dial.update(roll: 0.1 + PencilDial.step * 0.9) == 0 && !dial.engaged)
    precondition(dial.update(roll: 0.1 + PencilDial.step * 2.1) == 2 && dial.engaged)
    precondition(dial.update(roll: 0.1) == -2)
    // Rolling through ±180 degrees keeps counting rather than jumping a full turn.
    var wrap = PencilDial()
    _ = wrap.update(roll: .pi - 0.05)
    precondition(wrap.update(roll: -.pi + PencilDial.step + 0.05 - 0.04) == 1)
    precondition(wrap.update(roll: .nan) == 0)
    precondition(abs(PencilDial.delta(from: 3.0, to: -3.0) - (2 * .pi - 6.0)) < 1e-9)
    precondition(PencilFlick.direction(dx: -120, dy: 20, elapsed: 0.2) == 1)
    precondition(PencilFlick.direction(dx: 120, dy: -10, elapsed: 0.3) == -1)
    precondition(PencilFlick.direction(dx: -120, dy: 100, elapsed: 0.2) == 0)
    precondition(PencilFlick.direction(dx: -60, dy: 0, elapsed: 0.2) == 0)
    precondition(PencilFlick.direction(dx: -200, dy: 0, elapsed: 0.9) == 0)
    precondition(PencilQuickMenu.decode("", defaults: PencilContext.read.defaults) == PencilContext.read.defaults)
    let changed = PencilQuickMenu.replacing("", slot: 1, with: .pageCard, defaults: PencilContext.write.defaults)
    precondition(PencilQuickMenu.decode(changed, defaults: PencilContext.write.defaults)[1] == .pageCard)
    precondition(PencilQuickMenu.decode(changed, defaults: PencilContext.write.defaults)[0] == PencilContext.write.defaults[0])
    precondition(PencilContext.draw.defaults == PencilQuickMenu.defaults)
    print("PASS: squeeze-and-roll dial ticks, sideways flicks and squeeze menus per writing, drawing and reading")
}
pencilShortcutTest()

func shortcutStrokeTest() throws {
    func dense(_ p: [SigilPoint]) -> [SigilPoint] {
        var out: [SigilPoint] = []
        for (a, b) in zip(p, p.dropFirst()) {
            for i in 0..<8 { let t = Double(i) / 8; out.append(SigilPoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)) }
        }
        return out + [p[p.count - 1]]
    }
    // Drawn larger, turned a little and slightly wobbly, each shape is still read as itself.
    var seed: UInt64 = 7
    func wobble() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) * 4 - 2 }
    func drawn(_ p: [SigilPoint]) -> [SigilPoint] {
        let a = 0.2
        return dense(p).map { q in
            let x = q.x * 2.2, y = q.y * 2.2
            return SigilPoint(x * cos(a) - y * sin(a) + wobble(), x * sin(a) + y * cos(a) + wobble())
        }
    }
    for kind in ShortcutStroke.allCases {
        for template in kind.templates {
            let result = StrokeMatcher.match(drawn(template))
            precondition(result?.match == .builtIn(kind), "\(kind) read as \(String(describing: result))")
        }
    }
    precondition(StrokeMatcher.match([SigilPoint(0, 0), SigilPoint(2, 1)]) == nil)
    precondition(StrokeMatcher.match([SigilPoint(0, 0), SigilPoint(.nan, 1), SigilPoint(30, 30)]) == nil)
    // A person's sigil: a pentagram, and a sigil drawn like a built-in shape wins over it.
    let star = (0...5).map { i -> SigilPoint in
        let t = -Double.pi / 2 + Double(i) * 4 * Double.pi / 5
        return SigilPoint(50 + 50 * cos(t), 50 + 50 * sin(t))
    }
    let spell = Sigil(name: "Protection", samples: [dense(star)], action: .shortcut(PencilShortcut.templatePage.rawValue))
    let ward = Sigil(name: "Ward", samples: [dense(ShortcutStroke.box.templates[0])], action: .page(PageAddress(notebookID: UUID(), pageID: UUID())))
    precondition(spell.valid && ward.valid)
    precondition(StrokeMatcher.match(drawn(star), sigils: [spell, ward])?.match == .sigil(spell.id))
    precondition(StrokeMatcher.match(drawn(ShortcutStroke.box.templates[0]), sigils: [spell, ward])?.match == .sigil(ward.id))
    precondition(!Sigil(name: " ", samples: [star], action: .shortcut("Undo")).valid)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = SigilLibrary(notebooks: root)
    precondition(library.load().isEmpty)
    try library.save([spell, ward])
    precondition(library.load() == [spell, ward])
    print("PASS: shortcut strokes and sigils are recognised from one Pencil stroke, own sigils first")
}
try shortcutStrokeTest()

func pencilHoverTest() {
    var guides = FlatPencilGuides()
    precondition(!guides.update(altitude: 1.2, time: 0))
    precondition(!guides.update(altitude: 0.3, time: 1.0))
    precondition(!guides.update(altitude: 0.3, time: 1.1))
    precondition(guides.update(altitude: 0.35, time: 1.3))
    // Between flat and upright the guides stay, so they do not flicker.
    precondition(guides.update(altitude: 0.5, time: 1.4))
    precondition(!guides.update(altitude: 0.7, time: 1.5))
    _ = guides.update(altitude: 0.3, time: 2.0)
    precondition(!guides.update(altitude: 0.5, time: 2.4))
    precondition(!guides.update(altitude: 0.3, time: 2.5))
    guides.end()
    precondition(!guides.shown)
    precondition(HoverDepth.opacity(height: 0) == 1 && abs(HoverDepth.opacity(height: 1) - 0.4) < 1e-9)
    precondition(HoverDepth.opacity(height: 5) == HoverDepth.opacity(height: 1) && HoverDepth.opacity(height: .nan) == 1)
    var ticker = SnapTicker()
    let a = [LassoPoint(x: 0, y: 0), LassoPoint(x: 24, y: 0)]
    let b = [LassoPoint(x: 0, y: 0), LassoPoint(x: 48, y: 0)]
    precondition(!ticker.moved(to: SnapTicker.key(a, length: true, direction: false)))
    precondition(!ticker.moved(to: SnapTicker.key(a, length: true, direction: false)))
    precondition(ticker.moved(to: SnapTicker.key(b, length: true, direction: false)))
    precondition(SnapTicker.key(a, length: false, direction: false) == nil)
    ticker.reset()
    let along = [LassoPoint(x: 0, y: 0), LassoPoint(x: 40, y: 0)]
    let turned = [LassoPoint(x: 0, y: 0), LassoPoint(x: 20, y: 34.64)]
    precondition(!ticker.moved(to: SnapTicker.key(along, length: false, direction: true)))
    precondition(!ticker.moved(to: SnapTicker.key([LassoPoint(x: 0, y: 0), LassoPoint(x: 80, y: 0)], length: false, direction: true)))
    precondition(ticker.moved(to: SnapTicker.key(turned, length: false, direction: true)))
    print("PASS: a flat Pencil shows guides, the hover cursor sharpens as it nears, and snaps tick once per step")
}
pencilHoverTest()

func airGestureTest() {
    var dwell = HoverDwell()
    precondition(dwell.update(x: 100, y: 100, time: 0) == .none)
    precondition(dwell.update(x: 102, y: 101, time: 0.2) == .none)
    precondition(dwell.update(x: 103, y: 100, time: 0.4) == .show(x: 100, y: 100))
    precondition(dwell.update(x: 110, y: 100, time: 0.6) == .none)
    precondition(dwell.update(x: 140, y: 100, time: 0.7) == .hide)
    precondition(dwell.update(x: 160, y: 100, time: 0.8) == .none)
    precondition(dwell.end() == .none)

    var air = AirGestureDetector()
    // A sweep to the left held high turns to the next page; the same sweep low (writing) does nothing.
    var got: AirGesture?
    for i in 0...10 { got = air.update(x: 400 - Double(i) * 15, y: 300, height: 0.8, time: Double(i) * 0.02) ?? got }
    precondition(got == .flick(1))
    var low = AirGestureDetector()
    var none: AirGesture?
    for i in 0...10 { none = low.update(x: 400 - Double(i) * 15, y: 300, height: 0.2, time: Double(i) * 0.02) ?? none }
    precondition(none == nil)
    // A slow sweep is not a flick.
    var slow = AirGestureDetector()
    var slowGot: AirGesture?
    for i in 0...30 { slowGot = slow.update(x: 400 - Double(i) * 5, y: 300, height: 0.8, time: Double(i) * 0.05) ?? slowGot }
    precondition(slowGot == nil)
    // A small loop in the air opens quick actions there.
    var loop = AirGestureDetector()
    var circle: AirGesture?
    for i in 0...24 {
        let t = Double(i) / 24 * 2 * .pi
        circle = loop.update(x: 300 + 40 * cos(t), y: 200 + 40 * sin(t), height: 0.7, time: 1 + Double(i) * 0.025) ?? circle
    }
    if case .circle(let x, let y)? = circle { precondition(abs(x - 300) < 2 && abs(y - 200) < 2) } else { preconditionFailure("no circle") }

    let text = "# Rituals\n*3 pages*\n\n- **Clear Speech** — Air\n- **Full Moon Water** — Water\n- **Ward** — Earth"
    let size = 15.0
    let head = IndexHover.lineHeight("# Rituals", size: size) + 2 * IndexHover.lineHeight("", size: size)
    precondition(IndexHover.row(in: text, size: size, y: 1) == nil)
    precondition(IndexHover.row(in: text, size: size, y: head + 2) == 0)
    precondition(IndexHover.row(in: text, size: size, y: head + size * 1.45 + 2) == 1)
    precondition(IndexHover.row(in: text, size: size, y: head + size * 1.45 * 3 + 2) == nil)
    precondition(abs(IndexHover.height(of: text, size: size) - (head + size * 1.45 * 3)) < 1e-9)
    print("PASS: hover dwell previews, air flicks and loops held high, and index rows under the tip")
}
airGestureTest()

func bookSearchTest() {
    func paragraph(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
    let book = ReflowBook(title: "Herbal", source: .epub, chapters: [
        BookChapter(title: "Mugwort", blocks: [paragraph("Mugwort is gathered at the full moon. The Moon governs it."), paragraph("Dreams follow.")]),
        BookChapter(title: "Rosemary", blocks: [paragraph("Rosemary for remembrance; no moons here, only the moön of old spelling.")]),
    ])
    let hits = BookSearch.hits(in: book, for: " moon ")
    precondition(hits.count == 4, "\(hits.count)")
    precondition(hits[0].start == BookPosition(chapter: 0, block: 0, offset: 32) && hits[0].end.offset == 36)
    precondition(hits[0].match == "moon" && hits[1].match == "Moon" && hits[3].match == "moön")
    precondition(hits[2].chapterTitle == "Rosemary" && !hits[2].before.hasPrefix("…") && hits[3].before.hasPrefix("…"))
    precondition(book.excerpt(from: hits[1].start, to: hits[1].end) == "Moon")
    precondition(BookSearch.hits(in: book, for: "m").isEmpty)
    precondition(BookSearch.hits(in: book, for: "moon", limit: 2).count == 2)
    precondition(BookSearch.hits(in: book, for: "thyme").isEmpty)
    print("PASS: search inside a book ignores case and accents and gives positions the reader opens at")
}
bookSearchTest()

func originalMarksTest() {
    let pages: [(page: Int, text: String)] = [
        (4, "Mugwort is laid under the pillow for dreams of the\nmoon. Rose-\nmary keeps"),
        (5, "the house; Café blends call for\nthyme and sage.")
    ]
    // Same page, across a line break, with the case changed.
    let one = PDFTextMatch.spans(of: "dreams of the Moon", in: pages)
    precondition(one.count == 1 && one[0].page == 4)
    let text4 = pages[0].text as NSString
    precondition(text4.substring(with: NSRange(location: one[0].location, length: one[0].length)) == "dreams of the\nmoon")
    // A hyphen at the line end and a page turn.
    let two = PDFTextMatch.spans(of: "Rosemary keeps the house", in: pages)
    precondition(two.count == 2 && two[0].page == 4 && two[1].page == 5)
    precondition(text4.substring(with: NSRange(location: two[0].location, length: two[0].length)) == "Rose-\nmary keeps")
    precondition((pages[1].text as NSString).substring(with: NSRange(location: two[1].location, length: two[1].length)) == "the house")
    // Accents are ignored, and UTF-16 offsets are used.
    let three = PDFTextMatch.spans(of: "cafe blends", in: pages)
    precondition(three.count == 1 && (pages[1].text as NSString).substring(with: NSRange(location: three[0].location, length: three[0].length)) == "Café blends")
    precondition(PDFTextMatch.spans(of: "lavender", in: pages).isEmpty)
    precondition(PDFTextMatch.spans(of: "—", in: pages).isEmpty)
    print("PASS: highlights from the reflowed text are found again on the original pages")
}
originalMarksTest()

func bookBackupTest() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("grimoire-book-backup-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    let notebooks = root.appendingPathComponent("Notebooks"), restored = root.appendingPathComponent("Restored")
    let empty = root.appendingPathComponent("Empty")
    try fm.createDirectory(at: notebooks, withIntermediateDirectories: true)
    let library = BookLibrary(notebooks: notebooks)
    let book = ReflowBook(title: "Herbal", source: .pdf, chapters: [
        BookChapter(title: "Mugwort", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Gathered at the full moon.")])])])
    try library.save(book, images: ["plate.png": Data([1, 2, 3])], original: Data("%PDF-1.4".utf8))
    var state = BookState()
    state.position = BookPosition(chapter: 0, block: 0, offset: 4)
    try library.saveState(state, for: book.id)
    // A folder that is not a book is left out.
    try fm.createDirectory(at: library.folder.appendingPathComponent("not-a-book"), withIntermediateDirectories: true)
    let fonts = notebooks.appendingPathComponent("fonts")
    try fm.createDirectory(at: fonts, withIntermediateDirectories: true)
    try Data([0, 1, 0, 0]).write(to: fonts.appendingPathComponent("Hand.ttf"))
    try Data("notes".utf8).write(to: fonts.appendingPathComponent("readme.txt"))

    let backup = root.appendingPathComponent("Backup")
    try PortableBackup.make(at: backup, notebooks: notebooks, archives: empty, brushes: empty)
    precondition(fm.fileExists(atPath: backup.appendingPathComponent("Books/\(book.id.uuidString)/original.pdf").path))
    precondition(!fm.fileExists(atPath: backup.appendingPathComponent("Books/not-a-book").path))
    precondition(!fm.fileExists(atPath: backup.appendingPathComponent("Fonts/readme.txt").path))

    let report = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A"), brushes: root.appendingPathComponent("B"))
    precondition(report.contains("0 failed") && report.contains("2 imported"), report)
    let back = BookLibrary(notebooks: restored)
    precondition(back.load(book.id) == book && back.state(book.id) == state)
    precondition((try? Data(contentsOf: back.imageURL(book.id, "plate.png")!)) == Data([1, 2, 3]))
    precondition(fm.fileExists(atPath: back.originalURL(book.id).path))
    precondition(fm.fileExists(atPath: restored.appendingPathComponent("fonts/Hand.ttf").path))
    // Restoring again keeps what is there.
    let again = try PortableBackup.restore(from: backup, notebooks: restored, archives: root.appendingPathComponent("A"), brushes: root.appendingPathComponent("B"))
    precondition(again.contains("0 failed") && again.contains("2 existing items skipped"), again)
    // A half-restored book folder is cleared at the next launch.
    try fm.createDirectory(at: back.folder.appendingPathComponent(PortableBackup.stagePrefix + "x"), withIntermediateDirectories: true)
    precondition(PortableBackup.removeAbandonedStages(notebooks: restored) == 1)
    print("PASS: portable backups carry books, their reading state and imported fonts")
}
try bookBackupTest()

func notebookBookTest() throws {
    var document = DomainDocument()
    var first = DomainPage(); first.pdfBackground = Data("%PDF-a".utf8)
    let notes = DomainPage()
    var second = DomainPage(); second.pdfBackground = Data("%PDF-b".utf8)
    document.pages = [first, notes, second]
    precondition(NotebookBook.pdfPages(document) == [first.id, second.id])
    precondition(NotebookBook.sourcePage(of: second.id, in: document) == 2)
    precondition(NotebookBook.sourcePage(of: notes.id, in: document) == nil)
    precondition(NotebookBook.page(forSourcePage: 1, in: document) == first.id)
    precondition(NotebookBook.page(forSourcePage: 3, in: document) == nil)
    let book = UUID()
    try DomainCommand.setBook(book).apply(to: &document)
    precondition(document.bookID == book)
    try DomainCommand.setBook(nil).apply(to: &document)
    precondition(document.bookID == nil)
    print("PASS: a PDF notebook maps its PDF pages to the pages of its reflowed book")
}
try notebookBookTest()

func templateFieldTypesTest() throws {
    precondition(TemplateField.choices(from: " Tarot, Runes\nrunes\n\n Pendulum ") == ["Tarot", "Runes", "Pendulum"])
    precondition(TemplateField(kind: .choice, choices: []).valid == false)
    precondition(TemplateField(kind: .choice, choices: [" Tarot"]).valid == false)
    precondition(TemplateField(kind: .longText).valid)
    var page = DomainPage()
    var box = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Question}} · {{Method}} · {{date}}\n{{Reading}}".utf8))
    box.textBox = TextBoxStyle(x: 40, y: 40, width: 400, size: 18, face: .serif)
    page.layers = [box]
    let types: [String: TemplateField] = [
        "method": TemplateField(kind: .choice, choices: ["Tarot", "Runes"]),
        "Reading": TemplateField(kind: .longText, choices: ["dropped"]),
        "Question": TemplateField(kind: .text),
        "Gone": TemplateField(kind: .longText),
    ]
    let template = PageTemplate(name: "Divination", collection: "Grimoire", from: page, fieldTypes: types)
    // Kept under the field's own spelling; plain text, unknown fields and stray choices are dropped.
    precondition(template.fieldTypes == ["Method": TemplateField(kind: .choice, choices: ["Tarot", "Runes"]),
                                         "Reading": TemplateField(kind: .longText)], "\(String(describing: template.fieldTypes))")
    precondition(template.field("METHOD").kind == .choice && template.field("Question").kind == .text && template.valid)
    let data = try JSONEncoder().encode(template)
    let decoded = try JSONDecoder().decode(PageTemplate.self, from: data)
    precondition(decoded == template)
    // Templates saved before field types decode as all text.
    var legacy = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    legacy.removeValue(forKey: "fieldTypes")
    let old = try JSONDecoder().decode(PageTemplate.self, from: JSONSerialization.data(withJSONObject: legacy))
    precondition(old.fieldTypes == nil && old.field("Method").kind == .text)
    let made = template.instantiate(context: TemplateContext(date: Date(), dateText: "1 May", timeText: "", weekdayText: "", pageNumber: 1, notebook: ""),
                                    values: ["Method": "Runes", "Reading": "Line one\nLine two"])
    precondition(made.properties?["Method"] == "Runes" && made.properties?["Reading"] == "Line one\nLine two")
    precondition(StarterTemplates.all.allSatisfy(\.valid))
    precondition(StarterTemplates.all.contains { $0.field("Method").choices?.contains("Tarot") == true })
    print("PASS: template fields can be a line, a longer text or a choice")
}
try templateFieldTypesTest()

func templateEditingTest() throws {
    var source = DomainPage()
    source.name = "{{Working}}"
    var heading = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Working}}\n{{Method}}".utf8))
    heading.textBox = TextBoxStyle(x: 40, y: 40, width: 400, size: 20, face: .serif)
    source.layers = [heading]
    let template = PageTemplate(name: "Ritual", collection: "Grimoire", from: source,
                                fieldTypes: ["Method": TemplateField(kind: .choice, choices: ["Candle", "Cord"])])
    let made = template.instantiate(context: TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: 1, notebook: ""),
                                    values: ["Working": "Protection"])
    // The page to edit keeps the template's placeholders and layer identities.
    var editing = template.editingPage()
    precondition(editing.id != template.page.id && editing.name == "{{Working}}" && editing.templateID == nil)
    precondition(editing.layers.map(\.id) == template.page.layers.map(\.id))
    let scaffold = DomainLayer.vectorInk()
    editing.layers.append(scaffold)
    // The person moves the heading and adds a box; the untouched writing layer is dropped on save.
    editing.layers[0].textBox?.y = 90
    var added = DomainLayer(name: "Moon", kind: .text, payload: Data("{{moon}}".utf8))
    added.textBox = TextBoxStyle(x: 40, y: 200, width: 300, size: 14, face: .serif)
    editing.layers.insert(added, at: 1)
    let saved = template.edited(from: editing, dropping: [scaffold])
    precondition(saved.id == template.id && saved.page.id == template.page.id && saved.name == "Ritual" && saved.valid)
    precondition(saved.page.layers.count == 2 && saved.page.layers[0].textBox?.y == 90)
    precondition(saved.field("Method").kind == .choice)
    // A writing layer written on is kept.
    var written = scaffold
    written.name = "Ink used"
    editing.layers[2] = written
    precondition(template.edited(from: editing, dropping: [scaffold]).page.layers.count == 3)
    // Pages made before follow the edit: the heading moves, the new box arrives filled in.
    let updated = saved.updating(made, context: TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: 1, notebook: ""))
    precondition(updated.layers.first { $0.templateLayerID == heading.id }?.textBox?.y == 90)
    precondition(updated.layers.contains { $0.templateLayerID == added.id })
    // Removing a field drops its type.
    editing.layers[0].payload = Data("# {{Working}}".utf8)
    precondition(template.edited(from: editing).fieldTypes == nil)
    print("PASS: a template's own page can be edited and saved back over it")
}
try templateEditingTest()

func templatePreviewTest() {
    var source = DomainPage()
    source.name = "{{Working}} · {{moon}}"
    var heading = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Working}}\n{{weekday}}".utf8))
    heading.textBox = TextBoxStyle(x: 40, y: 40, width: 400, size: 20, face: .serif)
    let ink = DomainLayer.vectorInk()
    source.layers = [heading, ink]
    let template = PageTemplate(name: "Ritual", collection: "Grimoire", from: source)
    let context = TemplateContext(date: Date(timeIntervalSince1970: 0), dateText: "1 January", timeText: "", weekdayText: "Thursday", pageNumber: 1, notebook: "")
    let preview = template.preview(context: context)
    precondition(preview.id == template.page.id && preview.layers.map(\.id) == template.page.layers.map(\.id))
    precondition(preview.layers[0].payload == Data("# Working\nThursday".utf8) && preview.layers[1] == ink)
    precondition(preview.name.hasPrefix("Working · ") && !preview.name.contains("{{"))
    // The same template and day give the same page, so its drawn image is reused.
    precondition(template.preview(context: context) == preview)
    print("PASS: template thumbnails draw the page with fields showing their names")
}
templatePreviewTest()

func templateUpdateEverywhereTest() throws {
    var source = DomainPage()
    var heading = DomainLayer(name: "Heading", kind: .text, payload: Data("# {{Working}}".utf8))
    heading.textBox = TextBoxStyle(x: 40, y: 40, width: 400, size: 20, face: .serif)
    source.layers = [heading]
    let template = PageTemplate(name: "Ritual", collection: "Grimoire", from: source)
    let context: (Int) -> TemplateContext = { TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: $0, notebook: "") }
    let made = template.instantiate(context: context(1), values: ["Working": "Warding"])
    var document = DomainDocument()
    document.pages = [DomainPage(), made]
    precondition(TemplateUpdate.changedPages(template, in: document, context: context).isEmpty)
    var editing = template.editingPage()
    editing.layers[0].textBox?.size = 26
    let restyled = template.edited(from: editing)
    let changed = TemplateUpdate.changedPages(restyled, in: document, context: context)
    precondition(changed.count == 1 && changed[0].id == made.id)
    let saved = TemplateUpdate.updated(document, with: changed)
    precondition(saved.revision == document.revision + 1 && TemplateUpdate.updated(saved, with: []).revision == saved.revision)
    precondition(saved.pages[0] == document.pages[0] && saved.pages[1].layers[0].textBox?.size == 26)
    precondition(saved.pages[1].layers[0].payload == Data("# Warding".utf8))
    precondition(TemplateUpdate.changedPages(restyled, in: saved, context: context).isEmpty)
    print("PASS: pages made from a template can be brought up to date in any notebook")
}
try templateUpdateEverywhereTest()

func bezierPathTest() {
    func near(_ a: LassoPoint, _ b: LassoPoint, _ e: Double = 0.001) -> Bool { hypot(a.x - b.x, a.y - b.y) <= e }
    // Placing with the Pen: tap, then tap and drag.
    var path = BezierPath()
    path.append(LassoPoint(x: 0, y: 0))
    path.append(LassoPoint(x: 100, y: 0))
    path.pull(1, toward: LassoPoint(x: 130, y: 30))
    precondition(path.anchors[1].smooth && near(path.anchors[1].inHandle!, LassoPoint(x: 70, y: -30)))
    path.append(LassoPoint(x: 200, y: 0))
    precondition(path.segmentCount == 2 && near(path.point(on: 0, at: 0), LassoPoint(x: 0, y: 0)) && near(path.point(on: 1, at: 1), LassoPoint(x: 200, y: 0)))
    // A smooth anchor keeps its handles in line; a corner does not.
    path.moveHandle(1, out: true, to: LassoPoint(x: 100, y: 50))
    let mirrored = path.anchors[1].inHandle!
    precondition(abs(mirrored.x - 100) < 0.001 && mirrored.y < 0 && abs(hypot(mirrored.x - 100, mirrored.y) - hypot(30, 30)) < 0.001)
    path.toggleSmooth(1)
    path.moveHandle(1, out: true, to: LassoPoint(x: 140, y: 0))
    precondition(near(path.anchors[1].inHandle!, mirrored))
    // Moving an anchor carries its handles.
    path.moveAnchor(1, to: LassoPoint(x: 110, y: 10))
    precondition(near(path.anchors[1].outHandle!, LassoPoint(x: 150, y: 10)) && near(path.anchors[1].inHandle!, LassoPoint(x: mirrored.x + 10, y: mirrored.y + 10)))
    // Splitting keeps the shape.
    let before = (0...10).map { path.point(on: 0, at: Double($0) / 10) }
    let index = path.insertAnchor(segment: 0, at: 0.5)
    precondition(index == 1 && path.anchors.count == 4)
    let firstHalf = (0...10).map { path.point(on: 0, at: Double($0) / 10) }
    // De Casteljau: the first half at t is the old curve at t / 2.
    precondition(near(firstHalf[10], before[5]) && near(firstHalf[4], before[2]) && near(firstHalf[0], before[0]))
    // Straight segments split straight.
    var line = BezierPath(anchors: [BezierAnchor(point: LassoPoint(x: 0, y: 0)), BezierAnchor(point: LassoPoint(x: 10, y: 0))])
    line.insertAnchor(segment: 0, at: 0.5)
    precondition(line.anchors[1] == BezierAnchor(point: LassoPoint(x: 5, y: 0)))
    // Finding handles before anchors before segments.
    precondition(path.hit(path.anchors[2].outHandle!, tolerance: 4) == .handle(2, out: true))
    precondition(path.hit(LassoPoint(x: 0, y: 1), tolerance: 4) == .anchor(0))
    if case .segment(let s, _)? = path.hit(path.point(on: 3 - 1, at: 0.5), tolerance: 2) { precondition(s == 2) } else { preconditionFailure("segment") }
    precondition(path.hit(LassoPoint(x: 500, y: 500), tolerance: 4) == nil)
    // Round trip through ink: the stroke draws the same curve.
    let stroke = path.stroke(radius: 1.5, rgba: [0, 0, 0, 1])!
    precondition(stroke.valid && stroke.curveFit == true && stroke.samples.count == 4 && stroke.handles?.count == 3)
    let back = BezierPath(stroke: stroke)!
    precondition(back.anchors.count == 4 && !back.closed)
    for s in 0..<3 { for k in 0...4 { precondition(near(back.point(on: s, at: Double(k) / 4), path.point(on: s, at: Double(k) / 4))) } }
    precondition(back.anchors[2].smooth == path.anchors[2].smooth)
    // A closed path keeps its closing segment.
    var ring = BezierPath(anchors: [LassoPoint(x: 0, y: 0), LassoPoint(x: 50, y: 0), LassoPoint(x: 25, y: 40)].map { BezierAnchor(point: $0) }, closed: true)
    ring.toggleSmooth(2)
    let closedStroke = ring.stroke(radius: 1, rgba: [0, 0, 0, 1])!
    precondition(closedStroke.samples.count == 4 && closedStroke.samples.first!.point == closedStroke.samples.last!.point)
    let ringBack = BezierPath(stroke: closedStroke)!
    precondition(ringBack.closed && ringBack.anchors.count == 3 && ringBack.anchors[2].smooth)
    ring.removeAnchor(0)
    precondition(!ring.closed && ring.anchors.count == 2)
    // A freehand stroke becomes a few anchors that stay close to it.
    let wave = (0...400).map { i -> VectorInkSample in
        let x = Double(i)
        return VectorInkSample(x: x, y: 30 * sin(x / 40), radius: 2)
    }
    let freehand = VectorInkStroke(samples: wave, rgba: [0, 0, 0, 1])
    let simple = BezierPath.simplified(freehand, tolerance: 1.5)!
    precondition(simple.anchors.count >= 4 && simple.anchors.count < 40 && !simple.closed, "\(simple.anchors.count)")
    precondition(simple.anchors.dropFirst().dropLast().allSatisfy(\.smooth))
    let curve = simple.polyline(steps: 16)
    for p in curve { precondition(abs(p.y - 30 * sin(p.x / 40)) < 6, "\(p)") }
    print("PASS: Bézier paths place, bend, split, find and round-trip through ink")
}
bezierPathTest()

func precisionGridTest() {
    func near(_ a: LassoPoint, _ b: LassoPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < 0.001 }
    var grid = PrecisionGrid(kind: .square, spacing: 10, origin: LassoPoint(x: 5, y: 5))
    precondition(near(grid.snap(LassoPoint(x: 17, y: 23)), LassoPoint(x: 15, y: 25)))
    precondition(grid.path(for: [LassoPoint(x: 6, y: 4), LassoPoint(x: 30, y: 31), LassoPoint(x: 44, y: 46)]) == [LassoPoint(x: 5, y: 5), LassoPoint(x: 45, y: 45)])
    grid.angle = .pi / 4
    let turned = grid.snap(LassoPoint(x: 5 + 7.2, y: 5 + 7.0))
    precondition(near(turned, LassoPoint(x: 5 + 10 * cos(.pi / 4), y: 5 + 10 * sin(.pi / 4))))
    // Triangles: every crossing is a whole spacing from its neighbours.
    grid = PrecisionGrid(kind: .triangle, spacing: 10, origin: LassoPoint(x: 0, y: 0))
    let t = grid.snap(LassoPoint(x: 4, y: 8))
    precondition(near(t, LassoPoint(x: 5, y: 10 * 3.0.squareRoot() / 2)), "\(t)")
    // Polar: rings and spokes.
    grid = PrecisionGrid(kind: .polar, spacing: 20, origin: LassoPoint(x: 100, y: 100), divisions: 8)
    let p = grid.snap(LassoPoint(x: 100 + 38, y: 100 + 3))
    precondition(near(p, LassoPoint(x: 140, y: 100)))
    precondition(near(grid.snap(LassoPoint(x: 102, y: 99)), LassoPoint(x: 100, y: 100)))
    // An arc along a ring, the way the stroke went.
    let arc = grid.path(for: [LassoPoint(x: 140, y: 100), LassoPoint(x: 100 + 28, y: 100 + 28), LassoPoint(x: 100, y: 140)])
    precondition(arc.count > 8 && near(arc.first!, LassoPoint(x: 140, y: 100)) && near(arc.last!, LassoPoint(x: 100, y: 140)))
    precondition(arc.allSatisfy { abs(hypot($0.x - 100, $0.y - 100) - 40) < 0.001 } && arc.allSatisfy { $0.y >= 99.999 })
    let other = grid.path(for: [LassoPoint(x: 140, y: 100), LassoPoint(x: 100 - 28, y: 100 - 28), LassoPoint(x: 100, y: 140)])
    precondition(other.contains { $0.y < 90 })
    // A straight stroke between rings stays straight.
    precondition(grid.path(for: [LassoPoint(x: 120, y: 100), LassoPoint(x: 130, y: 100), LassoPoint(x: 160, y: 100)]).count == 2)
    precondition(!grid.lines(width: 200, height: 200).isEmpty && PrecisionGrid(spacing: 1).lines(width: 10, height: 10).isEmpty)
    print("PASS: square, triangle and polar grids snap to their crossings and rings")
}
precisionGridTest()

func curveEditingOnPageTest() throws {
    var page = DomainPage()
    let wave = (0...200).map { VectorInkSample(x: 50 + Double($0), y: 100 + 20 * sin(Double($0) / 30), radius: 2) }
    let freehand = VectorInkStroke(samples: wave, rgba: [0.2, 0.1, 0.4, 1])
    let layerID = try page.appendGuidedInk([freehand], layerName: "Ink")
    precondition(page.vectorStroke(near: LassoPoint(x: 500, y: 500), tolerance: 6) == nil)
    let found = page.vectorStroke(near: LassoPoint(x: 150, y: 100 + 20 * sin(100.0 / 30) + 5), tolerance: 6)
    precondition(found?.layer == layerID && found?.stroke.id == freehand.id)
    var curve = BezierPath(stroke: found!.stroke) ?? BezierPath.simplified(found!.stroke, tolerance: 1.5)!
    precondition(curve.anchors.count < 40)
    curve.moveAnchor(0, to: LassoPoint(x: 40, y: 90))
    let edited = curve.stroke(radius: 2, rgba: freehand.rgba, id: freehand.id)!
    try page.replaceVectorStroke(edited, in: layerID)
    let ink = try VectorInkArtwork.decode(page.layers.first { $0.id == layerID }!.payload)
    precondition(ink.strokes.count == 1 && ink.strokes[0] == edited)
    precondition(page.removingVectorStroke(edited.id, in: layerID).vectorStroke(near: LassoPoint(x: 40, y: 90), tolerance: 6) == nil)
    var missing = edited; missing.id = UUID()
    do { try page.replaceVectorStroke(missing, in: layerID); preconditionFailure("replaced a stroke that is not there") } catch {}
    print("PASS: a stroke on the page can be found, edited as a curve and put back")
}
try curveEditingOnPageTest()

func spacesAndSafetyCopiesTest() throws {
    // A notebook carries its space, through a save and a backup's summary.
    var document = DomainDocument()
    try DomainCommand.setSpace("Grimoire").apply(to: &document)
    precondition(document.space == "Grimoire" && NotebookSummary(document).space == "Grimoire")
    do { try DomainCommand.setSpace("").apply(to: &document); preconditionFailure("empty space") } catch {}
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("grimoire-safety-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let package = DomainPackage(root: root.appendingPathComponent(document.id.uuidString + ".grimoire"))
    try package.save(document)
    let loaded = try package.load(), summary = try package.summary()
    precondition(loaded.space == "Grimoire" && summary.space == "Grimoire")
    // Spaces in notebooks are adopted only where this iPad has none.
    let other = UUID(), third = UUID()
    let stored = LibrarySpace.encode([other: .work])
    let list = SpaceList()
    let adopted = LibrarySpace.decode(LibrarySpace.adopting(stored, from: [document.id: "Grimoire", other: "Reading", third: "Nonsense"], in: list), in: list)
    precondition(adopted == [document.id: .grimoire, other: .work])
    precondition(LibrarySpace.adopting(stored, from: [other: "Reading"], in: list) == stored)

    // Safety copies put a notebook back as it was.
    let copies = NotebookSafetyCopies(notebooks: root)
    let run = try copies.begin()
    try copies.copy(document.id, into: run)
    var changed = try package.load()
    changed.title = "Changed"
    changed.revision += 1
    try package.save(changed)
    let changedTitle = try package.load().title
    precondition(changedTitle == "Changed")
    precondition(copies.notebooks(in: run) == [document.id])
    let skipped = try copies.restore(from: run, skipping: [document.id])
    let restored = try copies.restore(from: run)
    let back = try DomainPackage(root: root.appendingPathComponent(document.id.uuidString + ".grimoire")).load()
    precondition(skipped == 0 && restored == 1 && back.title == document.title)
    // Only the newest runs are kept, and the Library does not list them as notebooks.
    for i in 1...4 { _ = try copies.begin(at: Date(timeIntervalSince1970: Double(i))) }
    precondition(copies.prune() == 2)
    let names = try fm.contentsOfDirectory(atPath: root.path)
    precondition(names.filter { UUID(uuidString: ($0 as NSString).deletingPathExtension) != nil } == [document.id.uuidString + ".grimoire"])
    print("PASS: notebooks keep their space, and changes across the Library keep safety copies")
}
try spacesAndSafetyCopiesTest()

func templateEditRecoveryTest() {
    let notebook = UUID(), other = UUID(), page = UUID()
    let record = TemplateEditRecord(templateID: UUID(), notebookID: notebook, pageID: page,
                                    scaffold: [DomainLayer(name: "Writing", kind: .vectorInk)])
    precondition(TemplateEditRecord.decode(record.encoded) == record)
    precondition(TemplateEditRecord.decode("") == nil && TemplateEditRecord.decode("{") == nil)
    precondition(TemplateEditRecord.resume(record, openNotebook: notebook, notebooks: [notebook], pages: [page], templateExists: true) == .resume)
    precondition(TemplateEditRecord.resume(record, openNotebook: notebook, notebooks: [notebook], pages: [], templateExists: true) == .abandon)
    precondition(TemplateEditRecord.resume(record, openNotebook: notebook, notebooks: [notebook], pages: [page], templateExists: false) == .abandon)
    precondition(TemplateEditRecord.resume(record, openNotebook: other, notebooks: [notebook, other], pages: [], templateExists: true) == .elsewhere)
    precondition(TemplateEditRecord.resume(record, openNotebook: other, notebooks: [other], pages: [], templateExists: true) == .abandon)
    print("PASS: a template edit survives quitting and switching notebooks")
}
templateEditRecoveryTest()

func originalSelectionTest() {
    let book = ReflowBook(title: "Herbal", source: .pdf, chapters: [
        BookChapter(title: "One", blocks: [
            BookBlock(kind: .paragraph, runs: [BookRun(text: "Mugwort is gathered at the full moon.")], sourcePage: 1),
            BookBlock(kind: .paragraph, runs: [BookRun(text: "It brings dreams of the sea.")]),
        ]),
        BookChapter(title: "Two", blocks: [
            BookBlock(kind: .paragraph, runs: [BookRun(text: "Rosemary keeps the house; rosemary keeps the mind.")], sourcePage: 5),
        ]),
    ])
    // A selection on the PDF breaks lines and hyphenates; only letters and digits count.
    let one = book.range(of: "full\nmoon. It brings dre-\nams", onSourcePage: 1)
    precondition(one?.start == BookPosition(chapter: 0, block: 0, offset: 27))
    precondition(one?.end == BookPosition(chapter: 0, block: 1, offset: 16))
    precondition(book.excerpt(from: one!.start, to: one!.end) == "full moon.\nIt brings dreams")
    // The nearest match to the page, then a wider stretch.
    let two = book.range(of: "keeps the mind", onSourcePage: 5)
    precondition(two.map { book.excerpt(from: $0.start, to: $0.end) } == "keeps the mind")
    precondition(book.range(of: "keeps the mind", onSourcePage: 2) != nil)
    precondition(book.range(of: "keeps the mind", onSourcePage: 40) == nil)
    precondition(book.range(of: "x", onSourcePage: 1) == nil)
    print("PASS: text chosen on an original page is found in the reflowed book")
}
originalSelectionTest()

func curvePressureTest() {
    // A pen curve keeps a width and pressure per anchor through ink and back.
    var path = BezierPath(anchors: [LassoPoint(x: 0, y: 0), LassoPoint(x: 40, y: 0), LassoPoint(x: 80, y: 0)].map { BezierAnchor(point: $0) })
    path.anchors[0].width = 0.5
    path.anchors[2].width = 1.5
    path.anchors[1].pressure = 0.4
    let stroke = path.stroke(radius: 2, rgba: [0, 0, 0, 1])!
    precondition(stroke.samples.map(\.radius) == [1, 2, 3])
    precondition(stroke.samples.map(\.pressure) == [1, 0.4, 1])
    let back = BezierPath(stroke: stroke)!
    precondition(back.anchors.map(\.width) == [0.5, 1, 1.5] && back.anchors[1].pressure == 0.4)
    // Splitting a segment blends the widths either side.
    var split = path
    let index = split.insertAnchor(segment: 1, at: 0.5)!
    precondition(abs(split.anchors[index].width! - 1.25) < 0.0001)
    // An even curve stays even.
    let even = BezierPath(anchors: path.anchors.map { BezierAnchor(point: $0.point) })
    precondition(BezierPath(stroke: even.stroke(radius: 2, rgba: [0, 0, 0, 1])!)!.anchors.allSatisfy { $0.width == nil && $0.pressure == nil })
    // Widths are kept to a sane range.
    var wild = path
    wild.anchors[0].width = 100
    precondition(wild.stroke(radius: 1, rgba: [0, 0, 0, 1])!.samples[0].radius == BezierAnchor.widthRange.upperBound)
    // A freehand stroke that swells keeps its swell when it becomes a curve.
    let swell = (0...200).map { i -> VectorInkSample in
        let x = Double(i)
        return VectorInkSample(x: x, y: 0, radius: 1 + 3 * sin(x / 200 * .pi), pressure: 0.2 + 0.6 * sin(x / 200 * .pi))
    }
    let freehand = VectorInkStroke(samples: swell, rgba: [0, 0, 0, 1])
    let simple = BezierPath.simplified(freehand, tolerance: 1.5)!
    precondition(simple.anchors.count >= 3 && simple.anchors.count < 30 && simple.anchors.allSatisfy { $0.width != nil && $0.pressure != nil }, "\(simple.anchors.count)")
    precondition(simple.anchors.contains { $0.width! > 1.2 })
    let base = BezierPath.baseRadius(swell.map(\.radius))
    let ends = simple.stroke(radius: base, rgba: [0, 0, 0, 1])!
    precondition(abs(ends.samples.first!.radius - 1) < 0.05 && abs(ends.samples.last!.radius - 1) < 0.05, "\(ends.samples.map(\.radius))")
    precondition(ends.samples.contains { $0.radius > 3.5 }, "\(ends.samples.map(\.radius))")
    print("PASS: curves keep a width and pressure at each point")
}
curvePressureTest()

func loopOnTransformedLayerTest() {
    var page = DomainPage(width: 200, height: 100, printDPI: nil)
    var child = DomainLayer(name: "Ink", kind: .vectorInk)
    child.transform = LayerTransform(x: 0, y: 0, scale: 2, rotation: 0)
    var group = DomainLayer(name: "Group", kind: .group)
    group.transform = LayerTransform(x: 30, y: -10, scale: 1, rotation: 90)
    group.children = [child]
    let plain = DomainLayer(name: "Plain", kind: .vectorInk)
    page.layers = [plain, group]
    func near(_ a: LassoPoint, _ b: LassoPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < 0.0001 }
    // Untransformed layers see page points unchanged.
    let p = LassoPoint(x: 120, y: 70)
    precondition(near(page.layerPoints([p], for: plain.id)[0], p))
    // A local point drawn through the chain comes back to where it started.
    let center = LassoPoint(x: 100, y: 50)
    let local = LassoPoint(x: 110, y: 40)
    let onPage = group.transform!.page(child.transform!.page(local, center: center), center: center)
    precondition(near(page.layerPoints([onPage], for: child.id)[0], local))
    // Turned 90° and moved: the page point straight below the moved centre is to the left in the group.
    let groupLocal = page.layerPoints([LassoPoint(x: 130, y: 60)], for: group.id)[0]
    precondition(near(groupLocal, LassoPoint(x: 120, y: 50)), "\(groupLocal)")
    precondition(page.transformChain(to: UUID()) == nil)
    print("PASS: a loop selects on moved, turned and scaled layers")
}
loopOnTransformedLayerTest()

func indexRowByLineTest() {
    let text = "# Rituals\n\n- Full moon, a long name that wraps\n- New moon\nnote\n- Dark moon"
    precondition(IndexHover.row(in: text, line: 0) == nil)
    precondition(IndexHover.row(in: text, line: 2) == 0)
    precondition(IndexHover.row(in: text, line: 3) == 1)
    precondition(IndexHover.row(in: text, line: 4) == nil)
    precondition(IndexHover.row(in: text, line: 5) == 2)
    precondition(IndexHover.row(in: text, line: 6) == nil && IndexHover.row(in: text, line: -1) == nil)
    print("PASS: index rows are found by the line under the tip")
}
indexRowByLineTest()

func gridPaperTest() {
    precondition(GridPaper.lines(style: "Ruled", spacing: 20, width: 100, height: 100).isEmpty)
    precondition(GridPaper.lines(style: nil, spacing: 20, width: 100, height: 100).isEmpty)
    let triangle = GridPaper.lines(style: "Triangle", spacing: 20, width: 200, height: 100)
    precondition(!triangle.isEmpty && triangle.allSatisfy { $0.count == 2 })
    let polar = GridPaper.lines(style: "Polar", spacing: 20, width: 200, height: 100)
    // Rings around the page centre, then twelve spokes from it.
    let spokes = polar.filter { $0.count == 2 }
    precondition(spokes.count == GridPaper.polarSpokes && spokes.allSatisfy { $0[0] == LassoPoint(x: 100, y: 50) })
    precondition(polar.count > spokes.count)
    precondition(GridPaper.style(for: .square) == "Grid" && GridPaper.style(for: .polar) == "Polar")
    print("PASS: triangle and polar grids can be a page's paper")
}
gridPaperTest()

func libraryBookSearchTest() throws {
    func book(_ title: String, _ text: String) -> ReflowBook {
        ReflowBook(title: title, source: .epub, chapters: [BookChapter(title: "One", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: text)])])])
    }
    let herbal = book("Herbal", "Mugwort for dreams. Mugwort for travel. Mugwort by the door. Mugwort at the moon.")
    let stones = book("Stones", "Moonstone and mugwort.")
    let tides = book("Tides", "Nothing here.")
    let results = BookSearch.library([stones, tides, herbal], for: "MUGWORT", perBook: 3)
    precondition(results.map(\.title) == ["Herbal", "Stones"] && results[0].total == 4 && results[0].hits.count == 3)
    precondition(BookSearch.library([herbal], for: "m").isEmpty)
    // The Library lists the books on disk, not stray folders.
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("grimoire-books-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    let library = BookLibrary(notebooks: root)
    try library.save(herbal, images: [:])
    try fm.createDirectory(at: library.folder.appendingPathComponent(UUID().uuidString), withIntermediateDirectories: true)
    precondition(library.ids() == [herbal.id])
    // A reading notebook's summary names its book.
    var document = DomainDocument()
    document.bookID = herbal.id
    precondition(NotebookSummary(document).bookID == herbal.id)
    print("PASS: the Library searches inside every book")
}
try libraryBookSearchTest()

func pencilSensitivityTest() {
    let tuned = PencilSensitivity()
    precondition(abs(tuned.dialStep - .pi / 12) < 1e-12 && tuned.sweepDistance == 90 && tuned.airSweepDistance == 120)
    precondition(abs(tuned.loopTurn - 1.7 * .pi) < 1e-12 && abs(tuned.shapeThreshold - 0.78) < 1e-12)
    var keen = PencilSensitivity(); keen.dial = 1; keen.sweep = 1; keen.shapes = 1
    precondition(abs(keen.dialStep - .pi / 24) < 1e-12 && keen.sweepDistance == 45 && abs(keen.shapeThreshold - 0.68) < 1e-12)
    var strict = PencilSensitivity(); strict.airSweep = 0; strict.airLoop = 0
    precondition(strict.airSweepDistance == 240 && strict.loopTurn > tuned.loopTurn)
    var odd = PencilSensitivity(); odd.dial = .nan; odd.sweep = 7
    precondition(abs(odd.dialStep - .pi / 12) < 1e-12 && odd.sweepDistance == 45)
    precondition(PencilSensitivity.decode(keen.encoded) == keen && PencilSensitivity.decode("") == PencilSensitivity())
    // The gestures follow the setting.
    let saved = PencilSensitivity.current
    PencilSensitivity.current = keen
    precondition(PencilFlick.direction(dx: -50, dy: 0, elapsed: 0.1) == 1)
    PencilSensitivity.current = saved
    precondition(PencilFlick.direction(dx: -50, dy: 0, elapsed: 0.1) == 0)
    // A near miss still has a closest shape, below the threshold.
    let scribble = (0..<40).map { SigilPoint(Double($0 * 7 % 23) * 4, Double($0 * 5 % 17) * 4) }
    if let near = StrokeMatcher.closest(scribble), near.score < StrokeMatcher.threshold {
        precondition(StrokeMatcher.match(scribble) == nil)
    }
    print("PASS: each Pencil gesture has its own sensitivity")
}
pencilSensitivityTest()

func moonCalendarTest() {
    func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        return c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    func near(_ a: Date, _ b: Date, minutes: Double) -> Bool { abs(a.timeIntervalSince(b)) <= minutes * 60 }
    // Published times: new moon 6 Jan 2000 18:14, full moon 24 Feb 2024 12:30, new moon 29 Jan 2025 12:36 UTC.
    precondition(near(LunarPhase.date(.new, cycle: 0), utc(2000, 1, 6, 18, 14), minutes: 5))
    let full = LunarPhase.phases(from: utc(2024, 2, 20, 0, 0), to: utc(2024, 2, 28, 0, 0)).first { $0.phase == .full }
    precondition(full.map { near($0.date, utc(2024, 2, 24, 12, 30), minutes: 5) } == true)
    let new = LunarPhase.phases(from: utc(2025, 1, 25, 0, 0), to: utc(2025, 2, 2, 0, 0)).filter { $0.phase == .new }
    precondition(new.count == 1 && near(new[0].date, utc(2025, 1, 29, 12, 36), minutes: 5))
    // Equinoxes and solstices of 2026: 20 Mar 14:46, 21 Jun 08:24, 23 Sep 00:05, 21 Dec 20:50 UTC.
    precondition(near(SabbatCalendar.season(0, year: 2026), utc(2026, 3, 20, 14, 46), minutes: 15))
    precondition(near(SabbatCalendar.season(3, year: 2026), utc(2026, 12, 21, 20, 50), minutes: 15))
    var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
    let north = SabbatCalendar.days(year: 2026, hemisphere: .northern, calendar: calendar)
    let south = SabbatCalendar.days(year: 2026, hemisphere: .southern, calendar: calendar)
    precondition(north.count == 8 && south.count == 8 && north.map(\.sabbat).first == .imbolc)
    precondition(north.first { $0.sabbat == .samhain }?.day == utc(2026, 10, 31, 0, 0))
    precondition(south.first { $0.sabbat == .samhain }?.day == utc(2026, 4, 30, 0, 0))
    precondition(south.first { $0.sabbat == .yule }?.day == utc(2026, 6, 21, 0, 0))
    // A month: every day, the full moon on its day, the sabbat and the pages made that day.
    func made(_ when: Date) -> DatedPage {
        DatedPage(address: PageAddress(notebookID: UUID(), pageID: UUID()), notebookTitle: "Diary", name: "Page", number: 1, created: when)
    }
    let page = made(utc(2024, 2, 24, 9, 0))
    let month = MoonCalendar.month(containing: utc(2024, 2, 10, 0, 0), hemisphere: .northern, calendar: calendar,
                                   pages: [page, made(utc(2024, 3, 1, 9, 0))])
    precondition(month.count == 29)
    let fullDay = month.first { $0.principal == .full }
    precondition(fullDay?.day == utc(2024, 2, 24, 0, 0) && fullDay?.pages == [page] && fullDay!.illumination > 0.98)
    precondition(month.first?.sabbat == .imbolc && month.filter { $0.sabbat != nil }.count == 1)
    precondition(month.filter { $0.principal != nil }.count >= 3)
    let afterFull = month.first { $0.day == utc(2024, 2, 26, 0, 0) }
    precondition(afterFull?.phaseName == "Waning gibbous" && afterFull?.waxing == false)
    precondition(MoonCalendar.symbol("Full moon") == "moonphase.full.moon")
    // Day names never step back through the cycle (E17): the day before first quarter in
    // December 2026 was called "waxing gibbous". Over two years, each day is the same stretch
    // as the day before or a step or two on.
    let cycleOrder = MoonPhase.names
    var previous: Int? = nil
    for monthIndex in 0..<24 {
        let start = utc(2026 + monthIndex / 12, monthIndex % 12 + 1, 1, 0, 0)
        for day in MoonCalendar.month(containing: start, hemisphere: .northern, calendar: calendar, pages: []) {
            guard let index = cycleOrder.firstIndex(of: day.phaseName) else { preconditionFailure(day.phaseName) }
            if let previous {
                let step = (index - previous + 8) % 8
                precondition(step <= 2, "\(day.day): \(cycleOrder[previous]) then \(day.phaseName)")
            }
            previous = index
        }
    }
    // New pages are dated as the app adds them; dated ones keep their day.
    let old = utc(2020, 1, 1, 0, 0)
    var dated = DomainPage(); dated.created = old
    let commands = DomainCommand.dating([.addPage(DomainPage()), .insertPage(dated, after: UUID()), .selectPage(UUID())], at: utc(2026, 1, 1, 0, 0))
    if case .addPage(let a) = commands[0], case .insertPage(let b, _) = commands[1] {
        precondition(a.created == utc(2026, 1, 1, 0, 0) && b.created == old)
    } else { preconditionFailure("dating") }
    print("PASS: the moon calendar times phases, places the sabbats for either hemisphere and finds each day's pages")
}
moonCalendarTest()

func correspondenceTablesTest() throws {
    let starters = CorrespondenceStarter.tables
    precondition(starters.count == 4 && starters.allSatisfy(\.valid))
    precondition(Set(starters.flatMap { $0.entries.map(\.id) }).count == starters.reduce(0) { $0 + $1.entries.count })
    let herbs = starters[0]
    precondition(herbs.entry(named: "  lavender ")?.value("planet") == "Mercury")
    precondition(herbs.search("sleep").count >= 3 && herbs.search("").count == herbs.entries.count)
    var odd = CorrespondenceTable(name: "Odd", columns: ["Note"])
    odd.entries = [CorrespondenceEntry(name: "A, b", values: ["Note": "says \"hi\""])]
    precondition(odd.csv == "Name,Note\n\"A, b\",\"says \"\"hi\"\"\"")
    precondition(!CorrespondenceTable(name: "Dup", columns: ["X", "x"]).valid)
    precondition(!CorrespondenceTable(name: " ", columns: []).valid)
    // A page naming an herb shows the herb's planet as an index column, and can be chosen by table.
    var document = DomainDocument()
    document.pages[0].properties = ["Herb": "Rosemary"]
    var other = DomainPage(); other.properties = ["Herb": "Nettle"]
    document.pages.append(other)
    let saved = Correspondences.current
    Correspondences.current = starters
    defer { Correspondences.current = saved }
    precondition(Correspondences.lookup("Herb › Planet", in: document.pages[0]) == .some("Sun"))
    precondition(Correspondences.lookup("Herb › Planet", in: other) == .some(nil))
    precondition(Correspondences.lookup("Herb", in: other) == .none)
    var query = PageIndexQuery(title: "Herbs")
    query.conditions = [.init(key: "Herb", match: .inTable, value: herbs.id.uuidString)]
    query.columns = ["Herb", PageIndexQuery.tableColumn("Herb", "Planet")]
    precondition(query.valid && PageIndexQuery.validColumn("Herb › Planet") && !PageIndexQuery.validColumn("Herb › "))
    let rows = PageIndex.rows(document, query)
    precondition(rows.count == 1 && rows[0].values == ["Rosemary", "Sun"])
    precondition(PageIndex.text(query, rows: rows).contains("Herb is in Herbs"))
    // A choice field can take its choices from a table, after its own.
    let field = TemplateField(kind: .choice, choices: ["Other herb"], table: herbs.id)
    precondition(field.valid && TemplateField(kind: .choice, choices: nil, table: herbs.id).valid)
    let offered = field.offered(tables: starters)
    precondition(offered.first == "Other herb" && offered.contains("Basil") && offered.count == herbs.entries.count + 1)
    precondition(TemplateField(kind: .choice, choices: ["Basil"], table: herbs.id).offered(tables: starters).filter { $0 == "Basil" }.count == 1)
    // The library starts with the starters, then keeps what was saved.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = CorrespondenceLibrary(notebooks: root)
    precondition(library.load() == starters)
    var mine = starters
    mine[0].entries[0].pages = [PageAddress(notebookID: document.id, pageID: document.pages[0].id)]
    mine.append(CorrespondenceTable(name: "Runes", columns: ["Meaning"], entries: [CorrespondenceEntry(name: "Fehu", values: ["Meaning": "Wealth"])]))
    try library.save(mine)
    precondition(library.load() == mine)
    var bad = mine; bad[4].columns = ["", ""]
    var refused = false
    do { try library.save(bad) } catch { refused = true }
    precondition(refused && library.load() == mine)
    print("PASS: correspondence tables feed index columns, table conditions and choice fields, and save beside the notebooks")
}
try correspondenceTablesTest()

func sacredGeometryTest() {
    // Every planetary square holds 1 to n² once and every line adds up to its sum.
    for planet in PlanetarySquare.allCases {
        let n = planet.order, rows = planet.numbers
        precondition(rows.count == n && rows.allSatisfy { $0.count == n } && rows.flatMap { $0 }.sorted() == Array(1...(n * n)))
        let columns = (0..<n).map { c in rows.map { $0[c] } }
        let diagonal = (0..<n).map { rows[$0][$0] }
        let opposite = (0..<n).map { rows[$0][n - 1 - $0] }
        let lines = rows + columns + [diagonal, opposite]
        precondition(lines.allSatisfy { $0.reduce(0, +) == planet.magicSum })
    }
    precondition(PlanetarySquare.saturn.magicSum == 15 && PlanetarySquare.moon.magicSum == 369)
    let c = LassoPoint(x: 300, y: 400)
    func distance(_ p: LassoPoint) -> Double { hypot(p.x - c.x, p.y - c.y) }
    func strokes(_ d: SacredDrawing) -> Bool { d.paths.allSatisfy { $0.stroke(radius: 1, rgba: [0, 0, 0, 1]) != nil } }
    // A circle's quarter arcs stay on the circle.
    let circle = SacredGeometry.circle(c, 100)
    precondition(circle.closed && circle.anchors.count == 4 && circle.polyline().allSatisfy { abs(distance($0) - 100) < 0.05 })
    let hexagon = SacredGeometry.drawing(SacredOptions(figure: .polygon, sides: 6, circled: true), center: c, radius: 100)
    precondition(hexagon.paths.count == 2 && hexagon.paths[0].anchors.count == 6 && hexagon.paths[0].closed)
    precondition(hexagon.paths[0].anchors.allSatisfy { abs(distance($0.point) - 100) < 1e-9 } && abs(hexagon.paths[0].anchors[0].point.y - 300) < 1e-9)
    let pentagram = SacredGeometry.star(c, 100, points: 5, step: 2)
    precondition(pentagram.count == 1 && pentagram[0].anchors.count == 5)
    let hexagram = SacredGeometry.star(c, 100, points: 6, step: 2)
    precondition(hexagram.count == 2 && hexagram.allSatisfy { $0.anchors.count == 3 })
    precondition(SacredGeometry.star(c, 100, points: 7, step: 3).count == 1 && SacredOptions.steps(for: 7) == [2, 3] && SacredOptions.steps(for: 4).isEmpty)
    // The vesica, seed and flower stay within the figure's radius.
    for (figure, count) in [(SacredFigure.vesica, 2), (.seed, 8), (.flower, 20)] {
        let d = SacredGeometry.drawing(SacredOptions(figure: figure), center: c, radius: 120)
        precondition(d.paths.count == count && d.labels.isEmpty && strokes(d))
        precondition(d.paths.flatMap { $0.polyline() }.allSatisfy { distance($0) <= 120.1 })
    }
    precondition(SacredGeometry.lattice(c, 10, rings: 2).count == 19 && SacredGeometry.lattice(c, 10, rings: 2)[0] == c)
    // Letters become numbers that fit the square: L 12 → 3, U 21 → 3, N 14 → 5, A 1.
    precondition(SacredGeometry.number("L", cells: 9) == 3 && SacredGeometry.number("é", cells: 9) == 5 && SacredGeometry.number("Z", cells: 81) == 26)
    precondition(SacredGeometry.number("7", cells: 9) == nil && SacredGeometry.number("Z", cells: 9) == 8)
    let luna = SacredGeometry.drawing(SacredOptions(figure: .square, planet: .saturn, word: "Luna", showGuide: true), center: c, radius: 90)
    precondition(luna.labels.count == 9 && luna.labels.contains { $0.text == "5" && $0.center == c } && strokes(luna))
    // Grid: the outline and two lines each way, then the sigil: start circle, line through 3, 5, 1, end bar.
    precondition(luna.paths.count == 5 + 3)
    let route = luna.paths[6]
    precondition(!route.closed && route.anchors.map(\.point) == [LassoPoint(x: 240, y: 400), c, LassoPoint(x: 300, y: 460)])
    precondition(luna.paths[5].closed && luna.paths[5].anchors.count == 4 && luna.paths[7].anchors.count == 2)
    let bare = SacredGeometry.drawing(SacredOptions(figure: .square, planet: .moon, word: "Grimoire", showGuide: false), center: c, radius: 90)
    precondition(bare.labels.isEmpty && bare.paths.count == 3 && strokes(bare))
    // The letter wheel holds the alphabet once, inside its radius, and traces words over it.
    let wheel = SacredGeometry.drawing(SacredOptions(figure: .wheel, word: "Moon"), center: c, radius: 150)
    precondition(wheel.labels.count == 26 && Set(wheel.labels.map(\.text)).count == 26 && strokes(wheel))
    precondition(wheel.labels.allSatisfy { distance($0.center) < 150 } && wheel.paths.count == 4 + 3)
    precondition(SacredGeometry.wheelPoint("m", c, 150) == SacredGeometry.wheelPoint("M", c, 150) && SacredGeometry.wheelPoint("?", c, 150) == nil)
    precondition(wheel.paths[5].anchors.count == 3) // M, O, N: the second O repeats and is drawn once
    precondition(SacredGeometry.drawing(SacredOptions(figure: .wheel, word: ""), center: c, radius: 150).paths.count == 4)
    var page = DomainPage()
    let ink = luna.paths.compactMap { $0.stroke(radius: 1.2, rgba: [0.1, 0.1, 0.2, 1]) }
    let layer = try? page.appendGuidedInk(ink, layerName: "Figures")
    precondition(layer != nil && page.layers.last?.name == "Figures")
    print("PASS: sacred geometry draws polygons, stars, circles of life, planetary squares and sigils as curves")
}
sacredGeometryTest()

func workAndReadingTest() throws {
    // Checkboxes in both styles, ticked or not; empty boxes and index pages are left out.
    precondition(ActionItems.parse("  - [ ] Call Sam")! == (false, "Call Sam") && ActionItems.parse("☑ Sent")! == (true, "Sent"))
    precondition(ActionItems.parse("- not a box") == nil && ActionItems.parse("* [X] done")?.done == true)
    precondition(ActionItems.toggled("  - [ ] Call Sam") == "  - [x] Call Sam" && ActionItems.toggled("- [X] a") == "- [ ] a")
    precondition(ActionItems.toggled("☐ Buy candles") == "☑ Buy candles" && ActionItems.toggled("☒ x") == "☐ x" && ActionItems.toggled("plain") == nil)
    var document = DomainDocument()
    document.title = "Work"
    var meeting = DomainPage(); meeting.name = "Standup"
    var notes = DomainLayer(name: "Actions", kind: .text, payload: Data("## Actions\n- [ ] Call Sam\n- [x] Book room\n- [ ] ".utf8))
    let notesID = notes.id
    var group = DomainLayer(name: "Group", kind: .group)
    group.children = [DomainLayer(name: "Box", kind: .text, payload: Data("☐ Order ink".utf8))]
    notes.textBox = nil
    meeting.layers = [notes, group]
    var index = DomainPage(); index.indexQuery = PageIndexQuery(title: "All"); index.layers = [DomainLayer(name: "I", kind: .text, payload: Data("- [ ] echo".utf8))]
    document.pages = [meeting, index]
    let items = ActionItems.items(in: document)
    precondition(items.map(\.text) == ["Call Sam", "Book room", "Order ink"] && items.map(\.done) == [false, true, false])
    precondition(items[0].line == 1 && items[0].layerID == notesID && items[0].pageName == "Standup" && items[0].notebookTitle == "Work")
    precondition(Set(items.map(\.id)).count == 3)
    // Ticking on the actions list changes that line of the page, and nothing else.
    guard let ticked = ActionItems.toggling(items[0], in: document) else { preconditionFailure("tick") }
    let text = ticked.layers[0].payload.flatMap { String(data: $0, encoding: .utf8) }
    precondition(text == "## Actions\n- [x] Call Sam\n- [x] Book room\n- [ ] ")
    guard let nested = ActionItems.toggling(items[2], in: document) else { preconditionFailure("nested") }
    precondition(nested.layers[1].children[0].payload == Data("☑ Order ink".utf8))
    var stale = document; stale.pages[0] = ticked
    precondition(ActionItems.toggling(items[0], in: stale) == nil)
    // The weekly review: the week's pages from every notebook, open actions everywhere, the moons.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2
    func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
    document.pages[0].created = utc(2024, 2, 21)
    var other = DomainDocument(); other.title = "Grimoire"
    other.pages[0].name = "Full moon ritual"; other.pages[0].created = utc(2024, 2, 24, 21)
    var older = DomainPage(); older.created = utc(2024, 2, 10); other.pages.append(older)
    let week = WeeklyReviewBuilder.week(containing: utc(2024, 2, 22), calendar: calendar)
    precondition(week.start == utc(2024, 2, 19, 0) && week.duration == 7 * 86_400)
    let review = WeeklyReviewBuilder.review(week: week, documents: [document, other], hemisphere: .northern, calendar: calendar)
    precondition(review.pages.map(\.name) == ["Standup", "Full moon ritual"] && review.openActions.count == 2 && review.doneActions == 1)
    precondition(review.days.count == 7 && review.days.contains { $0.principal == .full })
    let reviewText = WeeklyReviewBuilder.text(review, calendar: calendar)
    precondition(reviewText.hasPrefix("# Week of 19 February 2024") && reviewText.contains("Sat 24 Feb — Full moon"))
    precondition(reviewText.contains("- **Full moon ritual** — Grimoire · Sat 24 Feb") && reviewText.contains("- Call Sam — *Standup*"))
    precondition(!reviewText.contains("[ ]"))
    // A month boundary: the week of 26 Feb 2024 runs into March.
    let split = WeeklyReviewBuilder.review(week: WeeklyReviewBuilder.week(containing: utc(2024, 2, 28), calendar: calendar),
                                           documents: [], hemisphere: .northern, calendar: calendar)
    precondition(split.days.count == 7 && split.days.last?.day == utc(2024, 3, 3, 0))
    // A book's highlights in reading order, as Markdown and as notes pages.
    func paragraph(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
    var book = ReflowBook(title: "Herbal", author: "A. Herbalist", source: .epub, chapters: [
        BookChapter(title: "Mugwort", blocks: [paragraph("Mugwort is gathered at the full moon."), paragraph("Dreams follow.")]),
        BookChapter(title: "Rosemary", blocks: [paragraph("Rosemary for remembrance.")]),
    ])
    book.chapters[1].blocks[0].sourcePage = 12
    let at = { (c: Int, b: Int, o: Int) in BookPosition(chapter: c, block: b, offset: o) }
    let marks = [
        BookAnnotation(style: .highlight, colorHex: "#DCC8EC", start: at(1, 0, 0), end: at(1, 0, 8), excerpt: "Rosemary", created: Date()),
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 0, 0), end: at(0, 0, 7), excerpt: "Mugwort", created: Date()),
        BookAnnotation(style: .underline, colorHex: "#F3E2A6", start: at(0, 1, 0), end: at(0, 1, 6), excerpt: "Dreams\nfollow", created: Date()),
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 1, 0), end: at(0, 1, 0), excerpt: "  ", created: Date()),
    ]
    let entries = BookNotesExport.entries(book: book, annotations: marks, quoteColor: "#dcc8ec")
    precondition(entries.map(\.kind) == [.highlight, .underline, .quote] && entries[2].sourcePage == 12 && entries[0].chapterTitle == "Mugwort")
    let markdown = BookNotesExport.markdown(book: book, entries: entries)
    precondition(markdown.hasPrefix("# Herbal\n*A. Herbalist*\n\n1 highlight · 1 underline · 1 quote\n\n## Mugwort\n\n> Mugwort\n"))
    precondition(markdown.contains("> Dreams\n> follow\n> — Underline") && markdown.contains("## Rosemary\n\n> Rosemary\n> — Quote, p. 12"))
    let pages = BookNotesExport.notePages(book: book, entries: entries, perPage: 2)
    precondition(pages.count == 2 && pages[0].hasPrefix("# Herbal\n*A. Herbalist · 1 highlight") && pages[1].hasPrefix("# Herbal (continued)"))
    precondition(pages[0].contains("- “Dreams follow” *underline*") && pages[1].contains("- “Rosemary” *quote, p. 12*"))
    precondition(BookNotesExport.notePages(book: book, entries: []).count == 1)
    // Progress is measured in characters through the whole book.
    let progress = BookProgress(book)
    let total = 37 + 14 + 25
    precondition(progress.total == total && progress.fraction(at: at(0, 0, 0), in: book) == 0)
    precondition(abs(progress.fraction(at: at(1, 0, 0), in: book) - Double(51) / Double(total)) < 1e-9)
    precondition(progress.fraction(at: at(1, 0, 999), in: book) == 1 && progress.fraction(at: at(5, 0, 0), in: book) == 0)
    precondition(BookProgress.label(0.421) == "42% read" && BookProgress.label(0.99) == "Finished")
    var state = BookState(); state.progress = 0.5
    let decoded = try JSONDecoder().decode(BookState.self, from: JSONEncoder().encode(state))
    // A state saved before E12 has no progress.
    let blank = try JSONDecoder().decode(BookState.self, from: Data("{\"annotations\":[]}".utf8))
    precondition(decoded.progress == 0.5 && blank.progress == nil)
    print("PASS: actions gather from every notebook and tick on their page; the weekly review, highlights export and reading progress add up")
}
try workAndReadingTest()

func readingExperienceTest() throws {
    // EPUB: note references, links inside the book and to the web, numbered and nested lists,
    // tables with a heading row, small capitals and footnote bodies.
    let files: [String: String] = [
        "META-INF/container.xml": "<container><rootfiles><rootfile full-path=\"OEBPS/content.opf\"/></rootfiles></container>",
        "OEBPS/content.opf": """
        <package><metadata><dc:title>Notes</dc:title></metadata><manifest>
        <item id="a" href="one.xhtml" media-type="application/xhtml+xml"/><item id="b" href="two.xhtml" media-type="application/xhtml+xml"/>
        <item id="n" href="notes.xhtml" media-type="application/xhtml+xml"/></manifest>
        <spine><itemref idref="a"/><itemref idref="b"/><itemref idref="n"/></spine></package>
        """,
        "OEBPS/one.xhtml": """
        <html><body><h1>One</h1>
        <p>Text<a epub:type="noteref" href="notes.xhtml#n1"><sup>1</sup></a> and <a href="two.xhtml#s2">see two</a> and <a href="https://example.com/x">web</a><a href="gone.xhtml#x"><sup>2</sup></a>.</p>
        <ol start="3"><li>Third</li><li><p>Fourth</p><ul><li>Inner</li></ul></li></ol>
        <table><thead><tr><th>Herb</th> <th>Planet</th></tr></thead>
        <tr><td><p>Rose</p></td> <td>Venus</td></tr><tr><td></td><td>Alone</td></tr></table>
        <p><span class="smallcaps">Anno</span> Domini</p></body></html>
        """,
        "OEBPS/two.xhtml": "<html><body><h1>Two</h1><p>Intro.</p><h2 id=\"s2\">Section two</h2><p>Body.</p><h3>Deeper</h3><p>More.</p></body></html>",
        "OEBPS/notes.xhtml": "<html><body><aside epub:type=\"footnote\" id=\"n1\"><p>The note text.</p></aside></body></html>",
    ]
    let (book, _) = try EPUBImport.book(title: "x") { files.mapValues { Data($0.utf8) }[$0] }
    precondition(book.chapters.count == 3)
    let one = book.chapters[0].blocks
    let runs = one[1].runs
    precondition(one[1].text == "Text1 and see two and web2.")
    let ref = runs.first { $0.text == "1" }
    precondition(ref?.noteRef == true && ref?.superscript == true && ref?.target == BookPosition(chapter: 2, block: 0, offset: 0))
    precondition(runs.first { $0.text == "see two" }?.target == BookPosition(chapter: 1, block: 2, offset: 0))
    precondition(runs.first { $0.text == "web" }?.url == "https://example.com/x" && runs.first { $0.text == "web" }?.target == nil)
    let broken = runs.first { $0.text == "2" }
    precondition(broken?.target == nil && broken?.noteRef == nil && broken?.url == nil && broken?.superscript == true)
    precondition(!runs.contains { $0.url?.hasPrefix(EPUBImport.internalPrefix) == true })
    precondition(one[2].kind == .listItem && one[2].text == "Third" && one[2].marker == "3." && one[2].level == 1)
    precondition(one[3].text == "Fourth" && one[3].marker == "4." && one[4].text == "Inner" && one[4].marker == "◦" && one[4].level == 2)
    precondition(one[5].kind == .tableRow && one[5].text == "Herb\tPlanet" && one[5].header == true)
    precondition(one[6].kind == .tableRow && one[6].text == "Rose\tVenus" && one[6].header == nil && one[7].text == "\tAlone")
    precondition(one[8].text == "Anno Domini" && one[8].runs[0].smallCaps == true && one[8].runs.last?.smallCaps == nil)
    precondition(book.chapters[2].blocks[0].note == true && book.chapters[2].blocks[0].text == "The note text.")
    precondition(book.chapters[1].blocks[0].note == nil)
    let roundTrip = try JSONDecoder().decode(ReflowBook.self, from: JSONEncoder().encode(book))
    precondition(roundTrip == book && book.valid)

    // Contents: chapters with their sections, and where the reader is.
    let contents = BookContents.entries(book)
    precondition(contents.map(\.title) == ["One", "Two", "Section two", "Deeper", "Part 3"])
    precondition(contents.map(\.level) == [1, 1, 2, 3, 1] && contents[2].position == BookPosition(chapter: 1, block: 2, offset: 0))
    precondition(BookContents.current(contents, at: BookPosition(chapter: 1, block: 3, offset: 2)) == 2)
    precondition(BookContents.current(contents, at: BookPosition(chapter: 0, block: 4, offset: 0)) == 0)

    // Progress through the whole book, a place from a fraction, and each chapter read.
    func paragraph(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
    let plain = ReflowBook(title: "Plain", source: .epub, chapters: [
        BookChapter(title: "A", blocks: [paragraph(String(repeating: "a", count: 60)), paragraph(String(repeating: "b", count: 40))]),
        BookChapter(title: "B", blocks: [paragraph(String(repeating: "c", count: 100))]),
    ])
    let progress = BookProgress(plain)
    let at = { (c: Int, b: Int, o: Int) in BookPosition(chapter: c, block: b, offset: o) }
    precondition(progress.characters(at: at(0, 1, 10), in: plain) == 70 && progress.characters(at: at(1, 0, 50), in: plain) == 150)
    precondition(progress.chapterLength(0) == 100 && progress.chapterLength(1) == 100 && progress.chapterLength(5) == 0)
    precondition(progress.position(atFraction: 0.35, in: plain) == at(0, 1, 10))
    precondition(progress.position(atFraction: 0.5, in: plain) == at(1, 0, 0) && progress.position(atFraction: 1, in: plain) == at(1, 0, 100))
    precondition(progress.position(atFraction: 0, in: plain) == at(0, 0, 0))
    precondition(progress.chapterRead(0, furthest: at(1, 0, 5), in: plain) == 1 && progress.chapterRead(1, furthest: at(1, 0, 25), in: plain) == 0.25)
    precondition(progress.chapterRead(1, furthest: at(0, 1, 0), in: plain) == 0 && progress.chapterRead(0, furthest: nil, in: plain) == 0)

    // Reading pace: learned gently, pauses and jumps left out.
    var pace = ReadingPace()
    precondition(pace.speed == ReadingPace.typical && pace.minutes(for: 3000) == 3)
    pace.record(characters: 1200, seconds: 60)
    precondition(pace.charactersPerMinute == 1200)
    pace.record(characters: 600, seconds: 60)
    precondition(abs(pace.speed - 1080) < 1e-9)
    pace.record(characters: 90_000, seconds: 10)
    pace.record(characters: 500, seconds: 2000)
    pace.record(characters: -400, seconds: 60)
    precondition(abs(pace.speed - 1080) < 1e-9)
    precondition(ReadingPace.label(minutes: 0.3) == "Under a minute" && ReadingPace.label(minutes: 12.4) == "12 min")
    precondition(ReadingPace.label(minutes: 185) == "3 h 5 min" && ReadingPace.label(minutes: 120) == "2 h")

    // The way back after jumps; nearby moves leave nothing.
    var trail = BookTrail()
    trail.leave(at(0, 0, 0), for: at(0, 1, 0))
    precondition(trail.places.isEmpty)
    trail.leave(at(0, 0, 0), for: at(3, 0, 0))
    trail.leave(at(0, 0, 0), for: at(4, 0, 0))
    trail.leave(at(3, 0, 0), for: at(0, 9, 0))
    precondition(trail.places == [at(0, 0, 0), at(3, 0, 0)] && trail.back() == at(3, 0, 0) && trail.last == at(0, 0, 0))
    for i in 0..<30 { trail.leave(at(i, 0, 0), for: at(i + 10, 0, 0)) }
    precondition(trail.places.count == BookTrail.maxPlaces && trail.last == at(29, 0, 0))

    // Bookmarks: one per paragraph, in reading order.
    var marks = BookBookmarks.toggled([], at: at(1, 0, 5), excerpt: "cc")
    marks = BookBookmarks.toggled(marks, at: at(0, 1, 2), excerpt: "bb")
    precondition(marks.map(\.position) == [at(0, 1, 2), at(1, 0, 5)] && BookBookmarks.at(at(1, 0, 80), in: marks)?.excerpt == "cc")
    marks = BookBookmarks.toggled(marks, at: at(0, 1, 30), excerpt: "again")
    precondition(marks.map(\.position) == [at(1, 0, 5)])

    // Picking up again: the sentence at the place, past pictures; a snippet for bookmarks.
    var prose = ReflowBook(title: "Prose", source: .epub, chapters: [BookChapter(title: "P", blocks: [
        paragraph("First sentence here. Second one! “Third,” she said? Last"),
        BookBlock(kind: .image),
    ])])
    precondition(prose.sentence(at: at(0, 0, 25)) == "Second one!")
    precondition(prose.sentence(at: at(0, 0, 0)) == "First sentence here.")
    precondition(prose.sentence(at: at(0, 0, 36)) == "“Third,” she said?")
    precondition(prose.sentence(at: at(0, 0, 55)) == "Last" && prose.sentence(at: at(0, 1, 0)) == "Last")
    prose.chapters[0].blocks[0] = paragraph(String(repeating: "word ", count: 40))
    precondition(prose.snippet(at: at(0, 0, 0), length: 22) == "word word word word…" && prose.snippet(at: at(0, 0, 195)) == "word")

    // Refreshing a book: marks found again by their words, near where they were.
    let old = ReflowBook(title: "Old", source: .epub, chapters: [BookChapter(title: "A", blocks: [
        paragraph("• Rose of the world"), paragraph("end of one"), paragraph("Start of two and more")])])
    var updated = ReflowBook(title: "Old", source: .epub, chapters: [
        BookChapter(title: "Intro", blocks: [paragraph("A new preface.")]),
        BookChapter(title: "A", blocks: [paragraph("end of one"), paragraph("Start of two and more")]),
    ])
    var rose = BookBlock(kind: .listItem, runs: [BookRun(text: "Rose of the world")]); rose.marker = "•"; rose.level = 1
    updated.chapters[1].blocks.insert(rose, at: 0)
    let annotations = [
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 0, 2), end: at(0, 0, 13), excerpt: "• Rose of the", created: Date()),
        BookAnnotation(style: .underline, colorHex: "#F3E2A6", start: at(0, 1, 4), end: at(0, 2, 5), excerpt: "of one\nStart", created: Date()),
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 0, 0), end: at(0, 0, 3), excerpt: "Vanished words", created: Date()),
    ]
    let moved = BookReanchor.annotations(annotations, in: updated)
    precondition(moved.lost == 1 && moved.kept.count == 2)
    precondition(moved.kept[0].start == at(1, 0, 0) && moved.kept[0].end == at(1, 0, 11))
    precondition(moved.kept[1].start == at(1, 1, 4) && moved.kept[1].end == at(1, 2, 5))
    precondition(BookReanchor.place(at(0, 2, 0), from: old, to: updated) == at(1, 2, 0))
    let movedMarks = BookReanchor.bookmarks([BookBookmark(position: at(0, 1, 0), excerpt: "end of one", created: Date())], in: updated)
    precondition(movedMarks.first?.position == at(1, 1, 0))

    // A PDF read again: a font symbol is now a picture, or a dropped symbol is back (E16).
    let reread = ReflowBook(title: "PDF", source: .pdf, chapters: [BookChapter(title: "A", blocks: [
        paragraph("Intro line."),
        paragraph("the sign \u{FFFC} of Mars rules the house"),
        paragraph("Mercury rules \u{FFFC} Gemini and Virgo today"),
    ])])
    let symbolMarks = [
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 0, 0), end: at(0, 0, 30),
                       excerpt: "the sign \u{E001} of Mars rules the house", created: Date()),
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 1, 0), end: at(0, 1, 30),
                       excerpt: "Mercury rules  Gemini and Virgo today", created: Date()),
        BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: at(0, 2, 0), end: at(0, 2, 3),
                       excerpt: "Vanished words", created: Date()),
    ]
    let rereadMoved = BookReanchor.annotations(symbolMarks, in: reread)
    precondition(rereadMoved.lost == 1 && rereadMoved.kept.count == 2)
    precondition(rereadMoved.kept[0].start == at(0, 1, 0) && rereadMoved.kept[1].start == at(0, 2, 0))
    precondition(BookReanchor.unsettled("\u{FFFC}") && BookReanchor.unsettled("\u{E001}") && !BookReanchor.unsettled("é"))

    // Typesetting: curly quotes and dashes, one character for one.
    let straight = "\"Hello,\" she said. 'It's - fine' (\"x\")"
    let curly = BookTypesetting.curled(straight, after: nil)
    precondition(curly == "“Hello,” she said. ‘It’s – fine’ (“x”)" && curly.count == straight.count && curly.utf16.count == straight.utf16.count)
    precondition(BookTypesetting.curled("\"", after: "a") == "”" && BookTypesetting.curled("'", after: " ") == "‘")
    precondition(BookTypesetting.margin(width: 1000, size: 20, characters: 60, margin: 48) == 200)
    precondition(BookTypesetting.margin(width: 500, size: 20, characters: 60, margin: 48) == 48 && BookTypesetting.margin(width: 1000, size: 20, characters: nil, margin: 48) == 48)

    // Settings and reading state saved before this version still read, and the new ones keep.
    let saved = try JSONDecoder().decode(BookTypography.self, from: Data("{\"family\":\"New York\",\"size\":19,\"lineSpacing\":1.45,\"margin\":48,\"justified\":true,\"theme\":\"paper\"}".utf8))
    precondition(saved == BookTypography() && saved.valid && saved.indented == nil && saved.dark == false)
    var typography = BookTypography(); typography.theme = .dusk; typography.hyphenation = 0.5; typography.lineLength = 70; typography.columns = 2
    let typographyAgain = try JSONDecoder().decode(BookTypography.self, from: JSONEncoder().encode(typography))
    precondition(typographyAgain == typography && typography.valid && typography.dark == true)
    typography.theme = .system
    precondition(typography.dark == nil)
    typography.hyphenation = 2
    precondition(!typography.valid)
    typography.hyphenation = nil; typography.columns = 3
    precondition(!typography.valid)
    var state = BookState(); state.bookmarks = marks; state.lastRead = Date(timeIntervalSince1970: 1_000); state.furthest = at(1, 0, 4); state.pace = 900
    let stateAgain = try JSONDecoder().decode(BookState.self, from: JSONEncoder().encode(state))
    precondition(stateAgain == state)
    print("PASS: books keep notes, links, lists and tables, and the reader knows where you are, how long is left and the way back")
}
try readingExperienceTest()

func systemTest() {
    // Today's moon (E14) for the widget and the Shortcut, against 2024's published phases
    // (first quarter 18 January, full moon 25 January 17:54 UTC, new moon 9 February).
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let january20 = utc.date(from: DateComponents(year: 2024, month: 1, day: 20, hour: 12))!
    let waxing = MoonToday.make(at: january20, hemisphere: .northern, calendar: utc)
    precondition(waxing.phaseName == "Waxing gibbous" && waxing.waxing && waxing.illumination > 0.6 && waxing.illumination < 0.95)
    precondition(waxing.symbol == "moonphase.waxing.gibbous" && waxing.litText.hasSuffix("% lit"))
    precondition(waxing.nextPhaseText(calendar: utc) == "Full moon in 5 days")
    precondition(waxing.sabbatText(calendar: utc) == "Imbolc in 12 days")
    precondition(waxing.sentence(calendar: utc).hasPrefix("Waxing gibbous, ") && waxing.sentence(calendar: utc).hasSuffix("Full moon in 5 days. Imbolc in 12 days."))
    let south = MoonToday.make(at: january20, hemisphere: .southern, calendar: utc)
    precondition(south.sabbatText(calendar: utc) == "Lammas in 12 days")
    let full = MoonToday.make(at: utc.date(from: DateComponents(year: 2024, month: 1, day: 25, hour: 8))!, hemisphere: .northern, calendar: utc)
    precondition(full.phaseName == "Full moon" && full.nextPhaseText(calendar: utc) == "New moon in 15 days")
    precondition(MoonToday.when(january20, from: january20, calendar: utc) == "today")
    precondition(MoonToday.when(january20.addingTimeInterval(86_400), from: january20, calendar: utc) == "tomorrow")
    // Across the year's end the next sabbat is in the new year.
    let lateDecember = MoonToday.make(at: utc.date(from: DateComponents(year: 2024, month: 12, day: 28))!, hemisphere: .northern, calendar: utc)
    precondition(lateDecember.nextSabbat == .imbolc && utc.component(.year, from: lateDecember.nextSabbatDay!) == 2025)

    // Links from widgets and Shortcuts into the app.
    let notebook = UUID(), template = UUID()
    let routes: [AppRoute] = [.continueWriting, .moonCalendar, .openNotebook(notebook),
                              .newPage(template: template, notebook: nil), .newPage(template: template, notebook: notebook)]
    for route in routes { precondition(AppRoute(url: route.url) == route) }
    // E19: a page, quick capture and Now.
    for route in [AppRoute.page(notebook: UUID(), page: UUID()), .capture, .now] {
        precondition(AppRoute(url: route.url) == route)
    }
    precondition(AppRoute(url: URL(string: "grimoire://page/\(UUID().uuidString)")!) == nil)
    precondition(AppRoute(url: URL(string: "grimoire://continue")!) == .continueWriting)
    precondition(AppRoute(url: URL(string: "GRIMOIRE://Moon")!) == .moonCalendar)
    precondition(AppRoute(url: URL(string: "https://example.com/continue")!) == nil)
    precondition(AppRoute(url: URL(string: "grimoire://notebook/not-an-id")!) == nil)
    precondition(AppRoute(url: URL(string: "grimoire://new")!) == nil)
    precondition(AppRoute(url: URL(string: "grimoire://elsewhere")!) == nil)
    print("PASS: today's moon and the links from widgets and Shortcuts")
}
systemTest()

func speedFixturesTest() {
    // The reader's benchmark book (E15): the same book every run, valid and like a long novel.
    let book = BookBenchmarkFixture.book()
    precondition(book.chapters == BookBenchmarkFixture.book().chapters && book.chapters != BookBenchmarkFixture.book(seed: 7).chapters && book.valid)
    precondition(book.chapters.count == BookBenchmarkFixture.chapters && book.chapters.allSatisfy { $0.blocks.count == BookBenchmarkFixture.blocksPerChapter })
    let characters = BookProgress(book).total
    precondition(characters > 2_000_000 && characters < 8_000_000)
    precondition(BookContents.entries(book).count == BookBenchmarkFixture.chapters * 7)
    let blocks = book.chapters.flatMap(\.blocks)
    precondition(blocks.contains { $0.kind == .listItem } && blocks.contains { $0.kind == .tableRow && $0.header == true } && blocks.contains { $0.kind == .quote })
    let targets = blocks.flatMap(\.runs).compactMap(\.target)
    precondition(!targets.isEmpty && targets.allSatisfy { book.clamped($0) != nil })
    let hits = BookSearch.hits(in: book, for: BookBenchmarkFixture.searchWord)
    precondition(hits.count == BookSearch.maxHits)

    // Frame statistics for the smoothness check: a 10 ms budget with one late and one very late frame.
    let stats = FrameStats(intervals: [10, 10, 10, 10, 20, 30, 10, 10], budget: 10)
    precondition(stats.frames == 8 && stats.median == 10 && stats.p95 == 30 && stats.worst == 30)
    precondition(stats.hitches == 2 && stats.dropped == 3)
    precondition(abs(stats.seconds - 0.11) < 1e-9 && abs(stats.hitchRatio - 30 / 0.11) < 1e-6)
    precondition(stats.report.count == 3 && stats.report[0].hasPrefix("8 frames in 0.1 s at 100 Hz"))
    precondition(FrameStats(intervals: [], budget: 8.33).report == ["No frames were recorded."] && FrameStats(intervals: [], budget: 8.33).hitchRatio == 0)
    print("PASS: the reader's benchmark book and the smoothness check's frame statistics")
}
speedFixturesTest()

func bookPagesTest() throws {
    // The whole book as pages (E16): chapters open on a fresh page, an empty chapter still has one.
    func at(_ c: Int, _ b: Int, _ o: Int) -> BookPosition { BookPosition(chapter: c, block: b, offset: o) }
    let map = BookPageMap.make(key: "k", chapters: [[at(0, 0, 0), at(0, 3, 10), at(0, 7, 0)], [], [at(2, 0, 5), at(2, 4, 0)]])
    precondition(map.valid && map.count == 6)
    precondition(map.starts == [at(0, 0, 0), at(0, 3, 10), at(0, 7, 0), at(1, 0, 0), at(2, 0, 0), at(2, 4, 0)])
    precondition(map.page(of: at(0, 0, 0)) == 1 && map.page(of: at(0, 3, 9)) == 1 && map.page(of: at(0, 5, 0)) == 2)
    precondition(map.page(of: at(0, 7, 0)) == 3 && map.page(of: at(1, 0, 0)) == 4 && map.page(of: at(2, 0, 3)) == 5 && map.page(of: at(2, 9, 0)) == 6)
    precondition(map.firstPage(ofChapter: 0) == 1 && map.firstPage(ofChapter: 1) == 4 && map.firstPage(ofChapter: 2) == 5 && map.firstPage(ofChapter: 3) == nil)
    precondition(map.pages(inChapter: 0) == 3 && map.pages(inChapter: 1) == 1 && map.pages(inChapter: 2) == 2 && map.pages(inChapter: 3) == 0)
    precondition(map.start(ofPage: 0) == at(0, 0, 0) && map.start(ofPage: 5) == at(2, 0, 0) && map.start(ofPage: 99) == at(2, 4, 0))
    // Out of order or empty maps are refused.
    precondition(!BookPageMap(key: "k", starts: [at(0, 2, 0), at(0, 1, 0)]).valid && !BookPageMap(key: "k", starts: []).valid && !BookPageMap(key: "", starts: [at(0, 0, 0)]).valid)

    // The key follows what moves words, not the colours.
    let book = ReflowBook(title: "Pages", source: .pdf, chapters: [BookChapter(title: "One", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Salt and ash.")])])])
    let type = BookTypography()
    var night = type
    night.theme = .night
    var larger = type
    larger.size = 22
    let key = BookPageMap.key(book: book, typography: type, textWidth: 500, pageWidth: 744, pageHeight: 1000, columns: 1)
    precondition(key == BookPageMap.key(book: book, typography: night, textWidth: 500, pageWidth: 744, pageHeight: 1000, columns: 1))
    precondition(key != BookPageMap.key(book: book, typography: larger, textWidth: 500, pageWidth: 744, pageHeight: 1000, columns: 1))
    precondition(key != BookPageMap.key(book: book, typography: type, textWidth: 500, pageWidth: 744, pageHeight: 1020, columns: 1))
    var edited = book
    edited.chapters[0].blocks[0].runs[0].text = "Salt and ashes."
    precondition(key != BookPageMap.key(book: edited, typography: type, textWidth: 500, pageWidth: 744, pageHeight: 1000, columns: 1))

    // Kept beside the book, so reopening shows page numbers at once.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pages-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let library = BookLibrary(folder: folder)
    precondition(library.pageMap(book.id) == nil)
    try library.savePageMap(map, for: book.id)
    precondition(library.pageMap(book.id) == map)
    print("PASS: the whole book as pages, their numbers and their key")
}
try bookPagesTest()

func oldBookTest() throws {
    // The old-volume look (E16) in one step, and settings saved before it still read.
    var type = BookTypography()
    type.size = 21
    let old = type.asOldBook()
    precondition(old.theme == .vellum && old.family == "Hoefler Text" && old.oldBook == true && old.largeInitial == true)
    precondition(old.indented == true && old.justified && old.size == 21 && old.valid && old.dark == false)
    let saved = try JSONDecoder().decode(BookTypography.self, from: Data(#"{"family":"Georgia","size":18,"lineSpacing":1.4,"margin":40,"justified":true,"theme":"sepia"}"#.utf8))
    precondition(saved.oldBook == nil && saved.theme == .sepia)
    let roundTrip = try JSONDecoder().decode(BookTypography.self, from: JSONEncoder().encode(old))
    precondition(roundTrip == old)
    // Old book details change where pages break, so the page numbers are counted again.
    let book = ReflowBook(title: "Leaves", source: .pdf, chapters: [BookChapter(title: "I", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Ash.")])])])
    var details = type
    details.oldBook = true
    precondition(BookPageMap.key(book: book, typography: type, textWidth: 500, pageWidth: 600, pageHeight: 900, columns: 1)
                 != BookPageMap.key(book: book, typography: details, textWidth: 500, pageWidth: 600, pageHeight: 900, columns: 1))
    print("PASS: the old-book look and settings saved before it")
}
try oldBookTest()

func pdfPicturesTest() {
    // PDF pictures and symbols (E16): pictures set where they stand, one interrupting a
    // sentence waits for the paragraph to end, a small picture level with a line is set in
    // it, a symbol drawn as a picture keeps its place, and logos and page backgrounds go.
    func line(_ text: String, _ page: Int, _ y: Double, size: Double = 11, width: Double = 450, images: [String] = []) -> PDFTextLine {
        var l = PDFTextLine(text: text, size: size, x: 72, y: y, width: width, page: page, pageWidth: 612, pageHeight: 792)
        l.images = images
        return l
    }
    func figure(_ name: String, _ page: Int, x: Double = 150, _ y: Double, _ width: Double, _ height: Double) -> PDFFigure {
        PDFFigure(name: name, page: page, x: x, y: y, width: width, height: height, pageWidth: 612, pageHeight: 792)
    }
    let lines = [
        line("The Book of Signs", 0, 100, size: 18, width: 220),
        line("First paragraph opens here and runs on", 0, 140),
        line("to its end.", 0, 154, width: 80),
        line("Second paragraph begins and its sentence runs on", 0, 400),
        line("toward the foot of the page and", 0, 414),
        line("carries over onto the next page.", 1, 100, width: 200),
        line("Third paragraph with the sign", 1, 130, width: 200),
        line("of the sun.", 1, 144, width: 80),
        line("and the moon \u{FFFC} too.", 1, 172, width: 150, images: ["glyph-1.png"]),
        line("Last page words one.", 2, 100, width: 120),
        line("Last page words two.", 2, 114, width: 120),
        line("Last page words three.", 2, 128, width: 130),
    ]
    var figures = [
        figure("fig-a.png", 0, 180, 300, 200),
        figure("fig-b.png", 1, 60, 200, 30),
        figure("fig-c.png", 1, x: 280, 131, 10, 10),
        figure("bg.jpg", 2, x: 0, 0, 612, 792),
    ]
    for page in 0...2 { figures.append(figure("logo-\(page).png", page, x: 20, 10, 40, 20)) }
    let kept = PDFReflow.keptFigures(figures, lines: lines).map(\.name)
    precondition(kept == ["fig-a.png", "fig-b.png", "fig-c.png"], "\(kept)")
    let chapters = PDFReflow.chapters(from: lines, figures: figures, title: "Signs")
    let blocks = chapters.flatMap(\.blocks)
    precondition(blocks.map(\.kind) == [.heading, .paragraph, .image, .paragraph, .image, .paragraph, .paragraph, .paragraph],
                 "\(blocks.map { "\($0.kind):\($0.text)" })")
    precondition(blocks[2].image == "fig-a.png" && blocks[2].sourcePage == 1)
    precondition(blocks[3].text == "Second paragraph begins and its sentence runs on toward the foot of the page and carries over onto the next page.")
    precondition(blocks[4].image == "fig-b.png" && blocks[4].sourcePage == 2)
    let sign = blocks[5]
    precondition(sign.text == "Third paragraph with the sign \u{FFFC} of the sun.", sign.text)
    precondition(sign.runs.count == 3 && sign.runs[1].image == "fig-c.png" && sign.runs[1].text == "\u{FFFC}" && sign.runs[0].image == nil)
    let moon = blocks[6]
    precondition(moon.text == "and the moon \u{FFFC} too." && moon.runs.map(\.image) == [nil, "glyph-1.png", nil], "\(moon.runs)")
    precondition(!blocks.contains { $0.image == "bg.jpg" || ($0.image ?? "").hasPrefix("logo") })
    // A picture run never joins the text around it, and survives saving.
    precondition(!BookRun(text: "a").joins(BookRun(text: "\u{FFFC}", image: "x.png")))
    let data = try! JSONEncoder().encode(moon)
    precondition(try! JSONDecoder().decode(BookBlock.self, from: data) == moon)
    // Inserting into the middle of a line lands between words.
    var middle = line("one two three four five six", 0, 300, width: 270)
    PDFReflow.insertPicture(figure("m.png", 0, x: 200, 302, 8, 8), into: &middle)
    precondition(middle.text.contains(" \u{FFFC} ") && middle.images == ["m.png"] && !middle.text.contains("  "), middle.text)
    print("PDF pictures and symbols: OK")
}

func pdfReflowCleanupTest() {
    // Cleaner PDF reflow (E16): a chapter's own running head, footnotes set after their
    // paragraph, a decorated first letter, chapters one level below the book's title, and
    // soft hyphens mended.
    func line(_ text: String, _ page: Int, _ y: Double, size: Double = 11, x: Double = 72, width: Double = 450) -> PDFTextLine {
        PDFTextLine(text: text, size: size, x: x, y: y, width: width, page: page, pageWidth: 612, pageHeight: 792)
    }
    var lines = [
        line("LIBER TESTUS", 0, 200, size: 28, width: 300),
        line("Prefatory words for the reader of this small book.", 0, 300, width: 300),
        line("The First Gate", 1, 120, size: 18, width: 200),
        line("T", 1, 160, size: 30, width: 20),
        line("he gate opens to those who knock twice and wait for the answer that", 1, 162, x: 100, width: 420),
        line("comes from within.", 1, 176, width: 120),
        line("A second paragraph about the gate, written to run onto the next page and", 2, 100, x: 90, width: 430),
        line("with more words that carry on toward the foot of the page and keep going", 2, 114),
        line("1 The knock is given with the left hand.", 2, 700, size: 9, width: 250),
        line("2 The wait is seven breaths and no", 2, 712, size: 9, width: 250),
        line("more.", 2, 724, size: 9, width: 40),
        line("beyond the turn of the leaf.", 3, 100, width: 200),
        line("The Second Gate", 4, 120, size: 18, width: 200),
        line("Chapter body two.", 4, 160, width: 150),
        line("The soft hyphen di\u{00AD}", 4, 174),
        line("vides nothing, nor does the other hy\u{2010}", 4, 188),
        line("phen.", 4, 202, width: 50),
        line("The Third Gate", 5, 120, size: 18, width: 200),
        line("Body of the third.", 5, 160, width: 150),
    ]
    for page in 1...5 { lines.append(line("LIBER TESTUS", page, 40, size: 9, x: 250, width: 100)) }
    for page in 1...3 { lines.append(line("The First Gate \(page + 6)", page, 760, size: 9, x: 250, width: 110)) }
    lines.sort { ($0.page, $0.y) < ($1.page, $1.y) }
    let chapters = PDFReflow.chapters(from: lines, title: "Liber")
    precondition(chapters.map(\.title) == ["Liber", "The First Gate", "The Second Gate", "The Third Gate"], "\(chapters.map(\.title))")
    let all = chapters.flatMap(\.blocks)
    precondition(!all.contains { $0.text.contains("LIBER TESTUS") && $0.kind != .heading } && !all.contains { $0.text.hasPrefix("The First Gate ") })
    let first = chapters[1].blocks
    precondition(first.map(\.text) == [
        "The First Gate",
        "The gate opens to those who knock twice and wait for the answer that comes from within.",
        "A second paragraph about the gate, written to run onto the next page and with more words that carry on toward the foot of the page and keep going beyond the turn of the leaf.",
        "1 The knock is given with the left hand.",
        "2 The wait is seven breaths and no more.",
    ], "\(first.map(\.text))")
    precondition(first[3].note == true && first[4].note == true && first[2].note == nil && first[3].sourcePage == 3)
    precondition(chapters[2].blocks.map(\.text) == ["The Second Gate", "Chapter body two.", "The soft hyphen divides nothing, nor does the other hyphen."])

    // A chapter's large numeral stays a heading of its own.
    let numeral = PDFReflow.chapters(from: [
        line("II", 0, 100, size: 24, x: 290, width: 20),
        line("Of the Gate", 0, 150, size: 18, x: 220, width: 170),
        line("Body text of this part, long enough to read as the body of the page.", 0, 200),
        line("More body text here.", 0, 214, width: 150),
    ], title: "Book")
    precondition(numeral.flatMap(\.blocks).contains { $0.kind == .heading && $0.text == "II" })
    precondition(numeral.flatMap(\.blocks).contains { $0.kind == .heading && $0.text == "Of the Gate" })

    // Lines that open chapters, at any size.
    precondition(["Chapter 3", "CHAPTER THREE", "Part II", "Liber 7", "Book One: The Gate"].allSatisfy(PDFReflow.isChapterLabel))
    precondition(!["Chapter and verse", "Bookkeeping basics", "The chapter 3", "Part of the whole story that goes on"].contains(where: PDFReflow.isChapterLabel))
    print("PASS: cleaner PDF reflow: running heads, footnotes, first letters, chapters and hyphens")
}
pdfReflowCleanupTest()
pdfPicturesTest()

func continuousParallelTest() {
    // Coverage using the actual positive-winding paths consumed by UIKit and SVG.
    func covers(_ nib: VectorNib, _ samples: [VectorInkSample], _ x: Double, _ y: Double) -> Bool {
        var hit = false
        nib.polygons(samples) { polygon in
            var inside = true
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                if (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x) < -1e-8 { inside = false }
            }
            if inside { hit = true }
        }
        return hit
    }
    let legacy = PenFeel.profile(.parallel, width: 6, angle: 0)
    let pair = [VectorInkSample(x: 0, y: 0, radius: 3), VectorInkSample(x: 24, y: 0, radius: 3)]
    precondition(!covers(legacy.nib!, pair, 12, 0), "legacy edge-on gap fixture")
    for mm in PenFeel.parallelSizes {
        let width = mm * PenFeel.pointsPerMillimetre
        for angle in [30.0, 40.0, 45.0] {
            let pen = PenFeel.profile(.parallel, width: width, angle: angle)
            let nib = PenFeel.continuousParallel(pen, diameter: width)!.nib!
            let u = cos(nib.angle), v = sin(nib.angle)
            let half = 0.25 * PenFeel.pointsPerMillimetre
            for count in [1, 32] {
                let along = (0...count).map { i -> VectorInkSample in
                    let t = 60 * Double(i) / Double(count)
                    return VectorInkSample(x: t * u, y: t * v, radius: width / 2)
                }
                for i in 0...60 {
                    let t = Double(i)
                    precondition(covers(nib, along, t * u - half * v, t * v + half * u))
                    precondition(covers(nib, along, t * u + half * v, t * v - half * u))
                }
                precondition(!covers(nib, along, 30 * u - v, 30 * v + u))
            }
            let across = [VectorInkSample(x: 0, y: 0, radius: width / 2),
                          VectorInkSample(x: -60 * v, y: 60 * u, radius: width / 2)]
            precondition(covers(nib, across, -30 * v + 0.499 * width * u, 30 * u + 0.499 * width * v))
            precondition(!covers(nib, across, -30 * v + 0.501 * width * u, 30 * u + 0.501 * width * v))
        }
    }
    let rolling = PenFeel.profile(.parallel, width: 6, followsRoll: true)
    let rotating = PenFeel.continuousParallel(rolling, diameter: 6)!
    var tip = rotating.nib!
    precondition(tip.valid && tip.sweepVersion == 2)
    tip.angle = 0
    var a = pair[0], b = pair[1]
    a.roll = .pi - 0.01
    b.roll = -.pi + 0.01
    precondition(covers(tip, [a, b], 12, 0) && !covers(tip, [a, b], 12, 1))
    precondition(covers(tip, [a], 0, 0))
    a.roll = 0
    b.roll = .pi / 2
    var segments = 0
    tip.polygons([a, b]) { _ in segments += 1 }
    precondition(segments == 18 && covers(tip, [a, b], 13.5, 1.5))
    for count in [4, 60] {
        var loop: [VectorInkSample] = []
        for i in 0...count {
            let t = 2 * Double.pi * Double(i) / Double(count)
            loop.append(VectorInkSample(x: 14 * cos(t), y: 8 * sin(t), radius: 3, roll: t))
        }
        precondition(!covers(tip, loop, 0, 0))
        for sample in loop { precondition(covers(tip, loop, sample.x, sample.y)) }
    }
    // Vertical stems with short joining strokes. Compare incremental confirmed paths
    // against the persisted outline after prediction has run on copies of both filters.
    func trace(predict: Bool) -> [VectorInkSample] {
        var ink = InkStabilizer.writing(steadiness: 0.6, zoom: 1, pressureSensitive: false)
        var roll = NibRoll()
        var points: [VectorInkSample] = []
        for i in 0...48 {
            let x = Double(i / 12) * 9 + Double(max(0, i % 12 - 8)) * 2
            let y = Double(min(i % 12, 12 - i % 12)) * 3
            let time = Double(i) / 120
            let p = ink.filter(x: x, y: y, pressure: 0.5, time: time)
            let turn = roll.resolve(Double(i) * 0.12, altitude: 1, at: time)
            points.append(VectorInkSample(x: p.x, y: p.y, radius: 3, time: time, roll: turn))
            if predict {
                var future = ink, twist = roll
                _ = future.filter(x: x + 4, y: y - 4, pressure: 1, time: time + 0.02)
                _ = twist.resolve(-2, altitude: 1, at: time + 0.02)
            }
        }
        return points
    }
    let confirmed = trace(predict: true)
    precondition(confirmed == trace(predict: false))
    let line = VectorInkStroke(samples: confirmed, rgba: [0,0,0,1], brushProfile: rotating)
    let stored = try! JSONDecoder().decode(VectorInkStroke.self, from: JSONEncoder().encode(line))
    var preview: [[LassoPoint]] = [], committed: [[LassoPoint]] = []
    for (start, end) in zip(confirmed, confirmed.dropFirst()) {
        rotating.nib!.polygons([start, end]) { preview.append($0) }
    }
    stored.brushProfile!.nib!.polygons(stored.renderedSamples) { committed.append($0) }
    precondition(preview == committed)
    var art = VectorInkArtwork(strokes: [VectorInkStroke(samples: [a, b], rgba: [0,0,0,1], brushProfile: rotating)])
    _ = art.erase(path: [LassoPoint(x: 12, y: 0)], radius: 1)
    precondition(art.strokes.count == 2 && art.strokes.allSatisfy { $0.brushProfile == rotating })
    let roundTrip = try! JSONEncoder().encode(art)
    precondition((try? VectorInkArtwork.decode(roundTrip)) == art)
    let old = VectorInkStroke(samples: pair, rgba: [0,0,0,1], brushProfile: legacy)
    var fresh = old
    fresh.id = UUID()
    fresh.brushProfile = PenFeel.continuousParallel(legacy, diameter: 6)
    let mixed = VectorInkArtwork(strokes: [old, fresh])
    var cache = VectorInkArtwork.EncodedStrokes()
    precondition(mixed.version == 2 && VectorInkArtwork(strokes: [old]).version == 1)
    let saved = mixed.encoded(reusing: &cache)!
    precondition((try? VectorInkArtwork.decode(saved)) == mixed)
    let encoded = try! JSONEncoder().encode(mixed)
    precondition((try? VectorInkArtwork.decode(encoded)) == mixed)
    precondition(covers(fresh.brushProfile!.nib!, pair, 12, 0))
    let rotated = fresh.transformed(LassoTransform(rotation: 90), around: LassoPoint(x: 0, y: 0))
    precondition(covers(rotated.brushProfile!.nib!, rotated.samples, 0, 12))
    precondition(!covers(rotated.brushProfile!.nib!, rotated.samples, 2, 12))
    var erased = VectorInkArtwork(strokes: [fresh])
    erased.erase(path: [LassoPoint(x: 12, y: 0)], radius: 1)
    precondition(erased.strokes.count == 2 && erased.strokes.allSatisfy { $0.brushProfile == fresh.brushProfile })
    var page = DomainPage()
    var layer = DomainLayer.vectorInk()
    layer.payload = saved
    page.layers = [layer]
    let svg = String(decoding: try! VectorInkSVG.data(page), as: UTF8.self)
    precondition(svg.contains(fresh.id.uuidString) && svg.contains(old.id.uuidString))
    var future = mixed
    future.strokes[1].brushProfile?.nib?.sweepVersion = 99
    let unsupported = try! JSONEncoder().encode(future)
    precondition((try? VectorInkArtwork.decode(unsupported)) == nil)
    print("PASS: continuous parallel hairlines, sparse and dense motion, versioned ink")
}
continuousParallelTest()

func writingResponseTest() {
    var relative = NibRoll()
    precondition(relative.resolve(nil, altitude: 1, at: 0) == 0 && relative.origin == nil)
    precondition(relative.resolve(3.1, altitude: 1, at: 1) == 0)
    var prediction = relative
    let turned = prediction.resolve(-3.1, altitude: 1, at: 1.02)
    precondition(turned > 0 && turned < 0.084 && relative.turn == 0)
    precondition(relative.resolve(-3.1, altitude: 1, at: 1.02) == turned)
    precondition(relative.resolve(0, altitude: .pi / 2, at: 1.03) == turned)
    precondition(relative.resolve(1, altitude: 1, at: 1.04) == turned)
    var follow = NibRoll(origin: 1)
    var other = NibRoll()
    precondition(abs(follow.resolve(1.5, altitude: 1, at: 2) - 0.5) < 1e-9)
    precondition(other.resolve(1.5, altitude: 1, at: 2) == 0)
    precondition(abs(NibRoll.delta(2 * .pi - 0.1) + 0.1) < 1e-9)
    let profile = PenFeel.profile(.parallel, width: 6, followsRoll: true, relativeRoll: true)
    let defaults = ParallelSettings(angle: 30, streaky: true)
    precondition(defaults.forPen(profile) == ParallelSettings(angle: 40, followsRoll: true, relative: true))
    precondition(defaults.forPen(PenFeel.profile(.fountain, width: 3)) == defaults)
    let encoded = try! JSONEncoder().encode(profile)
    precondition((try? JSONDecoder().decode(VectorBrushProfile.self, from: encoded)) == profile)
    precondition(profile.nib?.relativeRoll == true && profile.nib?.followsRoll == true)
    precondition(PenFeel.profile(.parallel, width: 6, followsRoll: true).nib?.relativeRoll == nil)

    for zoom in [0.5, 1.0, 2.0] {
        for hz in [60.0, 120.0] {
            var ink = InkStabilizer.writing(steadiness: 0.6, zoom: zoom, pressureSensitive: false)
            let step = 180 / hz
            for i in 0...40 {
                let x = Double(i) * step, y = Double(abs(i % 16 - 8)) * step
                let out = ink.filter(x: x / zoom, y: y / zoom, pressure: 0.5, time: Double(i) / hz)
                let error = hypot(out.x * zoom - x, out.y * zoom - y)
                if i % 8 == 0 { precondition(error < 0.5, "missed corner") }
                if i > 1 && i % 8 == 1 { precondition(error < 1e-8, "rounded exit") }
            }
            var slow = InkStabilizer.writing(steadiness: 0.6, zoom: zoom, pressureSensitive: true)
            var sum = 0.0
            for i in 0..<120 {
                let jitter = i % 2 == 0 ? 0.35 : -0.35
                let out = slow.filter(x: Double(i) * 0.2 / zoom, y: jitter / zoom,
                                      pressure: 0.6, time: Double(i) / hz)
                if i >= 20 { sum += out.y * out.y * zoom * zoom }
            }
            precondition(sqrt(sum / 100) < 0.2, "slow jitter")
        }
    }
    var light = InkStabilizer.writing(steadiness: 0.6, zoom: 1, pressureSensitive: true)
    _ = light.filter(x: 0, y: 0, pressure: 0, time: 0)
    var heavy = light
    let entry = light.filter(x: 0.5, y: 0, pressure: 0.05, time: 0.01)
    precondition(entry.x > heavy.filter(x: 0.5, y: 0, pressure: 0.7, time: 0.01).x)
    print("PASS: barrel rotation, prediction isolation, corners and slow jitter at three zooms")
}

func penFeelTest() {
    // Parallel pens: a flat nib at the blackletter angle, the nib's width whatever the pressure.
    let mm = PenFeel.pointsPerMillimetre
    let parallel = PenFeel.profile(.parallel, width: 3.8 * mm)
    precondition(parallel.pen == .parallel && parallel.nib != nil && parallel.pressureEnabled == false)
    precondition(abs(parallel.nib!.direction(azimuth: 1.2) + 40 * .pi / 180) < 1e-9, "a parallel nib keeps its angle")
    precondition(PenFeel.radius(.parallel, diameter: 10, pressure: 0.1, speed: 50) == PenFeel.radius(.parallel, diameter: 10, pressure: 1, speed: 900))
    // A nib that follows the barrel turns with the roll.
    let rolling = PenFeel.profile(.parallel, width: 10, followsRoll: true).nib!
    precondition(abs(rolling.direction(azimuth: 0, roll: 0.5) - (rolling.angle + 0.5)) < 1e-9)
    precondition(abs(parallel.nib!.direction(azimuth: 0, roll: 0.5) - parallel.nib!.angle) < 1e-9)
    // Old profiles without a pen still decode.
    let old = #"{"name":"Pen","size":3,"opacity":1,"pressureGamma":1,"response":1,"pressureEnabled":true}"#
    precondition((try? JSONDecoder().decode(VectorBrushProfile.self, from: Data(old.utf8)))?.pen == nil)
    let saved = try! JSONEncoder().encode(parallel)
    precondition(try! JSONDecoder().decode(VectorBrushProfile.self, from: saved) == parallel)

    // A dip pen swells with pressure far more than a fineliner and thins when fast.
    let dipLight = PenFeel.radius(.dip, diameter: 8, pressure: 0.1, speed: 100)
    let dipHeavy = PenFeel.radius(.dip, diameter: 8, pressure: 1, speed: 100)
    let fineLight = PenFeel.radius(.fineliner, diameter: 8, pressure: 0.1, speed: 100)
    let fineHeavy = PenFeel.radius(.fineliner, diameter: 8, pressure: 1, speed: 100)
    precondition(dipHeavy / dipLight > 5 && fineHeavy / fineLight < 1.2)
    precondition(PenFeel.radius(.dip, diameter: 8, pressure: 1, speed: 900) < dipHeavy)
    // A fountain pen is wider when slow.
    precondition(PenFeel.radius(.fountain, diameter: 8, pressure: 0.6, speed: 0) > PenFeel.radius(.fountain, diameter: 8, pressure: 0.6, speed: 600))

    // Ink pools where a dip nib rested, not where a fineliner did.
    precondition(PenFeel.pooling(.dip, dwell: 0.05) == 1 && PenFeel.pooling(.dip, dwell: 1) > 1.4)
    precondition(PenFeel.pooling(.fineliner, dwell: 1) == 1 && PenFeel.pooling(.parallel, dwell: 1) == 1)

    // A quick lift tapers the end; a slow one and a flat nib do not.
    func line(speed: Double) -> [VectorInkSample] {
        (0..<20).map { i in VectorInkSample(x: Double(i) * speed / 100, y: 0, radius: 3, time: Double(i) / 100) }
    }
    let quick = PenFeel.taperEnd(line(speed: 800), kind: .dip)
    precondition(quick.last!.radius < 1 && quick.first!.radius == 3, "\(quick.last!.radius)")
    precondition(PenFeel.taperEnd(line(speed: 50), kind: .dip).last!.radius == 3)
    precondition(PenFeel.taperEnd(line(speed: 800), kind: .parallel).last!.radius == 3)

    // The stabilizer steadies a slow, shaky line and keeps up with a fast one.
    var steady = InkStabilizer()
    var wobble = 0.0
    for i in 0..<240 {
        let jitter = i % 2 == 0 ? 0.4 : -0.4
        let out = steady.filter(x: Double(i) * 0.2, y: jitter, pressure: 0.5, time: Double(i) / 240)
        if i > 20 { wobble = max(wobble, abs(out.y)) }
    }
    precondition(wobble < 0.2, "slow jitter of 0.4 pt left \(wobble)")
    var quickFilter = InkStabilizer()
    var lag = 0.0
    for i in 0..<120 {
        let x = Double(i) * 4 // 960 pt/s
        let out = quickFilter.filter(x: x, y: 0, pressure: 0.5, time: Double(i) / 240)
        if i > 20 { lag = max(lag, x - out.x) }
    }
    precondition(lag < 6, "fast writing trailed by \(lag) pt")
    // A dip pen runs dry as it writes and is full again after a pause.
    let words = (0..<200).map { i in VectorInkSample(x: Double(i), y: 0, radius: 2, time: Double(i) / 200) }
    let left = PenFeel.inkLeft(1, after: words)
    precondition(left < 0.8 && left > 0.5, "\(left)")
    precondition(PenFeel.inkLeft(0.1, after: words) == 0)
    precondition(PenFeel.dipOpacity(load: 0) < PenFeel.dipOpacity(load: 1) && PenFeel.dipOpacity(load: 1) == 1)
    precondition(PenFeel.inkAtStart(left: 0.2, pause: 0.5) == 0.2 && PenFeel.inkAtStart(left: 0.2, pause: 3) == 1)
    // Pencil: graphite widens a little with pressure and never pools.
    precondition(PenFeel.radius(.pencil, diameter: 4, pressure: 1, speed: 0) > PenFeel.radius(.pencil, diameter: 4, pressure: 0, speed: 0))
    precondition(PenFeel.pooling(.pencil, dwell: 2) == 1)
    // Hold to straighten: a wobbly line snaps; a curve, a short dash and a zigzag do not.
    let wobbly = (0..<100).map { i -> VectorInkSample in
        let x = Double(i)
        let radius = 1.0 + Double(i % 3) * 0.2
        return VectorInkSample(x: x, y: sin(x / 6) * 2, radius: radius, time: x / 100)
    }
    precondition(InkStraightener.isLine(wobbly))
    let arc = (0...60).map { i in VectorInkSample(x: 50 * cos(Double(i) * .pi / 60), y: 50 * sin(Double(i) * .pi / 60), radius: 1) }
    precondition(!InkStraightener.isLine(arc))
    precondition(!InkStraightener.isLine(Array(wobbly.prefix(20))), "a short dash stays as written")
    var zigzag: [VectorInkSample] = []
    for i in 0..<100 {
        let step = i % 20 < 10 ? i % 10 : 10 - i % 10
        let x = Double(step) * 5 + Double(i) * 0.4
        zigzag.append(VectorInkSample(x: x, y: 0, radius: 1))
    }
    precondition(!InkStraightener.isLine(zigzag))
    let straight = InkStraightener.line(wobbly)
    precondition(straight.first!.x == 0 && abs(straight.last!.x - 99) < 1e-9 && abs(straight.last!.y - wobbly.last!.y) < 1e-9)
    let slope = (straight.last!.y - straight.first!.y) / (straight.last!.x - straight.first!.x)
    precondition(straight.allSatisfy { abs($0.y - slope * $0.x) < 1e-9 } && Set(straight.map(\.radius)).count == 1)
    let moved = InkStraightener.line(wobbly, to: VectorInkSample(x: 0, y: 80, radius: 1))
    precondition(abs(moved.last!.y - 80) < 1e-9 && moved.allSatisfy { abs($0.x) < 1e-9 })
    // Each pen sounds like itself: graphite crackles, a fountain pen glides.
    precondition(WritingVoice.voice(for: .pencil).catches > WritingVoice.voice(for: .dip).catches && WritingVoice.voice(for: .fountain).catches == 0)
    precondition(Set(PenKind.allCases.map { WritingVoice.voice(for: $0) }).count == PenKind.allCases.count)
    // Finished strokes keep only the samples they need, and stay within a fraction of a point.
    var denseLine: [VectorInkSample] = []
    for i in 0..<1000 { denseLine.append(VectorInkSample(x: Double(i) * 0.25, y: 10, radius: 2)) }
    precondition(PenFeel.simplify(denseLine).count == 2)
    var circle: [VectorInkSample] = []
    for i in 0...720 {
        let angle = Double(i) * .pi / 360
        circle.append(VectorInkSample(x: 100 + 40 * cos(angle), y: 100 + 40 * sin(angle), radius: 1.5 + 0.5 * sin(angle * 3)))
    }
    let kept = PenFeel.simplify(circle)
    precondition(kept.count < circle.count / 4 && kept.count > 20, "\(kept.count)")
    for s in circle {
        var nearest = Double.infinity
        for (a, b) in zip(kept, kept.dropFirst()) {
            let dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length > 0 ? max(0, min(1, ((s.x - a.x) * dx + (s.y - a.y) * dy) / length)) : 0
            nearest = min(nearest, hypot(s.x - a.x - t * dx, s.y - a.y - t * dy))
        }
        precondition(nearest <= PenFeel.simplifyTolerance + 1e-9)
    }
    precondition(kept.first! == circle.first! && kept.last! == circle.last!)
    // The pencil tilted over shades a much broader band.
    let upright = PenFeel.radius(.pencil, diameter: 2, pressure: 0.5, speed: 0, altitude: .pi / 2)
    let tilted = PenFeel.radius(.pencil, diameter: 2, pressure: 0.5, speed: 0, altitude: 0.3)
    precondition(tilted > upright * 3)
    let finelinerTilted = PenFeel.radius(.fineliner, diameter: 2, pressure: 0.5, speed: 0, altitude: 0.3)
    let finelinerUpright = PenFeel.radius(.fineliner, diameter: 2, pressure: 0.5, speed: 0)
    precondition(finelinerTilted == finelinerUpright)
    // Pressure jitter no longer ripples the line: the settled pressure moves far less than the raw force.
    var settling = InkStabilizer()
    var pressureSwing = 0.0
    for i in 0..<240 {
        let raw = 0.5 + (i % 2 == 0 ? 0.08 : -0.08)
        let out = settling.filter(x: Double(i), y: 0, pressure: raw, time: Double(i) / 240)
        if i > 30 { pressureSwing = max(pressureSwing, abs(out.pressure - 0.5)) }
    }
    precondition(pressureSwing < 0.03, "pressure jitter of 0.08 left \(pressureSwing)")
    // A real swell still shows within about 50 ms.
    var swelling = InkStabilizer()
    var swelled = 0.0
    for i in 0..<24 { swelled = swelling.filter(x: Double(i), y: 0, pressure: i == 0 ? 0.2 : 0.9, time: Double(i) / 240).pressure }
    precondition(swelled > 0.8, "a swell reached only \(swelled)")
    // The width changes no faster than the nib can: at most widthSlope per point travelled.
    let before = VectorInkSample(x: 0, y: 0, radius: 1)
    precondition(abs(PenFeel.steadyRadius(3, after: before, at: 1, 0) - (1 + PenFeel.widthSlope + 0.02)) < 1e-9)
    precondition(PenFeel.steadyRadius(1.1, after: before, at: 1, 0) == 1.1)
    precondition(PenFeel.steadyRadius(3, after: nil, at: 1, 0) == 3)
    // The plain pen keeps an even line: light writing is still at least 45% of its width.
    precondition(PenFeel.plainRadius(diameter: 4, pressure: 0, gamma: 1) == 0.9)
    precondition(PenFeel.plainRadius(diameter: 4, pressure: 1, gamma: 1) == 2)
    // The new pens: ballpoint nearly even, sketch pen very pressure-sensitive, the inker steady (KAN-97).
    func spread(_ kind: PenKind) -> Double {
        PenFeel.radius(kind, diameter: 4, pressure: 1, speed: 100) / PenFeel.radius(kind, diameter: 4, pressure: 0.1, speed: 100)
    }
    precondition(spread(.ballpoint) < 1.3 && spread(.sketch) > 3 && spread(.inker) > spread(.ballpoint) && spread(.inker) < 1.5)
    // KAN-97: the inker keeps its width when fast.
    precondition(PenFeel.radius(.inker, diameter: 4, pressure: 0.6, speed: 900) == PenFeel.radius(.inker, diameter: 4, pressure: 0.6, speed: 50))
    // The sketch pen tapers in as it lands; the others, the inker too, start at full width.
    precondition(PenFeel.landingFactor(.sketch, diameter: 2, travelled: 0) == 0.2)
    precondition(PenFeel.landingFactor(.sketch, diameter: 2, travelled: 6) == 1)
    precondition(PenFeel.landingFactor(.inker, diameter: 2, travelled: 0) == 1)
    precondition(PenFeel.landingFactor(.ballpoint, diameter: 2, travelled: 0) == 1 && PenFeel.landingFactor(nil, diameter: 2, travelled: 0) == 1)
    // The steady inker still tapers a quick flick, lighter than the dip pen's hairline.
    let inkerEnd = PenFeel.taperEnd(line(speed: 800), kind: .inker).last!.radius
    precondition(inkerEnd < 1.5 && inkerEnd > PenFeel.taperEnd(line(speed: 800), kind: .dip).last!.radius)
    precondition(PenKind.allCases.allSatisfy { PenFeel.pooling($0, dwell: 0) == 1 })
    // A streaky parallel nib inks five bands with gaps between them, and only the streaky one does.
    let streaky = PenFeel.profile(.parallel, width: 10, streaky: true).nib!
    precondition(streaky.streaks == true && PenFeel.profile(.parallel, width: 10).nib!.streaks == nil)
    let nibStroke = [VectorInkSample(x: 0, y: 0, radius: 5), VectorInkSample(x: 0, y: 20, radius: 5)]
    var solidParts = 0, streakyParts = 0
    PenFeel.profile(.parallel, width: 10).nib!.polygons(nibStroke) { _ in solidParts += 1 }
    streaky.polygons(nibStroke) { _ in streakyParts += 1 }
    precondition(solidParts == 3 && streakyParts == 15, "nib parts \(solidParts) and \(streakyParts)")
    writingResponseTest()
    // The guides follow the Parallel pen's width unless told not to.
    let guides = CalligraphyRuling(nibWidth: 4)
    let followed = guides.matching(penWidth: 3.8 * PenFeel.pointsPerMillimetre)!
    precondition(abs(followed.nibWidth - 10.77) < 0.01 && followed.valid)
    precondition(followed.matching(penWidth: 3.8 * PenFeel.pointsPerMillimetre) == nil, "already the pen's size")
    var fixedGuides = guides; fixedGuides.followsPen = false
    precondition(fixedGuides.matching(penWidth: 10) == nil)
    precondition(guides.matching(penWidth: 6.0 * PenFeel.pointsPerMillimetre)!.nibWidth == 17.01)
    print("PASS: steady pressure, smooth width, curved strokes and the new pens")
    // Saving after a stroke reuses the strokes already encoded, and reads back the same.
    var inkCache = VectorInkArtwork.EncodedStrokes()
    var cachedInk = VectorInkArtwork()
    for index in 0..<3 {
        let samples = (0..<5).map { VectorInkSample(x: Double($0 * 10 + index), y: Double(index * 30), radius: 1.5, pressure: 0.5) }
        cachedInk.strokes.append(VectorInkStroke(samples: samples, rgba: [0.1, 0.2, 0.3, 1], curveFit: true))
    }
    let firstSave = cachedInk.encoded(reusing: &inkCache)!
    let firstBack = (try? VectorInkArtwork.decode(firstSave))
    precondition(firstBack == cachedInk && inkCache.count == 3, "encoded ink reads back")
    cachedInk.strokes[1].rgba = [1, 0, 0, 1]
    cachedInk.strokes.removeFirst()
    let secondSave = cachedInk.encoded(reusing: &inkCache)!
    let secondBack = (try? VectorInkArtwork.decode(secondSave))
    precondition(secondBack == cachedInk && inkCache.count == 2, "a changed or removed stroke is encoded again")
    let emptySave = VectorInkArtwork().encoded(reusing: &inkCache)!
    precondition(((try? VectorInkArtwork.decode(emptySave))) == VectorInkArtwork())
    print("PASS: saving ink after a stroke encodes only the new stroke")
    // Manuscript inks: distinct, valid colours.
    precondition(Set(ManuscriptInk.allCases.map(\.hex)).count == ManuscriptInk.allCases.count)
    precondition(ManuscriptInk.allCases.allSatisfy { $0.hex.count == 6 && UInt32($0.hex, radix: 16) != nil })
    // A nib ladder: x-height squares one nib wide at the start of each line, inside the margins.
    var laddered = CalligraphyRuling(); laddered.nibWidth = 4; laddered.ladder = true
    let plain = CalligraphyRuling(nibWidth: 4)
    let ladderLines = laddered.segments(width: 600, height: 400)
    let plainLines = plain.segments(width: 600, height: 400)
    let lines = plainLines.filter { $0.kind == .baseline }.count
    precondition(ladderLines.count == plainLines.count + lines * 5 * 4, "\(ladderLines.count) vs \(plainLines.count)")
    precondition(ladderLines.allSatisfy { min($0.x0, $0.x1) >= 24 - 1e-9 && max($0.y0, $0.y1) <= 376 + 1e-9 })
    let decoded = try! JSONDecoder().decode(CalligraphyRuling.self, from: JSONEncoder().encode(laddered))
    precondition(decoded.ladder == true)
    // Find my pressure: a light hand gets a curve that lifts its pressure, a heavy hand one that
    // calms it; either way the ordinary pressure lands half way.
    var lightHand: [Double] = []
    var heavyHand: [Double] = []
    for i in 0..<300 {
        let wobble = Double(i % 7) * 0.01
        lightHand.append(0.22 + wobble)
        heavyHand.append(0.72 + wobble)
    }
    let lightGamma = PressureCalibration.gamma(lightHand)!
    let heavyGamma = PressureCalibration.gamma(heavyHand)!
    precondition(lightGamma < 0.8 && heavyGamma > 1.3, "\(lightGamma) \(heavyGamma)")
    let typicalLight = PressureCalibration.typical(lightHand)!
    precondition(abs(pow(typicalLight, lightGamma) - 0.5) < 0.02 || lightGamma == 0.5)
    precondition(PressureCalibration.gamma(Array(lightHand.prefix(50))) == nil, "too few readings")
    precondition(PressureCalibration.name(for: heavyGamma).contains("firm") || PressureCalibration.name(for: heavyGamma).contains("Firm"))
    precondition(PressureCalibration.name(for: 1.02) == "Neutral")
    print("PASS: pens: parallel nib, pressure and speed, pooling, tapered lifts, steady lines, dip ink, pencil, straight lines, pen sounds, light strokes, shading, inks, nib ladder, pressure")
}
penFeelTest()

func organisingTest() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Lisbon")!
    let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
    let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 20))!
    // Reminder chips: times later today, nil once passed, tomorrow morning at nine.
    precondition(ReminderChoice.inAnHour.date(from: noon, calendar: calendar) == noon.addingTimeInterval(3600))
    precondition(calendar.component(.hour, from: ReminderChoice.thisAfternoon.date(from: noon, calendar: calendar)!) == 14)
    precondition(ReminderChoice.thisAfternoon.date(from: evening, calendar: calendar) == nil)
    precondition(ReminderChoice.thisEvening.date(from: evening, calendar: calendar) == nil)
    let tomorrow = ReminderChoice.tomorrowMorning.date(from: evening, calendar: calendar)!
    precondition(calendar.component(.day, from: tomorrow) == 17 && calendar.component(.hour, from: tomorrow) == 9)
    // Across the end of the year.
    let newYearsEve = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 22))!
    let firstMorning = ReminderChoice.tomorrowMorning.date(from: newYearsEve, calendar: calendar)!
    precondition(calendar.component(.year, from: firstMorning) == 2027 && calendar.component(.day, from: firstMorning) == 1)

    // Routines: due on chosen weekdays, ticks kept per day and forgotten after two weeks.
    var weekdays = Routine(name: "Study", items: [RoutineItem(text: "Read")])
    weekdays.days = [2, 3, 4, 5, 6]
    let wednesday = noon  // 16 December 2026 is a Wednesday
    let sunday = calendar.date(byAdding: .day, value: 4, to: wednesday)!
    precondition(weekdays.isDue(on: wednesday, calendar: calendar) && !weekdays.isDue(on: sunday, calendar: calendar))
    precondition(Routine(name: "Any", items: []).isDue(on: sunday, calendar: calendar))
    var state = OrganisingState()
    let item = weekdays.items[0].id
    state.toggleTick(item, on: wednesday, calendar: calendar)
    precondition(state.isTicked(item, on: wednesday, calendar: calendar))
    let thursday = calendar.date(byAdding: .day, value: 1, to: wednesday)!
    precondition(!state.isTicked(item, on: thursday, calendar: calendar), "a new day starts fresh")
    let later = calendar.date(byAdding: .day, value: 20, to: wednesday)!
    state.toggleTick(item, on: later, calendar: calendar)
    precondition(state.ticks.count == 1 && !state.isTicked(item, on: wednesday, calendar: calendar))
    state.toggleTick(item, on: later, calendar: calendar)
    precondition(state.ticks.isEmpty)

    // Now: Later set aside, reminders for today first, today's pages, the rest still open.
    let notebook = UUID(), page = UUID(), layer = UUID(), oldPage = UUID()
    func task(_ line: Int, _ text: String, on pageID: UUID, made: Date?, done: Bool = false) -> ActionItem {
        ActionItem(notebookID: notebook, notebookTitle: "Work", pageID: pageID, pageName: "p", pageCreated: made,
                   layerID: layer, line: line, text: text, done: done)
    }
    let yesterday = calendar.date(byAdding: .day, value: -1, to: noon)!
    let items = [task(0, "Today's page task", on: page, made: noon),
                 task(1, "Old task", on: oldPage, made: yesterday),
                 task(2, "Reminded", on: oldPage, made: yesterday),
                 task(3, "Parked", on: oldPage, made: yesterday),
                 task(4, "Finished", on: page, made: noon, done: true)]
    state.routines = [weekdays]
    state.update(items[2]) { $0.remindAt = noon.addingTimeInterval(1800) }
    state.update(items[3]) { $0.later = true }
    state.update(items[1]) { $0.steps = [TaskStep(text: "Open the file", done: true), TaskStep(text: "Write one line")] }
    let summary = NowList.build(items: items, state: state, now: noon, calendar: calendar)
    precondition(summary.today.map(\.text) == ["Reminded", "Today's page task"], "\(summary.today.map(\.text))")
    precondition(summary.open.map(\.text) == ["Old task"] && summary.later.map(\.text) == ["Parked"])
    precondition(summary.routines.map(\.name) == ["Study"])
    precondition(NowList.build(items: items, state: state, now: sunday, calendar: calendar).routines.isEmpty)
    precondition(state.detail(for: items[1])?.nextStep?.text == "Write one line")
    // Clearing a detail drops it rather than keeping an empty record.
    state.update(items[3]) { $0.later = nil }
    precondition(state.details[items[3].id] == nil)

    // A task that moved down a line keeps its reminder; one that is gone loses it.
    let moved = ActionItem(notebookID: notebook, notebookTitle: "Work", pageID: oldPage, pageName: "p", pageCreated: yesterday,
                           layerID: layer, line: 7, text: "Reminded", done: false)
    precondition(state.rekey(against: [items[0], items[1], moved]))
    precondition(state.details[moved.id]?.remindAt != nil && state.details[items[2].id] == nil)
    precondition(!state.rekey(against: [items[0], items[1], moved]))
    precondition(state.rekey(against: []) && state.details.isEmpty)

    // Stored and read back; an older file without newer fields still reads.
    state.stopNotes[notebook.uuidString] = StopNote(text: "Halfway down page 3", date: noon, pageID: page)
    state.inboxID = UUID()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("organising-\(UUID().uuidString)")
    let store = OrganisingStore(notebooks: folder)
    precondition(store.load() == OrganisingState())
    try! store.save(state)
    precondition(store.load() == state)
    try? FileManager.default.removeItem(at: folder)

    // The focus timer ring: a quarter turn is 15 minutes, a full turn the hour.
    precondition(FocusTimer.minutes(forAngle: Double.pi / 2) == 15)
    precondition(FocusTimer.minutes(forAngle: 2 * Double.pi - 0.0001) == 60)
    precondition(FocusTimer.minutes(forAngle: 0.001) == 1)
    let end = noon.addingTimeInterval(600)
    precondition(abs(FocusTimer.remainingFraction(end: end, length: 1200, now: noon) - 0.5) < 1e-9)
    precondition(FocusTimer.label(end: end, now: noon) == "10:00" && FocusTimer.label(end: end, now: end.addingTimeInterval(5)) == "0:00")
    precondition(FocusTimer.label(end: end, now: end.addingTimeInterval(-0.4)) == "0:01")
    print("PASS: organising: reminders, routines by weekday, Now, steps, moved tasks, store, focus timer")
}
organisingTest()
do {
    // Sorting a notebook: several pages to the start or the end, in their order; taking several out.
    var document = DomainDocument()
    document.pages = (0..<6).map { index in var page = DomainPage(); page.name = "P\(index)"; return page }
    let ids = document.pages.map(\.id)
    try DomainCommand.movePages([ids[4], ids[2]], to: 0).apply(to: &document)
    precondition(document.pages.map(\.name) == ["P2", "P4", "P0", "P1", "P3", "P5"])
    try DomainCommand.movePages([ids[2], ids[0]], to: 99).apply(to: &document)
    precondition(document.pages.map(\.name) == ["P4", "P1", "P3", "P5", "P2", "P0"])
    try DomainCommand.movePages([ids[5]], to: 1).apply(to: &document)
    precondition(document.pages.map(\.name) == ["P4", "P5", "P1", "P3", "P2", "P0"])
    do { try DomainCommand.movePages([UUID()], to: 0).apply(to: &document); preconditionFailure("unknown page") } catch {}
    document.selectedPageID = ids[1]; document.ribbonPageID = ids[3]
    try DomainCommand.removePages([ids[1], ids[3]]).apply(to: &document)
    precondition(document.pages.map(\.name) == ["P4", "P5", "P2", "P0"] && document.ribbonPageID == nil && document.selectedPageID == ids[2])
    do { try DomainCommand.removePages(document.pages.map(\.id)).apply(to: &document); preconditionFailure("keeps one page") } catch {}
    var history = try DomainHistory(document: document)
    try history.execute([.movePages([ids[0]], to: 0)])
    precondition(history.document.pages.first?.id == ids[0]); history.undo(); precondition(history.document.pages.first?.id == ids[4])
    print("PASS: page sorting: several pages to the start, end or a place, taken out together, with undo")
}

func companionPadTest() {
    // Every context has a full standard set; a stored set reads back, a damaged one falls back.
    for context in PadContext.allCases {
        let set = PadSet.standard(context)
        precondition(set.buttons.count == PadSet.slots)
        precondition(PadSet.decode(set.encoded(), context: context) == set)
    }
    precondition(PadSet.decode("not json", context: .draw) == PadSet.standard(.draw))
    let short = PadSet(buttons: [.hold(.erase)], dial: .opacity, latch: true)
    precondition(short.buttons.count == PadSet.slots && short.buttons.last == .empty)
    let changed = short.replacing(slot: 5, with: .tap(.timer))
    precondition(changed.buttons[5] == .tap(.timer) && PadSet.decode(changed.encoded(), context: .write) == changed)
    precondition(short.replacing(slot: 9, with: .tap(.undo)) == short)
    // A set saved with fewer buttons is filled to six.
    let partial = #"{"buttons":[{"tap":{"_0":"Undo"}}],"dial":"Pages"}"#
    let read = PadSet.decode(partial, context: .read)
    precondition(read.dial == .pages && read.buttons.count == PadSet.slots && read.latch == false, "\(read)")
    precondition(Set(PadButton.choices.map(\.id)).count == PadButton.choices.count)
    precondition(PadHold.lasso.keepsAfterRelease && !PadHold.erase.keepsAfterRelease)
    precondition(PadHold.newLayer.keepsAfterRelease && !PadHold.movePage.keepsAfterRelease)
    precondition(PadHold.thinner.sizeFactor == 0.5 && PadHold.thicker.sizeFactor == 2 && PadHold.straightLine.sizeFactor == 1)
    precondition(PadButton.choices.contains(.tap(.lastTool)) && PadDial.allCases.contains(.zoom))
    // The dial: 15° a step, part-steps carried over, wrap-around taken the short way.
    var dial = DialStepper()
    precondition(dial.steps(turning: 10) == 0)
    precondition(dial.steps(turning: 10) == 1)
    precondition(dial.steps(turning: -40) == -2)
    precondition(dial.steps(turning: 350) == -1, "350° clockwise is 10° back, completing a step back")
    dial.reset()
    precondition(dial.carried == 0 && dial.steps(turning: 45) == 3)
    print("PASS: companion pad: standard sets, storage, slots, dial steps")
}
companionPadTest()

bookAnchoringTest()
try bookHighlightsExportTest()
try bookDuplicatesTest()
pdfGeometryTest()
unreadablePagesTest()
exportDestinationTest()
featureTourTest()
brushIntenseTest()
imageCacheBudgetTest()
sessionGuardTest()
storageGuardTest()
notebookFormatFixturesTest()
localeIndependenceTest()
storageUsageTest()
brokenFilesTest()
importFuzzTest()
reanchorReasonsTest()
pdfColumnsTest()
pageListTest()
circleSelectTest()
visibleHairlineTest()
eraseRemnantTest()
parallelDirectionTest()
strokeTimingTest()
strokeWrittenDateTest()
inkFlowTest()
inkToneTest()
inkShadingShapeTest()
inkShadingKeptTest()
inkShadingSettingsTest()
inkDryingTest()
pageAgeTest()
agedInkTest()
inkEdgeTest()
showThroughTest()
scribesKnifeTest()
swatchBookTest()
try originalFilesTest()
try libraryArchiveTest()
homeBackupTest()
calendarNotebooksTest()
try automaticBackupTests()
unreadHandwritingTest()
inkReplayTest()
penScriptTest()
penPressureTest()
pageBreakTest()
deepLinkTest()
forgivingSearchTest()
try unifiedSearchTest()
try themesTest()
try themeGraphTest()
try manuscriptPaletteTest()
try manuscriptTypeTest()
try navigationMapTest()
lightboxLetterTest()
try lightboxSheetTest()
try skyTodayTest()
try homeSummaryTest()
try notebookAppearanceTest()
try notebookCreationTest()
notebookExportCompatibilityTest()
readerSpreadTest()
verifyLocalConnections()
try collectionSearchTest()
try spaceListTest()
notebookStartTest()
notebookSortingTest()
drawingPaletteLayoutTest()
try personalDeskTest()
try sheetTransferTest()
try readerThemeContrastTest()

do {
    precondition(PDFGeometry.usable(CGRect(x: -50, y: 0, width: 595, height: 842)))
    precondition(!PDFGeometry.usable(.infinite) && !PDFGeometry.usable(.zero))
    for invalid in [Double.nan, Double.infinity, Double.greatestFiniteMagnitude, -1, 0] {
        precondition(!PDFGeometry.canRender(CGSize(width: invalid, height: 200)))
        let image = PDFFigure(name: "invalid", page: 0, x: 0, y: 0, width: invalid, height: 5, pageWidth: 600, pageHeight: 800)
        precondition(PDFReflow.keptFigures([image], lines: []).isEmpty)
    }
    precondition(PDFGeometry.canRender(CGSize(width: 1800, height: 900)))
    precondition(!PDFGeometry.canRender(CGSize(width: 10000, height: 10000)))
    let initial = WritingResponseProfile.Response(steadiness: 0.42, pressure: 1.1, corners: false, speedGain: 1.25)
    let writing = WritingResponseProfile.everyday
    let stored = writing.saving(initial, in: Data())
    let lettering = WritingResponseProfile.lettering.response(in: stored, fallback: initial)
    precondition(lettering.corners)
    let both = WritingResponseProfile.lettering.saving(lettering, in: stored)
    precondition(writing.response(in: both, fallback: lettering) == initial)
    precondition(WritingResponseProfile.sketch.response(in: both, fallback: initial).steadiness == 0.25)
    print("PASS: PDF geometry rejection and independent Pencil response profiles")
}

do {
    var first = ReadingSplit(book: UUID(), notebook: UUID(), width: 0.8, height: 0.6, below: false)
    var second = ReadingSplit(book: UUID(), notebook: first.notebook, width: 0.6, height: 0.6, below: true)
    second.fittedPage = UUID()
    first.viewport = StoredPassage(pageID: UUID(), x: 220, y: 500, scale: 1.5, angle: 0, updated: Date(timeIntervalSinceReferenceDate: 123))
    let data = second.saving(to: first.saving(to: Data()))
    precondition(first.restored(from: data).viewport == first.viewport)
    precondition(second.restored(from: data).viewport == nil)
    precondition(second.restored(from: data).fittedPage == second.fittedPage)
    for theme in [BookTypography.Theme.graphite, .midnight] {
        let settings = BookTypography(theme: theme)
        let encoded = try! JSONEncoder().encode(settings)
        precondition(settings.dark == true && (try? JSONDecoder().decode(BookTypography.self, from: encoded)) == settings)
    }
    print("PASS: paired note viewport and dark reading themes")
}

do {
    for zoom in [1.5, 2.5, 5.0] {
        let width = 1 / zoom
        let start = WritingViewport.lineStart(visibleWidth: width)
        var window = WritingViewport(x: start, y: 0.15, zoom: zoom)
        for line in 1...3 {
            for _ in 0..<10 {
                let edge = min(0.92, window.x + 0.4 * width)
                let moved = window.advancing(at: edge, visibleWidth: width, pageHeight: 800, spacing: 32)
                if moved == window { break }
                precondition(moved.x > window.x && moved.y == window.y)
                precondition(moved.x - width / 2 <= edge)
                window = moved
            }
            precondition(abs(window.x + width / 2 - 0.95) < 0.0001)
            let manual = window.nextLine(pageHeight: 800, spacing: 32)
            window = window.advancing(at: 0.94, visibleWidth: width, pageHeight: 800, spacing: 32)
            precondition(window == manual && abs(window.x - width / 2 - 0.05) < 0.0001)
            precondition(abs(window.y - (0.15 + Double(line) * 0.04)) < 0.0001)
        }
    }
    let last = WritingViewport(x: 0.9, y: 0.99)
    precondition(last.advancing(at: 0.95, visibleWidth: 0.4, pageHeight: 800, spacing: 32) == last)
    precondition(last.nextLine(pageHeight: 0, spacing: 32) == last)
    print("PASS: three writing lines at three zoom levels retain margins, overlap and baseline spacing")
}

do {
    let page = PageAddress(notebookID: UUID(), pageID: UUID())
    let book = UUID()
    let first = WritingPlace.Key(page: page, book: book)
    let second = WritingPlace.Key(page: page, book: UUID())
    let solo = WritingPlace.Key(page: page, book: nil)
    let line = WritingViewport(x: 0.65, y: 0.34, zoom: 4.5)
    let following = line.nextLine(pageHeight: 800, spacing: 32)
    var data = WritingPlace(key: first, window: line).saving(to: Data("broken".utf8))
    data = WritingPlace(key: second, window: following).saving(to: data)
    data = WritingPlace(key: solo, window: WritingViewport()).saving(to: data)
    precondition(WritingPlace.restore(first, from: data) == line)
    precondition(WritingPlace.restore(second, from: data) == following)
    precondition(WritingPlace.restore(solo, from: data) == WritingViewport())
    var other = page
    other.notebookID = UUID()
    precondition(WritingPlace.restore(.init(page: other, book: book), from: data) == nil)
    for invalid in [WritingViewport(x: .nan), WritingViewport(y: -1), WritingViewport(zoom: 6)] {
        precondition(WritingPlace(key: first, window: invalid).saving(to: data) == data)
    }
    data = WritingPlace(key: first, window: following).saving(to: data)
    precondition(WritingPlace.restore(first, from: data) == following)
    for _ in 0..<(WritingPlace.limit - 1) {
        other.pageID = UUID()
        data = WritingPlace(key: .init(page: other, book: book), window: line).saving(to: data)
    }
    precondition(WritingPlace.restore(first, from: data) == following)
    precondition(WritingPlace.restore(solo, from: data) == nil)
    print("PASS: writing zoom resumes independently per page and book with bounded, validated local history")
}

do {
    var original = InkStabilizer.writing(steadiness: 0.6, zoom: 1, pressureSensitive: true)
    var natural = original
    natural.natural = true
    for i in 0...4 {
        let x = Double(i) * 0.25
        let light = original.filter(x: x, y: 0, pressure: 0.3 + x * 0.02, time: Double(i) / 240)
        let tuned = natural.filter(x: x, y: 0, pressure: 0.3 + x * 0.02, time: Double(i) / 240)
        precondition(abs(light.pressure - tuned.pressure) < 0.00001)
    }
    for i in 1...4 {
        let y = Double(i) * 0.25
        let old = original.filter(x: 1, y: y, pressure: 0.9, time: Double(i + 4) / 240)
        let new = natural.filter(x: 1, y: y, pressure: 0.9, time: Double(i + 4) / 240)
        precondition(new.pressure > old.pressure && new.pressure <= 0.9)
        if i == 4 { precondition(new.x == 1 && new.y == 1) }
    }
    func end(_ speed: Double, _ zoom: Double, _ pen: PenKind) -> Double {
        let samples = (0..<12).map { i in VectorInkSample(x: Double(i) * speed / 120, y: 0, radius: 2, time: Double(i) / 120) }
        return PenFeel.taperEnd(samples, kind: pen, natural: true, zoom: zoom).last!.radius
    }
    precondition(end(181, 1, .dip) > 1.99 && end(400, 1, .dip) < 1.9)
    precondition(abs(end(400, 1, .dip) - end(100, 4, .dip)) < 0.00001)
    precondition(end(800, 1, .parallel) == 2)
    precondition(PenFeel.landingFactor(.fountain, diameter: 2, travelled: 0, natural: true) == 0.65)
    precondition(PenFeel.landingFactor(.dip, diameter: 2, travelled: 3, natural: true) == 1)
    precondition(PenFeel.landingFactor(.parallel, diameter: 2, travelled: 0, natural: true) == 1)
    let legacy = WritingResponseProfile.Response(steadiness: 0.4, pressure: 1, corners: true)
    var tuned = legacy
    tuned.natural = true
    let stored = WritingResponseProfile.everyday.saving(legacy, in: Data())
    let updated = WritingResponseProfile.lettering.saving(tuned, in: stored)
    precondition(WritingResponseProfile.everyday.response(in: updated, fallback: tuned) == legacy)
    precondition(WritingResponseProfile.lettering.response(in: updated, fallback: legacy) == tuned)
    print("PASS: natural Pencil response preserves small turns, filters jitter and grades lifts across zoom levels")
}

do {
    let landscape = CGSize(width: 1024, height: 660)
    let panel = PassagePanelLayout()
    let moved = panel.moved(by: CGSize(width: -450, height: 190), in: landscape, folded: false)
    let larger = moved.resized(by: CGSize(width: 90, height: 100), in: landscape)
    let original = moved.frame(in: landscape, folded: false)
    let resized = larger.frame(in: landscape, folded: false)
    precondition(abs(resized.minX - original.minX) < 0.001 && abs(resized.minY - original.minY) < 0.001)
    precondition(resized.width == original.width + 90 && resized.height == original.height + 100)
    for size in [landscape, CGSize(width: 320, height: 700), CGSize(width: 680, height: 200), CGSize(width: 215, height: 92)] {
        for folded in [true, false] {
            for direction in [-1.0, 1.0] {
                let delta = CGSize(width: direction * 2000, height: direction * 2000)
                let state = larger.moved(by: delta, in: size, folded: folded).resized(by: delta, in: size)
                let rect = state.frame(in: size, folded: folded)
                precondition(CGRect(origin: .zero, size: size).contains(rect))
                if folded { precondition(rect.height == 44) }
            }
        }
    }
    precondition(panel.frame(in: .zero, folded: true).isEmpty)
    precondition(panel.moved(by: CGSize(width: CGFloat.nan, height: 0), in: landscape, folded: false) == panel)
    print("PASS: floating passage bounds, resizing, folding and rotation across iPad window sizes")
}

do {
    let first = WritingPreset(name: "Fine", width: 1, opacity: 1, color: [0, 0, 0])
    let second = WritingPreset(name: "Rubric", width: 3, opacity: 0.8, color: [1, 0, 0])
    var hidden = first
    hidden.id = UUID()
    hidden.pinned = false
    let broken = WritingPreset(name: "Missing ink", width: 1, opacity: 1, color: [])
    let favorites = FavoritePenLayout.pinned(in: [hidden, second, broken, first, second])
    precondition(favorites == [second, first])
    for length in [200, 245, 246, 291, 292, 320, 337, 338, 1024] {
        for vertical in [false, true] {
            let size = CGSize(width: vertical ? 500 : length, height: vertical ? length : 500)
            let layout = FavoritePenLayout(size: size, preferVertical: vertical)
            precondition(layout.vertical == vertical && layout.slots * 46 + 16 <= length)
            precondition(layout.favoriteCount == (length < 246 ? 0 : length < 292 ? 1 : length < 338 ? 2 : 3))
        }
    }
    let short = FavoritePenLayout(size: CGSize(width: 320, height: 120), preferVertical: true)
    precondition(!short.vertical && short.favoriteCount == 2)
    precondition(FavoritePenLayout(size: .zero, preferVertical: true).slots == 1)
    print("PASS: pinned pen order, duplicate filtering and floating palette capacity in both orientations")
}

do {
    for finish in PaperFinish.allCases {
        let normal = PaperGrain.tile(finish, size: 32)
        let flat = PaperGrain.tile(finish, size: 32, strength: .flat)
        let light = PaperGrain.tile(finish, size: 32, strength: .light)
        let strong = PaperGrain.tile(finish, size: 32, strength: .strong)
        precondition(flat.allSatisfy { $0 == 1 })
        for i in normal.indices {
            let delta: Float = normal[i] - 1
            let faint: Float = 1 + delta * 0.5
            let vivid: Float = 1 + delta * 1.5
            precondition(abs(light[i] - faint) < Float(0.000001))
            precondition(abs(strong[i] - vivid) < Float(0.000001))
        }
    }
    precondition(GrainStrength(stored: nil) == .standard && GrainStrength(stored: 999) == .standard)
    var doc = DomainDocument()
    doc.grainPercent = 150
    doc.pages[0].grainPercent = 0
    var history = try DomainHistory(document: doc)
    try history.execute([.addPage(DomainPage())])
    var own = DomainPage()
    own.grainPercent = 100
    try history.execute([.insertPage(own, after: doc.pages[0].id)])
    let previous = history.document.pages.map(\.grainPercent)
    precondition(previous == [0, 100, 150])
    try history.execute([.setPaperFinish("Cotton")])
    precondition(history.document.pages.allSatisfy { $0.grainPercent == 150 })
    history.undo()
    let data = try JSONEncoder().encode(history.document)
    let saved = try JSONDecoder().decode(DomainDocument.self, from: data)
    precondition(saved.grainPercent == 150 && saved.pages.map(\.grainPercent) == previous)
    for pen in PenKind.allCases {
        precondition(PenFeel.deposition(pen, pressure: 0.1, speed: 10) == 1)
        precondition(PenFeel.deposition(pen, pressure: 1, speed: 300) == 1)
        let wet = PenFeel.deposition(pen, pressure: 1, speed: 0)
        precondition(wet <= 1.10 && (wet > 1) == (pen == .dip || pen == .fountain))
    }
    print("PASS: paper grain levels, independent page defaults, bulk undo and bounded nib deposition")
}

do {
    let book = UUID()
    func link(_ lower: Int, _ upper: Int) -> BookLink {
        BookLink(bookID: book, start: BookPosition(chapter: 0, block: 0, offset: lower),
                 end: BookPosition(chapter: 0, block: 0, offset: upper))
    }
    let target = link(10, 20)
    func note(_ source: BookLink) -> DomainLayer {
        var layer = DomainLayer(name: "Note", kind: .text)
        layer.bookLink = source
        layer.payload = Data(repeating: 65, count: 2048)
        return layer
    }
    var foreign = target
    foreign.bookID = UUID()
    var unrelated = DomainPage()
    unrelated.layers = [note(foreign), note(link(0, 10)), note(link(20, 30))]
    var nested = DomainPage()
    var group = DomainLayer(name: "Group", kind: .group)
    group.children = [note(link(9, 12)), note(link(18, 23))]
    nested.layers = [group]
    var second = DomainPage()
    second.layers = [note(target)]
    var last = DomainPage()
    last.layers = [note(link(12, 14))]
    let pages = [unrelated, nested, second, last]
    precondition(target.notePageIDs(in: pages) == [nested.id, second.id, last.id])
    precondition(target.notePageIDs(in: pages, limit: 2) == [nested.id, second.id])
    precondition(target.notePageIDs(in: [unrelated, nested], limit: 2) == [nested.id])
    precondition(target.notePageIDs(in: [unrelated]).isEmpty)
    print("PASS: linked note lookup preserves page order, nested quotes, unique matches and ambiguity")

    if CommandLine.arguments.contains("--measure-links") {
        let fixture = (0..<498).map { _ -> DomainPage in
            var page = DomainPage()
            page.layers = [note(foreign), note(link(0, 10)), note(link(20, 30))]
            return page
        } + [nested, second]
        func priorLookup() -> [UUID] {
            fixture.filter { page in
                let quotes = LayerTree.rows(page.layers).compactMap { row -> (BookLink, String, Double)? in
                    guard row.layer.kind == .text, let source = row.layer.bookLink else { return nil }
                    let text = row.layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                    return (source, text, row.layer.textBox?.y ?? 0)
                }.sorted { $0.2 < $1.2 }
                return quotes.contains { $0.0.bookID == book && $0.0.start < target.end && target.start < $0.0.end }
            }.map(\.id)
        }
        func measure(_ lookup: () -> [UUID]) -> Double {
            var times = [Double]()
            for _ in 0..<31 {
                let start = ProcessInfo.processInfo.systemUptime
                let ids = lookup()
                let elapsed = ProcessInfo.processInfo.systemUptime - start
                precondition(ids == [nested.id, second.id])
                times.append(elapsed * 1000)
            }
            return times.sorted()[15]
        }
        let old = measure(priorLookup)
        let new = measure { target.notePageIDs(in: fixture) }
        print("500 pages, median of 31 lookups in ms, prior \(old), direct \(new)")
    }
}

do {
    let book = BookBenchmarkFixture.book(seed: 1601, chapters: 2, blocks: 4)
    let start = BookPosition(chapter: 0, block: 0, offset: 0)
    let end = BookPosition(chapter: 0, block: 1, offset: 0)
    let link = BookLink(bookID: book.id, start: start, end: end)
    var state = BookState()
    precondition(state.quoteStatus(link, in: book) == .available)
    var wrong = link
    wrong.bookID = UUID()
    precondition(state.quoteStatus(wrong, in: book) == .invalid)
    var stale = link
    stale.end.offset = Int.max
    precondition(state.quoteStatus(stale, in: book) == .invalid)
    stale.end = start
    precondition(state.quoteStatus(stale, in: book) == .invalid)
    let mark = BookAnnotation(style: .highlight, colorHex: BookMarkColors.quote, start: start, end: end,
                              excerpt: "Test", created: Date(timeIntervalSince1970: 1))
    state.annotations = Array(repeating: mark, count: BookState.maxAnnotations)
    precondition(state.quoteStatus(link, in: book) == .existing)
    var longer = link
    longer.end.block = 2
    precondition(state.quoteStatus(longer, in: book) == .full)
    var page = DomainPage()
    let note = DomainLayer(name: "Handwritten reflection", kind: .text, payload: Data("Original".utf8))
    var index = DomainLayer(name: "Index", kind: .text)
    index.indexText = true
    var other = DomainLayer(name: "Other", kind: .text)
    other.bookLink = wrong
    var group = DomainLayer(name: "Hidden", kind: .group)
    group.children = [note]
    group.visible = false
    page.layers = [group, index, other]
    precondition(page.linkableNotes(for: link).isEmpty)
    page.layers[0].visible = true
    precondition(page.linkableNotes(for: link).map(\.id) == [note.id])
    var doc = DomainDocument()
    doc.pages = [page]
    var history = try DomainHistory(document: doc)
    precondition(LayerTree.edit(&page.layers, note.id) { $0.bookLink = link })
    try history.execute([.replacePage(page)])
    precondition(page.linkableNotes(for: link).isEmpty)
    precondition(LayerTree.find(history.document.pages[0].layers, note.id)?.payload == note.payload)
    history.undo()
    precondition(history.document.pages == doc.pages)
    print("PASS: invalid anchors, duplicate quote at capacity, hidden and generated layers, non-destructive relinking")
}

// Study workspace geometry
do {
    let pair = ReadingSplit(book: UUID(), notebook: UUID(), width: 0.8, height: 0.75, below: false)
    func geometry(_ width: Double, _ split: ReadingSplit) -> ReadingGeometry {
        ReadingGeometry(width: width, height: 600, split: split)
    }
    precondition(geometry(639, pair).axis == .overlay && geometry(639, pair).contentExtent == 639)
    precondition(geometry(640, pair).contentExtent == 300)
    precondition(geometry(1024, pair).contentExtent == 684)
    precondition(geometry(1366, pair).contentExtent == 1026)
    var study = pair
    study.apply(.study)
    precondition(geometry(768, study).contentExtent == 428 && geometry(768, pair).contentExtent == 428)
    precondition(abs(geometry(1024, study).contentExtent - 594.4) < 0.001)
    var portrait = pair
    portrait.below = true
    let stack = ReadingGeometry(width: 580, height: 1024, split: portrait)
    precondition(stack.axis == .vertical && stack.contentExtent == 748)
    precondition(geometry(580, portrait).axis == .overlay)
    portrait.height = 10
    precondition(ReadingGeometry(width: 680, height: 812, split: portrait).panelExtent == 572)
    precondition(geometry(.nan, pair).contentExtent == 0)
    print("PASS: reading geometry, preset limits, divider allowance, portrait and overlay")
}

do {
    let size = CGSize(width: 768, height: 600)
    let card = PassagePanelLayout().frame(in: size, folded: false)
    let tools = CGRect(x: 8, y: 8, width: 250, height: 54)
    let primary = StudyControlsPlacement(in: size, preferLeft: true, obstacles: [card])
    precondition(primary.frame.minX == 8 && primary.frame.minY == 8)
    let alternate = StudyControlsPlacement(in: size, preferLeft: false, obstacles: [card, tools])
    precondition(!alternate.frame.intersects(card) && !alternate.frame.intersects(tools))
    precondition(alternate.frame.maxY == 592)
    let compact = StudyControlsPlacement(in: CGSize(width: 320, height: 240), preferLeft: false, obstacles: [])
    precondition(compact.style == .compact && compact.frame.maxX == 312)
    let blocked = StudyControlsPlacement(in: size, preferLeft: true, obstacles: [CGRect(origin: .zero, size: size)])
    precondition(blocked.style == .docked)
    print("PASS: study controls avoid passage and palette, compact width and docked fallback")
}

do {
    let old = PenFeel.profile(.parallel, width: 2.4 * PenFeel.pointsPerMillimetre, angle: 40,
                              followsRoll: true, relativeRoll: true, streaky: true)
    let fine = WritingToolAdjustment.profile(old, width: 1.5 * PenFeel.pointsPerMillimetre, opacity: 0.4)
    precondition(fine.pen == old.pen && fine.nib == old.nib && fine.curve == old.curve)
    precondition(fine.size == 1.5 * PenFeel.pointsPerMillimetre && fine.opacity == 0.4)
    precondition(old.opacity == 1 && old.size == 2.4 * PenFeel.pointsPerMillimetre)
    precondition(WritingToolAdjustment.profile(old, width: .nan, opacity: .infinity) == old)
    precondition(WritingToolAdjustment.profile(old, width: -1, opacity: 2).size == 0.5)
    var layer = DomainLayer(name: "Parallel", kind: .vectorInk)
    layer.vectorBrushProfile = old
    var document = DomainDocument()
    document.pages[0].layers = [layer]
    var history = try DomainHistory(document: document)
    var next = document.pages[0]
    precondition(LayerTree.edit(&next.layers, layer.id) {
        $0.brushSize = fine.size
        $0.vectorBrushProfile = fine
    })
    try history.execute([.replacePage(next)])
    precondition(LayerTree.find(history.document.pages[0].layers, layer.id)?.vectorBrushProfile == fine)
    history.undo()
    precondition(history.document.pages == document.pages)
    print("PASS: pen adjustments preserve nib geometry and presets, clamp invalid input and undo")
}

do {
    var document = DomainDocument()
    document.pages.append(DomainPage(name: "Study notes"))
    document.selectedPageID = document.pages[1].id
    precondition(NotebookSummary(document).selectedPageNumber == 2)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".grimoire")
    defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    try package.save(document)
    let initial = try package.summary()
    precondition(initial == NotebookSummary(document))
    var next = document
    next.revision += 1
    next.selectedPageID = next.pages[0].id
    try package.save(next)
    let updated = try package.summary()
    precondition(updated.selectedPageNumber == 1)
    let book = BookBenchmarkFixture.book(seed: 51, chapters: 2, blocks: 4)
    var state = BookState()
    state.position = BookPosition(chapter: 1, block: 0, offset: 0)
    let session = StudyResumeSummary(book: book, state: state)
    precondition(session.title == book.title && session.chapter == book.chapters[1].title)
    state.position = BookPosition(chapter: 99, block: 0, offset: 0)
    precondition(StudyResumeSummary(book: book, state: state).chapter == nil)
    precondition(state.position?.chapter == 99)
    print("PASS: selected notebook page summary round trip and source chapter without changing reading position")
}

do {
    let scale = PenWidthScale(current: 3)
    for width in [0.5, 0.8, 1.5, 3, 6.8, 24, 120] {
        precondition(abs(scale.width(at: scale.fraction(for: width)) - width) < 0.000001)
    }
    precondition(scale.fraction(for: 6) > 0.4)
    precondition(scale.width(at: -1) == 0.5)
    precondition(abs(scale.width(at: 2) - 120) < 0.000001)
    precondition(scale.fraction(for: .nan) == 0)
    precondition(scale.nudged(0.5, by: -0.1) == 0.5)
    precondition(abs(scale.nudged(1.5 * PenFeel.pointsPerMillimetre, by: 0.1 * PenFeel.pointsPerMillimetre) -
                     1.6 * PenFeel.pointsPerMillimetre) < 0.000001)
    precondition(PenWidthScale(current: 960).upper == 960)
    precondition(!InkPreviewContrast.darkPaper(red: 0, green: 0, blue: 0, opacity: 1))
    precondition(InkPreviewContrast.darkPaper(red: 1, green: 1, blue: 1, opacity: 1))
    precondition(InkPreviewContrast.darkPaper(red: 1, green: 1, blue: 0, opacity: 0.4))
    precondition(!InkPreviewContrast.darkPaper(red: 0.1, green: 0.05, blue: 0.3, opacity: 0.4))
    print("PASS: fine pen width scaling and increments, bounded inputs and light ink preview contrast")
}

verifyHalftoneParallelAudit()
try pageStorageTest()
try deletedScanSpaceTest()
try missingPaperTest()
pdfFitTest()
try scanRulesTest()
try scanItemTest()
try scanFilingTest()
try scanReviewTest()
