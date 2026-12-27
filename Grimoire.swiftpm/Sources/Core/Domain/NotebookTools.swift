import Foundation

struct WritingViewport: Equatable, Codable {
    var x:Double=0.25, y:Double=0.15, zoom:Double=2.5
    /// Keep the same five percent paper margin at every magnification.
    static func lineStart(visibleWidth: Double) -> Double {
        min(0.5, 0.05 + visibleWidth / 2)
    }

    func nextLine(pageHeight: Double, spacing: Double, visibleWidth: Double? = nil) -> Self {
        guard pageHeight.isFinite, pageHeight > 0, spacing.isFinite, spacing > 0 else { return self }
        let baseline = y + spacing / pageHeight
        guard baseline <= 1 else { return self }
        var next = self
        next.x = Self.lineStart(visibleWidth: visibleWidth ?? 1 / max(1, zoom))
        next.y = baseline
        return next
    }

    func advancing(at writingX: Double, visibleWidth: Double, pageHeight: Double, spacing: Double) -> Self {
        guard writingX.isFinite, visibleWidth.isFinite, visibleWidth > 0,
              writingX >= 0, writingX <= 1 else { return self }
        // Test the paper edge first. A manually positioned window can extend past the page.
        if writingX >= 0.93 {
            return nextLine(pageHeight: pageHeight, spacing: spacing, visibleWidth: visibleWidth)
        }
        let lastCenter = 1 - Self.lineStart(visibleWidth: visibleWidth)
        guard x < lastCenter, writingX >= x + 0.32 * visibleWidth else { return self }
        var next = self
        next.x = min(lastCenter, x + visibleWidth * 0.68)
        return next
    }
}
extension DomainPage {
    var guideSpacing:Double {max(4,min(144,paperSpacing ?? 32))}
    var tracingOpacity:Double {max(0,min(1,referenceOpacity ?? 0.35))}
    var hasBookmark:Bool {bookmarked == true}
    /// The swatch book's lines are for the swatch book alone, so a page after it starts plain.
    func inheritPaper(from source:DomainPage)->Self {guard source.swatches == nil else{return self};var p=self;p.ruling=source.ruling;p.paperStyle=source.paperStyle;p.paperSpacing=source.paperSpacing;p.paperBackground=source.paperBackground;return p}
}

// Geometry-only vector export in physical page coordinates. Raster art is not vectorized.
enum GeometrySVG {
    static func data(_ page:DomainPage)->Data {
        func n(_ x:Double)->String {x.isFinite ? String(format:"%.4f",locale:Locale(identifier:"en_US_POSIX"),x):"0"}
        var out="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(page.width/72*25.4))mm\" height=\"\(n(page.height/72*25.4))mm\" viewBox=\"0 0 \(n(page.width)) \(n(page.height))\">\n"
        for layer in page.layers where layer.visible && layer.kind == .geometry {
            let g=layer.payload.flatMap{try? JSONDecoder().decode(GeometryItem.self,from:$0)} ?? GeometryItem()
            let t=layer.transform ?? LayerTransform();let cx=page.width/2,cy=page.height/2
            out += "<g fill=\"none\" stroke=\"black\" stroke-width=\"3\" opacity=\"\(n(layer.opacity))\" transform=\"translate(\(n(cx+t.x)) \(n(cy+t.y))) rotate(\(n(t.rotation))) scale(\(n(t.scale))) translate(\(n(-cx)) \(n(-cy)))\">\n"
            let x=g.x-g.width/2,y=g.y-g.height/2,w=g.width,h=g.height
            switch g.shape {
            case "Rectangle":out += "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(w))\" height=\"\(n(h))\"/>"
            case "Line":out += "<path d=\"M \(n(x)) \(n(y)) L \(n(x+w)) \(n(y+h))\"/>"
            case "Triangle":out += "<path d=\"M \(n(g.x)) \(n(y)) L \(n(x+w)) \(n(y+h)) L \(n(x)) \(n(y+h)) Z\"/>"
            default:out += "<ellipse cx=\"\(n(g.x))\" cy=\"\(n(g.y))\" rx=\"\(n(w/2))\" ry=\"\(n(h/2))\"/>"
            }
            out += "</g>\n"
        }
        return Data((out+"</svg>\n").utf8)
    }
}

// Portable directory, one file per notebook or original brush archive. No base64 expansion
// of multi-hundred-MB archives. Restore is additive, never replaces an existing notebook.
enum PortableBackup {
    private static let fm=FileManager.default
    private static func files(_ dir:URL)->[URL] {((try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles])) ?? []).filter{let v=try? $0.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]);return v?.isRegularFile==true && v?.isSymbolicLink != true}}
    /// Memory a notebook took is given back before the next one is read.
    static func pool<T>(_ work: () throws -> T) throws -> T {
        #if canImport(ObjectiveC)
        return try autoreleasepool(invoking: work)
        #else
        return try work()
        #endif
    }
    /// The notebook as last saved, or nil when it is gone, or can't be read and may be left out.
    private static func document(_ url: URL, leavingOut: Bool, contents: inout BackupContents) throws -> DomainDocument? {
        let package = DomainPackage(root: url)
        // Another window can save while this reads, so a failure is tried once more.
        if let document = try? package.load(caching: false) { return document }
        guard fm.fileExists(atPath: url.path) else { return nil }
        do { return try package.load(caching: false) } catch {
            guard leavingOut else { throw error }
            contents.leftOut.append((try? package.summary().title) ?? "A notebook")
            return nil
        }
    }
    /// Writes a backup folder. With `leavingOutUnreadable`, a notebook or asset library that can't
    /// be read is left out and named in the result, instead of stopping the backup.
    @discardableResult static func make(at destination:URL,notebooks:URL,archives:URL,brushes:URL,preferences:UserDefaults?=nil,leavingOutUnreadable:Bool=false)throws->BackupContents {
        guard !fm.fileExists(atPath:destination.path) else{throw DomainError.invalid}
        try fm.createDirectory(at:destination,withIntermediateDirectories:true)
        var contents=BackupContents(made:Date())
        do {
            for name in ["Notebooks","Brushsets","CustomBrushes"] {try fm.createDirectory(at:destination.appendingPathComponent(name),withIntermediateDirectories:true)}
            let packages=(try? fm.contentsOfDirectory(at:notebooks,includingPropertiesForKeys:nil)) ?? []
            for url in packages where url.pathExtension=="grimoire" {try pool {
                guard UUID(uuidString:url.deletingPathExtension().lastPathComponent) != nil else{return}
                guard let doc=try document(url,leavingOut:leavingOutUnreadable,contents:&contents) else{return}
                contents.notebooks.append(.init(id:doc.id,title:doc.title))
                try JSONEncoder().encode(doc).write(to:destination.appendingPathComponent("Notebooks/\(doc.id.uuidString).json"),options:.atomic)
                let recognition=url.appendingPathComponent("recognition-v1")
                let target=destination.appendingPathComponent("Recognition/\(doc.id.uuidString)",isDirectory:true)
                for item in files(recognition) where item.pathExtension=="json" && UUID(uuidString:item.deletingPathExtension().lastPathComponent) != nil {
                    guard let record=try? JSONDecoder().decode(RecognitionRecord.self,from:Data(contentsOf:item)),doc.pages.contains(where:{$0.id.uuidString==item.deletingPathExtension().lastPathComponent}) else{continue}
                    try fm.createDirectory(at:target,withIntermediateDirectories:true)
                    try JSONEncoder().encode(record).write(to:target.appendingPathComponent(item.lastPathComponent),options:.atomic)
                }
            }}
            // Reflowed books with their reading state, pictures and original PDF, and imported fonts (E8).
            let books=BookLibrary(notebooks:notebooks)
            for dir in folders(books.folder) {
                guard let id=UUID(uuidString:dir.lastPathComponent) else{continue}
                guard let title=try pool({books.load(id)?.title}) else {
                    if fm.fileExists(atPath:dir.appendingPathComponent("book.json").path) {contents.leftOut.append(books.identity(id)?.title ?? "A book")}
                    continue
                }
                contents.books.append(.init(id:id,title:title))
                try copyBook(from:dir,to:destination.appendingPathComponent("Books/\(id.uuidString)",isDirectory:true))
            }
            for url in files(notebooks.appendingPathComponent("fonts")) where fontExtensions.contains(url.pathExtension.lowercased()) {
                try fm.createDirectory(at:destination.appendingPathComponent("Fonts"),withIntermediateDirectories:true)
                try fm.copyItem(at:url,to:destination.appendingPathComponent("Fonts").appendingPathComponent(url.lastPathComponent))
            }
            for (dir,name) in [(archives,"Brushsets"),(brushes,"CustomBrushes")] {
                for url in files(dir) where (name=="Brushsets" ? BrushArchiveStore.supported(url) : url.pathExtension=="grimoirebrush") {try fm.copyItem(at:url,to:destination.appendingPathComponent(name).appendingPathComponent(url.lastPathComponent))}
            }
            let library=AssetLibrary(notebooks:notebooks)
            var assets:[ReusableAsset]?
            do {assets=try library.load()} catch {
                guard leavingOutUnreadable else{throw error}
                contents.leftOut.append("The asset library")
            }
            if let assets {try JSONEncoder().encode(assets).write(to:destination.appendingPathComponent("Assets.json"),options:.atomic)}
            try copyLibraryFiles(from:notebooks,to:destination)
            // Tasks' reminders, Later and steps, routines and stop notes (E19).
            let organising=OrganisingStore(notebooks:notebooks)
            if fm.fileExists(atPath:organising.url.path) {try fm.copyItem(at:organising.url,to:destination.appendingPathComponent("Organising.json"))}
            // Dismissed theme suggestions and renamed themes (KAN-114); the themes themselves travel with pages and books.
            let themes=ThemeStore(notebooks:notebooks)
            if fm.fileExists(atPath:themes.file.path) {try fm.copyItem(at:themes.file,to:destination.appendingPathComponent("Themes.json"))}
            if let preferences {
                let values=preferences.dictionaryRepresentation().filter{preferenceKey($0.key)}
                let data=try PropertyListSerialization.data(fromPropertyList:values,format:.binary,options:0)
                try data.write(to:destination.appendingPathComponent("Preferences.plist"),options:.atomic)
            }
            try contents.write(to:destination)
            try Data("GrimoireBackup2\n".utf8).write(to:destination.appendingPathComponent("format.txt"),options:.atomic)
            return contents
        }catch{try? fm.removeItem(at:destination);throw error}
    }
    static let fontExtensions = ["ttf","otf","ttc"]
    private static func folders(_ dir:URL)->[URL] {((try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles])) ?? []).filter{let v=try? $0.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]);return v?.isDirectory==true && v?.isSymbolicLink != true}}
    /// Copies the known files of one book folder: never links, hidden files or anything unexpected.
    private static func copyBook(from source:URL,to target:URL)throws {
        try fm.createDirectory(at:target.appendingPathComponent("images",isDirectory:true),withIntermediateDirectories:true)
        for url in files(source) where ["book.json","state.json","identity.json","original.pdf","original.epub"].contains(url.lastPathComponent) {
            try fm.copyItem(at:url,to:target.appendingPathComponent(url.lastPathComponent))
        }
        for url in files(source.appendingPathComponent("images")) where ReflowBookImages.validName(url.lastPathComponent) {
            try fm.copyItem(at:url,to:target.appendingPathComponent("images").appendingPathComponent(url.lastPathComponent))
        }
    }
    static let stagePrefix = ".restore-"
    /// A restore stages each notebook in a hidden folder and moves it into place only when complete.
    /// If the app stops mid-restore the folder is left behind; it never holds the only copy of a
    /// notebook (the backup does), so it is removed at the next launch. Returns the number removed.
    @discardableResult static func removeAbandonedStages(notebooks: URL) -> Int {
        let items = (try? fm.contentsOfDirectory(at: notebooks, includingPropertiesForKeys: nil)) ?? []
        var removed = 0
        let books = (try? fm.contentsOfDirectory(at: BookLibrary(notebooks: notebooks).folder, includingPropertiesForKeys: nil)) ?? []
        for url in items + books where url.lastPathComponent.hasPrefix(stagePrefix) {
            if (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
    private static func preferenceKey(_ key:String)->Bool {
        // Never import arbitrary system preferences, or replace current tab identity.
        // The automatic backup folder belongs to one iPad (KAN-59).
        (key.hasPrefix("grimoire.") && !key.hasPrefix("grimoire.v2.") && key != AutomaticBackup.storageKey) || key=="lastImportedBrushArchive"
    }
    static func restore(from source:URL,notebooks:URL,archives:URL,brushes:URL,preferences:UserDefaults?=nil, conflict: BackupNotebookConflict = .skip)throws->String {
        let format=try String(contentsOf:source.appendingPathComponent("format.txt"),encoding:.utf8)
        guard ["GrimoireBackup1\n","GrimoireBackup2\n"].contains(format) else{throw DomainError.invalid}
        var imported=0,skipped=0,failed=0
        for url in files(source.appendingPathComponent("Notebooks")) where url.pathExtension=="json" {
            do {
                var doc = try JSONDecoder().decode(DomainDocument.self, from: Data(contentsOf: url))
                try doc.validate()
                let sourceID = doc.id
                func destination(_ id: UUID) -> URL { notebooks.appendingPathComponent(id.uuidString + ".grimoire") }
                if fm.fileExists(atPath: destination(doc.id).path) ||
                    fm.fileExists(atPath: NotebookTrash(notebooks: notebooks).storedURL(doc.id).path) {
                    guard conflict == .copy else { skipped += 1; continue }
                    doc.assignImportedIdentity(UUID())
                    doc.title += " (restored copy)"
                    doc.revision = 0
                }
                let root = destination(doc.id)
                let stage = notebooks.appendingPathComponent(stagePrefix + UUID().uuidString)
                defer { try? fm.removeItem(at: stage) }
                try DomainPackage(root: stage).save(doc)
                let recognition=RecognitionStore(root:stage.appendingPathComponent("recognition-v1"))
                let records=source.appendingPathComponent("Recognition/\(sourceID.uuidString)")
                for page in doc.pages {
                    let item=records.appendingPathComponent(page.id.uuidString+".json")
                    if let data=try? Data(contentsOf:item),let record=try? JSONDecoder().decode(RecognitionRecord.self,from:data){try recognition.save(record,page:page.id)}
                }
                try fm.moveItem(at:stage,to:root);imported+=1}catch{failed+=1}
        }
        let books=BookLibrary(notebooks:notebooks),incomingBooks=BookLibrary(folder:source.appendingPathComponent("Books"))
        for dir in folders(incomingBooks.folder) {
            guard let id=UUID(uuidString:dir.lastPathComponent) else{continue}
            do {
                guard incomingBooks.load(id) != nil else{throw DomainError.invalid}
                if fm.fileExists(atPath:books.directory(id).path){skipped+=1;continue}
                try fm.createDirectory(at:books.folder,withIntermediateDirectories:true)
                let stage=books.folder.appendingPathComponent(stagePrefix+UUID().uuidString,isDirectory:true)
                defer{try? fm.removeItem(at:stage)}
                try copyBook(from:dir,to:stage)
                try fm.moveItem(at:stage,to:books.directory(id));imported+=1
            }catch{failed+=1}
        }
        let fonts=notebooks.appendingPathComponent("fonts",isDirectory:true)
        for url in files(source.appendingPathComponent("Fonts")) where fontExtensions.contains(url.pathExtension.lowercased()) {
            do {let target=fonts.appendingPathComponent(url.lastPathComponent);if fm.fileExists(atPath:target.path){skipped+=1;continue};try fm.createDirectory(at:fonts,withIntermediateDirectories:true);try fm.copyItem(at:url,to:target);imported+=1}catch{failed+=1}
        }
        for url in files(source.appendingPathComponent("Brushsets")) where BrushArchiveStore.supported(url) {
            do {_ = try BrushArchiveStore(folder:archives).install(url){candidate in guard ((try candidate.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)>0 else{throw DomainError.invalid}};imported+=1}catch{failed+=1}
        }
        try fm.createDirectory(at:brushes,withIntermediateDirectories:true)
        for url in files(source.appendingPathComponent("CustomBrushes")) where url.pathExtension=="grimoirebrush" {
            do {let target=brushes.appendingPathComponent(url.lastPathComponent);if fm.fileExists(atPath:target.path){skipped+=1;continue};try fm.copyItem(at:url,to:target);imported+=1}catch{failed+=1}
        }
        let assetFile=source.appendingPathComponent("Assets.json")
        if fm.fileExists(atPath:assetFile.path){do{let library=AssetLibrary(file:notebooks.appendingPathComponent("assets/library.json"));var current=try library.load();let incoming=try JSONDecoder().decode([ReusableAsset].self,from:Data(contentsOf:assetFile));var ids=Set(current.map(\.id));let additions=incoming.filter{ids.insert($0.id).inserted};current+=additions;try library.save(current);imported+=additions.count;skipped+=incoming.count-additions.count}catch{failed+=1}}
        let organisingFile=source.appendingPathComponent("Organising.json")
        if fm.fileExists(atPath:organisingFile.path) {
            do {
                let incoming=try JSONDecoder().decode(OrganisingState.self,from:Data(contentsOf:organisingFile))
                let store=OrganisingStore(notebooks:notebooks)
                var current=store.load()
                imported+=current.merge(incoming)
                try store.save(current)
            }catch{failed+=1}
        }
        let themesFile=source.appendingPathComponent("Themes.json")
        if fm.fileExists(atPath:themesFile.path) {
            do {
                let incoming=try JSONDecoder().decode(ThemeRegistry.self,from:Data(contentsOf:themesFile))
                guard incoming.valid else{throw DomainError.invalid}
                let store=ThemeStore(notebooks:notebooks)
                var current=store.load()
                imported+=current.merge(incoming)
                try store.save(current)
            }catch{failed+=1}
        }
        let library=restoreLibraryFiles(from:source,to:notebooks)
        imported+=library.imported;skipped+=library.skipped;failed+=library.failed
        if let preferences, fm.fileExists(atPath:source.appendingPathComponent("Preferences.plist").path) {
            do {
                let data=try Data(contentsOf:source.appendingPathComponent("Preferences.plist"))
                guard let values=try PropertyListSerialization.propertyList(from:data,options:[],format:nil) as? [String:Any] else{throw DomainError.invalid}
                // Add missing settings; do not overwrite settings on a working installation.
                for (key,value) in values where preferenceKey(key) && preferences.object(forKey:key)==nil {preferences.set(value,forKey:key)}
                // Spaces are one list under one key, so add the ones only the backup has (KAN-122).
                if let stored=values[SpaceList.storageKey] as? String {
                    let incoming=SpaceList(stored:stored)
                    var current=SpaceList.load(from:preferences)
                    if !incoming.damaged && !current.damaged {
                        let before=current
                        current.merge(incoming)
                        if current != before {try current.save(in:preferences)}
                    }
                }
            }catch{failed+=1}
        }
        var report="Backup restored: \(imported) imported or reused, \(skipped) existing items skipped, \(failed) failed."
        if let contents=BackupContents.read(from:source) {
            let missing=contents.missing(from:source)
            if !missing.isEmpty {report += " Listed but missing from this backup: \(missing.joined(separator:", "))."}
            if !contents.leftOut.isEmpty {report += " Not included when it was made: \(contents.leftOut.joined(separator:", "))."}
        }
        return report
    }
}

// Integer luminance, independent of CoreGraphics, for reproducible stencil thresholding.
enum StencilThreshold {
    static func pixel(red:UInt8,green:UInt8,blue:UInt8,threshold:UInt8,invert:Bool=false)->UInt8 {
        let value=(Int(red)*2126+Int(green)*7152+Int(blue)*722+5000)/10000
        let black=value<Int(threshold)
        return black != invert ? 0 : 255
    }
}
