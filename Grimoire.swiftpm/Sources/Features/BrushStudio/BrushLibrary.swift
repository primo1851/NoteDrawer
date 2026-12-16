import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Compression

struct ZipError: LocalizedError { var errorDescription: String? { "Unsupported or damaged ZIP archive." } }
struct ZipReader {
    struct Entry { let method: Int; let packed: Int; let size: Int; let offset: Int }
    let data: Data
    let previewIdentity = UUID()
    let entries: [String: Entry]
    init(_ url: URL) throws {
        let d = try Data(contentsOf: url, options: .mappedIfSafe)
        func u(_ p: Int, _ n: Int) -> Int { (0..<n).reduce(0) { $0 | (Int(d[p+$1]) << (8*$1)) } }
        guard d.count >= 22 else { throw ZipError() }
        var end = d.count-22
        while end >= max(0,d.count-65557) && u(end,4) != 0x06054b50 { end -= 1 }
        guard end >= 0, u(end,4) == 0x06054b50 else { throw ZipError() }
        var p = u(end+16,4); var map: [String:Entry] = [:]
        for _ in 0..<u(end+10,2) {
            guard p >= 0, p+46 <= d.count, u(p,4)==0x02014b50 else { throw ZipError() }
            let n=u(p+28,2), x=u(p+30,2), c=u(p+32,2)
            guard p+46+n+x+c <= d.count else { throw ZipError() }
            if let name=String(data:d.subdata(in:p+46..<p+46+n),encoding:.utf8) {
                map[name]=Entry(method:u(p+10,2),packed:u(p+20,4),size:u(p+24,4),offset:u(p+42,4))
            }
            p += 46+n+x+c
        }
        data=d; entries=map
    }
    func read(_ name: String) throws -> Data? {
        guard let e=entries[name] else { return nil }
        let p=e.offset
        guard p+30 <= data.count, e.size <= 64*1024*1024 else { throw ZipError() }
        func u(_ q:Int)->Int { Int(data[q]) | Int(data[q+1])<<8 }
        let start=p+30+u(p+26)+u(p+28)
        guard start+e.packed <= data.count else { throw ZipError() }
        let input=data.subdata(in:start..<start+e.packed)
        if e.method==0 { return input }
        guard e.method==8 else { throw ZipError() }
        if e.size==0 { return Data() }
        var output=Data(count:e.size)
        let count=output.withUnsafeMutableBytes { dst in input.withUnsafeBytes { src in
            compression_decode_buffer(dst.bindMemory(to:UInt8.self).baseAddress!,e.size,src.bindMemory(to:UInt8.self).baseAddress!,e.packed,nil,COMPRESSION_ZLIB)
        }}
        guard count==e.size else { throw ZipError() }; return output
    }
}
// Convert binary plist UID markers to same-width integer markers for safe index lookup.
func archiveIndices(_ data: Data) -> [String: Any]? {
    var b = [UInt8](data)
    guard b.count >= 40, String(bytes: b.prefix(8), encoding: .ascii) == "bplist00" else { return nil }
    let t = b.count - 32
    func number(_ p: Int, _ n: Int) -> Int? {
        guard n > 0, n <= 8, p >= 0, p <= b.count-n else { return nil }
        var v = 0
        for i in p..<p+n { guard v <= (Int.max-Int(b[i]))/256 else { return nil }; v = v*256+Int(b[i]) }
        return v
    }
    let width = Int(b[t+6])
    guard let count = number(t+8,8), let table = number(t+24,8), width > 0, width <= 8, table >= 8, table <= t, count <= (t-table)/width else { return nil }
    for i in 0..<count {
        guard let offset = number(table+i*width,width), offset >= 8, offset < table else { return nil }
        switch b[offset] { case 0x80: b[offset] = 0x10; case 0x81: b[offset] = 0x11; case 0x83: b[offset] = 0x12; case 0x87: b[offset] = 0x13; default: break }
    }
    return (try? PropertyListSerialization.propertyList(from: Data(b), options: [], format: nil)) as? [String: Any]
}
struct Brush: Identifiable { let id:String; let name:String; let properties:[String:String]; let shape:Bool; let grain:Bool; let preview:Bool }
struct Library {
    let zip:ZipReader; let brushes:[Brush]; let name:String
    init(url:URL) throws {
        let z=try ZipReader(url); zip=z
        let manifest=try z.read("brushset.plist").flatMap { try PropertyListSerialization.propertyList(from:$0,options:[],format:nil) as? [String:Any] }
        name=manifest?["name"] as? String ?? url.deletingPathExtension().lastPathComponent
        let paths=z.entries.keys.filter{$0.hasSuffix("Brush.archive")}.sorted()
        let ordered=(manifest?["brushes"] as? [String])?.map{$0+"/Brush.archive"} ?? paths
        var result:[Brush]=[]
        for path in ordered {
            guard let bytes=try z.read(path), let archive=try PropertyListSerialization.propertyList(from:bytes,options:[],format:nil) as? [String:Any], let objects=archive["$objects"] as? [Any] else { continue }
            let decoded = archiveIndices(bytes)
            let decodedObjects = decoded?["$objects"] as? [Any] ?? []
            let rootIndex = (decoded?["$top"] as? [String:Any])?["root"] as? Int ?? 1
            guard objects.indices.contains(rootIndex), let props = objects[rootIndex] as? [String: Any] else { continue }
            func resolve(_ value:Any)->Any {
                let m=Mirror(reflecting:value)
                if String(describing:type(of:value)).contains("UID") {
                    for child in m.children where child.label == "value" { if let i=child.value as? UInt32, Int(i)<objects.count { return objects[Int(i)] }; if let i=child.value as? Int, i>=0,i<objects.count { return objects[i] } }
                    let s=String(describing:value)
                    if let r=s.range(of:"value = [0-9]+",options:.regularExpression), let i=Int(s[r].split(separator:" ").last ?? ""), i<objects.count { return objects[i] }
                }
                return value
            }
            let prefix=String(path.dropLast("Brush.archive".count))
            let decodedProps = decodedObjects.indices.contains(rootIndex) ? decodedObjects[rootIndex] as? [String:Any] : nil
            let nameIndex = decodedProps?["name"] as? Int ?? -1
            let decodedName = decodedObjects.indices.contains(nameIndex) ? decodedObjects[nameIndex] as? String : nil
            let title = decodedName ?? (props["name"].map{resolve($0)} as? String) ?? (prefix.isEmpty ? name : String(prefix.dropLast()))
            var properties=props.mapValues{String(describing:resolve($0))}
            func object(_ value: Any?) -> Any? { guard let i=value as? Int, decodedObjects.indices.contains(i) else { return nil }; return decodedObjects[i] }
            for key in ["dynamicsPressureSizeCurve","dynamicsPressureOpacityCurve"] {
                if let curve=object(decodedProps?[key]) as? [String:Any], let array=object(curve["points"]) as? [String:Any], let refs=array["NS.objects"] as? [Int] {
                    let pts=refs.compactMap { object($0) as? String }.map { $0.replacingOccurrences(of:"{",with:"").replacingOccurrences(of:"}",with:"") }
                    if pts.count == refs.count { properties[key+"Points"]=pts.joined(separator:";") }
                }
            }
            result.append(Brush(id:prefix,name:title,properties:properties,shape:z.entries[prefix+"Shape.png"] != nil || z.entries[prefix+"Reset/Shape.png"] != nil,grain:z.entries[prefix+"Grain.png"] != nil,preview:z.entries[prefix+"QuickLook/Thumbnail.png"] != nil))
        }
        guard !result.isEmpty else { throw ZipError() }; brushes=result
    }
}

struct BrushLibraryView: View {
    var onUse: (NativeBrush, String?) -> Void = { _, _ in }
    var onClose: (() -> Void)? = nil
    var onVectorInk: (() -> Void)? = nil
    var activeKey: String?
    var activeBrushName: String? = nil
    var writingPresets: [WritingPreset] = []
    var activeWritingPresetID: UUID? = nil
    var onApplyWritingPreset: (WritingPreset) -> Void = { _ in }
    var onSaveWritingPreset: (() -> Void)? = nil
    var previewSize: Double? = nil
    var previewOpacity: Double? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    func close() { if let onClose { onClose() } else { dismiss() } }
    func use(_ brush: NativeBrush) {
        let key = pendingKey
        if let key { markRecent(key);rememberName(brush.name,key:key) }
        var chosen = brush
        if onVectorInk == nil { chosen.renderingMethod = .automatic }
        onUse(chosen, key)
        // Selecting a brush is immediate; stay in the library until the user taps away.
        selected=nil;autoUse=false;pendingKey=nil
    }
    @AppStorage("grimoire.brush.favorites") private var favoritesJSON="[]"
    @AppStorage("grimoire.brush.recents") private var recentsJSON="[]"
    @State private var filter="All"
    @State private var nativeOnly=false
    @State private var collectionOnly=false
    @AppStorage("grimoire.brush.shortcutNames") private var shortcutNames="{}"
    private var knownNames:[String:String]{(try? JSONDecoder().decode([String:String].self,from:Data(shortcutNames.utf8))) ?? [:]}
    private func rememberName(_ name:String,key:String){var next=knownNames;next[key]=name;let retained=Set(favorites+recents+[key]);next=next.filter{retained.contains($0.key)};if let data=try? JSONEncoder().encode(next){shortcutNames=String(decoding:data,as:UTF8.self)}}
    private var otherShortcuts:[String]{(filter=="Favorites" ? favorites : filter=="Recent" ? recents : []).filter{key in !key.hasPrefix("native:") && !key.hasPrefix("archive:"+(openedArchive ?? "")+":") && !key.hasPrefix("krita:"+(openedArchive ?? "")+":")}}
    private func shortcutArchive(_ key:String)->URL?{archives.first{key.hasPrefix("archive:"+$0.lastPathComponent+":") || key.hasPrefix("krita:"+$0.lastPathComponent+":")}}
    @State private var autoUse=false
    @State private var pendingKey:String?
    private var favorites:[String]{ decodeKeys(favoritesJSON) }
    private var recents:[String]{ decodeKeys(recentsJSON) }
    private func decodeKeys(_ text:String)->[String]{(try? JSONDecoder().decode([String].self,from:Data(text.utf8))) ?? []}
    private func encodeKeys(_ keys:[String])->String{(try? JSONEncoder().encode(keys)).map{String(decoding:$0,as:UTF8.self)} ?? "[]"}
    private func toggleFavorite(_ key:String){var keys=favorites;if keys.contains(key){keys.removeAll{$0==key}}else{keys.append(key)};favoritesJSON=encodeKeys(keys)}
    private func markRecent(_ key:String){var keys=recents;keys.removeAll{$0==key};keys.insert(key,at:0);recentsJSON=encodeKeys(Array(keys.prefix(40)))}
    private func matches(_ name:String,_ key:String)->Bool{(searchTerm.isEmpty || name.localizedCaseInsensitiveContains(searchTerm)) && (filter=="All" || (filter=="Favorites" && favorites.contains(key)) || (filter=="Recent" && recents.contains(key)))}
    private func nativeKey(_ b:NativeBrush)->String{"native:"+b.id.uuidString}
    private func procreateKey(_ b:Brush)->String{"archive:"+(openedArchive ?? "")+":"+b.id}
    private func kritaKey(_ b:NativeBrush)->String{"krita:"+(openedArchive ?? "")+":"+String(krita?.brushes.firstIndex(where:{$0.id==b.id}) ?? 0)}
    private func select(_ id:String,key:String,quick:Bool){pendingKey=key;autoUse=quick;selected=id}
    private func useDirect(_ brush:NativeBrush,key:String){pendingKey=key;use(brush)}
    private func favoriteButton(_ key: String, name: String) -> some View {
        let starred = favorites.contains(key)
        return Button {
            toggleFavorite(key)
            rememberName(name, key: key)
        } label: {
            Image(systemName: starred ? "star.fill" : "star").frame(width: 44, height: 44)
                .foregroundStyle(starred ? ReleaseAppearance.accent : Color.secondary)
        }.buttonStyle(.borderless).grimoireTip(starred ? "Remove favorite" : "Favorite brush")
    }

    private func nativePreview(_ brush: NativeBrush) -> some View {
        Group {
            if let data = brush.sourcePreview, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "paintbrush.pointed").foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity).frame(height: 40)
            .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
    }

    private func brushRow<Preview: View>(name: String, key: String, id: String, use: @escaping () -> Void,
                                         @ViewBuilder preview: () -> Preview) -> some View {
        let isSelected = activeKey == key
        return HStack(spacing: 2) {
            Button(action: use) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(name).font(.subheadline.weight(.medium)).lineLimit(3)
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    preview().accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected : [])
            favoriteButton(key, name: name)
            Button { select(id, key: key, quick: false) } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
            }.buttonStyle(.borderless).grimoireTip("Edit brush", detail: name)
        }
        .padding(8)
        .background(isSelected ? ReleaseAppearance.selection : ReleaseAppearance.panel,
                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                .strokeBorder(isSelected ? ReleaseAppearance.accent : ReleaseAppearance.border,
                              lineWidth: isSelected ? 2 : 1)
                .allowsHitTesting(false)
        }
        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func nativeRow(_ brush: NativeBrush, key: String) -> some View {
        brushRow(name: brush.name, key: key, id: brush.id.uuidString, use: { useDirect(brush, key: key) }) {
            BrushSwatch(source: .native(brush),
                        width: activeKey == key ? previewSize : nil,
                        opacity: activeKey == key ? previewOpacity : nil,
                        placeholder: nativePreview(brush))
        }
    }

    private func archiveRow(_ brush: Brush, zip: ZipReader) -> some View {
        let key = procreateKey(brush)
        return brushRow(name: brush.name, key: key, id: brush.id, use: { select(brush.id, key: key, quick: true) }) {
            BrushSwatch(source: .archives(zip, brush),
                        width: activeKey == key ? previewSize : nil,
                        opacity: activeKey == key ? previewOpacity : nil,
                        placeholder: BrushThumbnail(zip: zip, brush: brush))
        }
    }
    @State private var library:Library?
    @State private var krita:KritaCollection?
    @State private var archives = BrushArchiveStore.standard.archives()
    @AppStorage("lastImportedBrushArchive") private var lastArchive = ""
    @State private var openedArchive: String? = nil
    func openArchive(_ url: URL, requestedKey:String?=nil) {
        guard !busy else { return }
        nativeOnly=false;busy = true; error = ""; importMessage = ""; selected = nil;autoUse=false;pendingKey=nil
        Task {
            do {
                if KritaCollection.supports(url) {
                    krita = try await Task.detached(priority: .userInitiated) { try KritaCollection(url:url) }.value; library=nil
                } else {
                    library = try await Task.detached(priority: .userInitiated) { try Library(url: url) }.value; krita=nil
                }
                 openedArchive = url.lastPathComponent; lastArchive = url.lastPathComponent
                if let key=requestedKey {
                    if let b=library?.brushes.first(where:{procreateKey($0)==key}){select(b.id,key:key,quick:true)}
                    else if let collection=krita,let index=Int(key.dropFirst(("krita:"+url.lastPathComponent+":").count)),collection.brushes.indices.contains(index){useDirect(collection.brushes[index],key:key)}
                    else{self.error="Saved brush is no longer available in this collection."}
                }
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
    @State private var saved = NativeBrush.loadAll()
    @State private var newID = UUID().uuidString
    func save(_ brush: NativeBrush) { do { try brush.save(); saved = NativeBrush.loadAll() } catch { self.error = error.localizedDescription } }
    @State private var selected: String?
    @State private var importing=false
    @State private var busy=false
    @State private var error=""
    @State private var importMessage = ""
    @State private var search=""

    private var searchTerm: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func importBrush(_ url: URL) {
        guard !busy else { return }
        let isNative = ["grimoirebrush", "json"].contains(url.pathExtension.lowercased())
        importMessage = ""
        error = ""
        guard isNative || BrushArchiveStore.supported(url) else {
            error = "Choose a .brush, .brushset, .kpp, .bundle or Grimoire brush file. Extract ZIP downloads in Files first."
            return
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                // File-provider access, validation and publishing the local copy run off the UI actor.
                let imported = try await Task.detached(priority: .userInitiated) { () -> BrushImportResult in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    if isNative {
                        let brush = try NativeBrush.decode(Data(contentsOf: url))
                        try brush.save()
                        return BrushImportResult.native(brush)
                    }
                    let destination = try BrushArchiveStore.standard.install(url) { candidate in
                        if KritaCollection.supports(candidate) {
                            _ = try KritaCollection(url: candidate)
                        } else {
                            _ = try Library(url: candidate)
                        }
                    }
                    if KritaCollection.supports(destination) {
                        return .krita(destination, try KritaCollection(url: destination))
                    }
                    return .procreate(destination, try Library(url: destination))
                }.value
                search = ""
                filter = "All"
                autoUse = false
                pendingKey = nil
                selected = nil
                switch imported {
                case .native(let brush):
                    saved = NativeBrush.loadAll()
                    nativeOnly = true
                    collectionOnly = false
                    importMessage = "Imported \(brush.name)."
                case .krita(let url, let collection):
                    showImportedArchive(url)
                    krita = collection
                    library = nil
                    importMessage = "Imported \(collection.brushes.count) presets from \(collection.name)."
                case .procreate(let url, let collection):
                    showImportedArchive(url)
                    library = collection
                    krita = nil
                    importMessage = "Imported \(collection.brushes.count) brushes from \(collection.name)."
                    if let report = BrushImportReport.summary(collection.brushes.map { BrushImportReport.procreate($0.properties) }) {
                        importMessage += " " + report
                    }
                }
            } catch {
                self.error = "Could not import \(url.lastPathComponent). \(error.localizedDescription)"
            }
        }
    }

    private func showImportedArchive(_ url: URL) {
        nativeOnly = false
        collectionOnly = true
        archives = BrushArchiveStore.standard.archives()
        openedArchive = url.lastPathComponent
        lastArchive = url.lastPathComponent
    }

    private func showFilter(_ item: String) {
        filter = item
        nativeOnly = false
        collectionOnly = false
    }

    private func showNativeBrushes() {
        nativeOnly = true
        collectionOnly = false
        filter = "All"
    }

    private func showCollection(_ url: URL) {
        filter = "All"
        collectionOnly = true
        openArchive(url)
    }

    private func createBrush() {
        autoUse = false
        pendingKey = nil
        newID = UUID().uuidString
        selected = "new"
    }

    private func collectionName(_ url: URL) -> String {
        if openedArchive == url.lastPathComponent, let name = library?.name ?? krita?.name {
            return name.replacingOccurrences(of: "_", with: " ")
        }
        return url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
    }

    private var collectionTitle: String {
        if nativeOnly { return "Grimoire" }
        if collectionOnly, let url = archives.first(where: { $0.lastPathComponent == openedArchive }) {
            return collectionName(url)
        }
        return filter
    }

    private var collectionMenu: some View {
        Menu {
            ForEach(["All", "Favorites", "Recent"], id: \.self) { item in
                Button(item) { showFilter(item) }
            }
            Button("Grimoire", action: showNativeBrushes)
            ForEach(archives, id: \.self) { url in
                Button(collectionName(url), systemImage: "folder") { showCollection(url) }.disabled(busy)
            }
            Divider()
            Button("New brush", systemImage: "plus", action: createBrush)
        } label: {
            HStack {
                Label(collectionTitle, systemImage: "folder")
                    .lineLimit(2)
                Spacer(minLength: 6)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .grimoireTip("Brush collections")
        .accessibilityValue(collectionTitle)
        .padding(.horizontal, 12)
    }

    private func collectionButton(_ title: String, symbol: String, active: Bool, count: Int? = nil,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(active ? ReleaseAppearance.accent : Color.secondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text(title).font(.subheadline).lineLimit(3)
                Spacer(minLength: 4)
                if let count {
                    Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 8).contentShape(Rectangle())
            .background(active ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private func sidebarHeading(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private var collectionSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                sidebarHeading("Library")
                collectionButton("All", symbol: "square.grid.2x2", active: collectionTitle == "All") { showFilter("All") }
                collectionButton("Favorites", symbol: "star", active: collectionTitle == "Favorites",
                                 count: favorites.count) { showFilter("Favorites") }
                collectionButton("Recent", symbol: "clock", active: collectionTitle == "Recent",
                                 count: recents.count) { showFilter("Recent") }
                sidebarHeading("Collections")
                collectionButton("Grimoire", symbol: "paintbrush", active: nativeOnly,
                                 count: saved.count, action: showNativeBrushes)
                ForEach(archives, id: \.self) { url in
                    collectionButton(collectionName(url), symbol: "folder",
                                     active: !nativeOnly && collectionOnly && openedArchive == url.lastPathComponent) {
                        showCollection(url)
                    }.disabled(busy)
                }
                Divider().padding(.vertical, 6)
                collectionButton("New brush", symbol: "plus", active: false, action: createBrush)
            }.padding(8)
        }.frame(width: 184).background(ReleaseAppearance.shelf)
    }

    private var vectorPenMatches: Bool {
        onVectorInk != nil && !collectionOnly && filter == "All" &&
        (searchTerm.isEmpty || "Vector pen".localizedCaseInsensitiveContains(searchTerm))
    }

    private var visibleShortcuts: [String] {
        guard !nativeOnly, !collectionOnly else { return [] }
        return otherShortcuts.filter { key in
            guard let url = shortcutArchive(key) else { return false }
            return searchTerm.isEmpty || (knownNames[key] ?? collectionName(url)).localizedCaseInsensitiveContains(searchTerm)
        }
    }

    private var matchingWritingPresets: [WritingPreset] {
        writingPresets.filter { searchTerm.isEmpty || $0.name.localizedCaseInsensitiveContains(searchTerm) }
    }

    @ViewBuilder
    private var writingPresetRows: some View {
        if !matchingWritingPresets.isEmpty || onSaveWritingPreset != nil {
            Section("Writing presets") {
                ForEach(matchingWritingPresets) { preset in
                    Button { onApplyWritingPreset(preset) } label: {
                        WritingPresetRow(preset: preset, selected: activeWritingPresetID == preset.id)
                    }.buttonStyle(.plain)
                }
                if let onSaveWritingPreset {
                    Button("Save current preset", systemImage: "plus", action: onSaveWritingPreset).frame(minHeight: 44)
                }
            }
        }
    }

    private var brushResults: some View {
        let native = collectionOnly ? [] : saved.filter { matches($0.name, nativeKey($0)) }
        let kritaBrushes = nativeOnly ? [] : krita?.brushes.filter { matches($0.name, kritaKey($0)) } ?? []
        let archiveBrushes = nativeOnly ? [] : library?.brushes.filter { matches($0.name, procreateKey($0)) } ?? []
        let shortcuts = visibleShortcuts
        let count = native.count + kritaBrushes.count + archiveBrushes.count + shortcuts.count + matchingWritingPresets.count + (vectorPenMatches ? 1 : 0)

        return List {
            writingPresetRows
            if !error.isEmpty { Text(error).foregroundStyle(.red).font(.subheadline) }
            if !importMessage.isEmpty { Text(importMessage).font(.subheadline).foregroundStyle(.secondary) }
            if busy { ProgressView("Reading brush archive…") }
            if !busy && count == 0 {
                if !searchTerm.isEmpty {
                    ContentUnavailableView {
                        Label("No matching brushes", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try another name, or look in All brushes.")
                    } actions: {
                        Button("Clear search") { search = "" }
                    }
                } else {
                    ContentUnavailableView {
                        Label("No brushes here", systemImage: "paintbrush")
                    } description: {
                        Text(emptyCollectionHint)
                    } actions: {
                        Button("Import brushes") { importing = true }.grimoirePrimaryButton()
                    }
                }
            }
            if vectorPenMatches, let onVectorInk {
                vectorPenRow(onVectorInk)
            }
            if !native.isEmpty || nativeOnly {
                Section("Grimoire · \(native.count) of \(saved.count)") {
                    ForEach(native) { nativeRow($0, key: nativeKey($0)) }
                }
            }
            if !nativeOnly, let krita {
                Section("\(krita.name.replacingOccurrences(of: "_", with: " ")) · \(kritaBrushes.count) of \(krita.brushes.count)") {
                    ForEach(kritaBrushes) { nativeRow($0, key: kritaKey($0)) }
                    if !krita.skipped.isEmpty {
                        DisclosureGroup("\(krita.skipped.count) unsupported presets") {
                            ForEach(krita.skipped, id: \.self) { Text($0).font(.caption) }
                        }
                    }
                }
            }
            if !nativeOnly, let library {
                Section("\(library.name) · \(archiveBrushes.count) of \(library.brushes.count)") {
                    ForEach(archiveBrushes) { archiveRow($0, zip: library.zip) }
                }
            }
            if !shortcuts.isEmpty {
                Section("Other collections") {
                    ForEach(shortcuts, id: \.self) { key in
                        if let url = shortcutArchive(key) {
                            HStack {
                                Button { openArchive(url, requestedKey: key) } label: {
                                    VStack(alignment: .leading) {
                                        Text(knownNames[key] ?? "Saved brush").font(.subheadline)
                                        Text(collectionName(url)).font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(busy)
                                favoriteButton(key, name: knownNames[key] ?? "Saved brush")
                            }
                        }
                    }
                }
            }
        }.listStyle(.plain).scrollContentBackground(.hidden)
            .background(ReleaseAppearance.panel)
    }

    private var emptyCollectionHint: String {
        if filter == "Favorites" { return "Tap the star on a brush to keep it here." }
        if filter == "Recent" { return "Brushes you use appear here." }
        return "Import a .brush, .brushset, .kpp or .bundle from Files."
    }

    private func vectorPenRow(_ action: @escaping () -> Void) -> some View {
        let isSelected = activeKey == "vector:pen"
        return Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "pencil.line").foregroundStyle(ReleaseAppearance.accent)
                    .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vector pen").font(.subheadline.weight(.medium))
                    Text("Editable strokes").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent)
                        .accessibilityHidden(true)
                }
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .padding(8)
        .background(isSelected ? ReleaseAppearance.selection : ReleaseAppearance.panel,
                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                .strokeBorder(isSelected ? ReleaseAppearance.accent : ReleaseAppearance.border,
                              lineWidth: isSelected ? 2 : 1)
                .allowsHitTesting(false)
        }
        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private var browser: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                ReleasePanelTitle(title: "Brush Library", symbol: "paintbrush.pointed")
                Spacer(minLength: 4)
                Button { importing = true } label: {
                    Label("Import", systemImage: "plus").frame(minWidth: 44, minHeight: 44)
                }.disabled(busy).grimoireTip("Import brushes")
                Button(action: close) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .grimoireTip("Close brush library")
            }.padding(.leading, 12)
            if let currentName = activeBrushName ?? activeKey.flatMap({ knownNames[$0] }) {
                HStack(spacing: 8) {
                    Image(systemName: "paintbrush.pointed.fill").foregroundStyle(ReleaseAppearance.accent)
                    Text("Using").foregroundStyle(.secondary)
                    Text(currentName).fontWeight(.medium).lineLimit(1)
                    Spacer(minLength: 0)
                }.font(.subheadline)
                    .padding(.horizontal, 10).frame(minHeight: 36)
                    .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    .accessibilityElement(children: .ignore)
                    .padding(.horizontal, 12)
                    .accessibilityLabel("Selected brush").accessibilityValue(currentName)
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search brushes", text: $search).textFieldStyle(.plain).autocorrectionDisabled()
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).grimoireTip("Clear search")
                }
            }.frame(minHeight: 44).padding(.leading, 8)
                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)).padding(.horizontal, 12)
            GeometryReader { geometry in
                if geometry.size.width >= 510 && !dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 0) {
                        collectionSidebar
                        Divider()
                        brushResults
                    }
                } else {
                    VStack(spacing: 0) {
                        collectionMenu
                        Divider()
                        brushResults
                    }
                }
            }
        }
    }

    var body: some View {
        Group {
            if selected == nil {
                browser.tint(ReleaseAppearance.accent)
            } else {
                // Studio owns its navigation while the collection browser stays in the floating panel.
                NavigationStack {
                    Group {
            if busy { ProgressView("Reading brush archive…") }
            else if selected == "new" { BrushWorkspace(zip: nil, brush: Brush(id: newID, name: "Untitled brush", properties: [:], shape: true, grain: false, preview: false), onSave: save, onUse: use,allowsVector:onVectorInk != nil).id(newID) }
            else if let b = saved.first(where: { $0.id.uuidString == selected }) { BrushWorkspace(zip: nil, brush: Brush(id: b.id.uuidString, name: b.name, properties: [:], shape: true, grain: b.grain != nil, preview: false), native: b, onSave: save, onUse: use,allowsVector:onVectorInk != nil).id(b.id) }
            else if let b=krita?.brushes.first(where:{$0.id.uuidString==selected}) { BrushWorkspace(zip:nil,brush:Brush(id:b.id.uuidString,name:b.name,properties:[:],shape:true,grain:false,preview:true),native:b,onSave:save,onUse:use,allowsVector:onVectorInk != nil).id(b.id) }
            else if let library, let b=library.brushes.first(where:{$0.id==selected}) { BrushWorkspace(zip:library.zip,brush:b,onSave:save,onUse:use,autoUse:autoUse,allowsVector:onVectorInk != nil).id(b.id) }
            else { ContentUnavailableView("Import a brush",systemImage:"paintbrush",description:Text(error.isEmpty ? "Choose a .brush, .brushset, .kpp or .bundle from Files." : error)) }
                    }.toolbar{ToolbarItem(placement:.topBarLeading){Button{selected=nil;autoUse=false;pendingKey=nil}label:{Label("Brushes",systemImage:"chevron.left")}}}
                }
            }
        }.task {
            archives = BrushArchiveStore.standard.archives()
            if library == nil, krita == nil, let url = archives.first(where: { $0.lastPathComponent == lastArchive }) ?? archives.first { openArchive(url) }
        }.fileImporter(isPresented:$importing,allowedContentTypes:[.item]) { result in
            switch result {
            case .success(let url): importBrush(url)
            case .failure(let error):
                let failure = error as NSError
                if failure.domain != NSCocoaErrorDomain || failure.code != NSUserCancelledError {
                    self.error = "Could not open Files. \(error.localizedDescription)"
                }
            }
        }
    }
}
private enum BrushImportResult {
    case native(NativeBrush)
    case krita(URL, KritaCollection)
    case procreate(URL, Library)
}
struct BrushThumbnail: View {
    let zip: ZipReader; let brush: Brush
    @State private var thumbnail: UIImage?
    var body: some View {
        Group { if let thumbnail { Image(uiImage:thumbnail).resizable().scaledToFit() } else { Image(systemName:"paintbrush").foregroundStyle(.gray) } }
            .frame(maxWidth:.infinity).frame(height:40).background(ReleaseAppearance.tile).clipShape(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small))
            .task(id:brush.id) { if let bytes = try? zip.read(brush.id+"QuickLook/Thumbnail.png") { thumbnail = UIImage(data:bytes) } }
    }
}
struct Inspector:View {
    let zip:ZipReader; let brush:Brush
    @State private var images:[String:UIImage]=[:]
    var body:some View {
        List {
            Section("Textures and preview") { ForEach(["QuickLook/Thumbnail.png","Shape.png","Grain.png"],id:\.self) { file in
                VStack(alignment:.leading) { Text(file).font(.headline); if let image=images[file] { Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:220).background(file == "QuickLook/Thumbnail.png" ? Color.gray : Color.clear); Text("\(Int(image.size.width)) × \(Int(image.size.height))") } else { Text("Not embedded or unavailable").foregroundStyle(.secondary) } }
            } }
            Section("Raw archive properties") { ForEach(brush.properties.keys.sorted(),id:\.self) { key in VStack(alignment:.leading) { Text(key).font(.caption).foregroundStyle(.secondary); Text(brush.properties[key] ?? "").font(.system(.body,design:.monospaced)).textSelection(.enabled) } } }
        }.navigationTitle(brush.name).task { var loaded:[String:UIImage]=[:]; for file in ["QuickLook/Thumbnail.png","Shape.png","Grain.png"] { if let bytes=try? zip.read(brush.id+file), let image=UIImage(data:bytes) { loaded[file]=image } }; images=loaded }
    }
}
