import SwiftUI
import UIKit
import PDFKit

// Keep the source page as PDF data, not a flattened image layer. Annotations remain editable.
@MainActor enum PDFNotebook {
    enum ImportError: LocalizedError {
        case invalid, limit, locked, restricted, page(Int)
        var errorDescription: String? {
            switch self {
            case .invalid: return "The file is not a readable PDF."
            case .limit: return "Import supports up to 100 pages and 100 MB of source data."
            case .locked: return "Unlock the PDF before importing it."
            case .restricted: return "This PDF's security settings do not allow copying its pages. Save an unrestricted copy, for example with Print > Save to Files, and import that."
            case .page(let n): return "Page \(n) could not be imported safely. Re-export the PDF or remove this page and try again."
            }
        }
    }
    /// With `skipUnreadable`, pages that cannot be read safely are left out and listed in `skipped` (numbered from 1).
    static func make(data: Data, title: String, skipUnreadable: Bool = false) throws -> (document: DomainDocument, skipped: [Int]) {
        let pdf = try openDocument(data)
        guard pdf.pageCount <= 100 else {throw ImportError.limit}
        var pages:[DomainPage]=[]
        var total=0
        var skipped:[Int]=[]
        // One entry per SOURCE page; skipped pages keep a nil id so link resolution ignores them.
        var foundLinks=[[PDFFoundLink]](repeating:[],count:pdf.pageCount)
        var cropBoxes=[PDFRect](repeating:PDFRect(x:0,y:0,width:0,height:0),count:pdf.pageCount)
        var rotations=[Int](repeating:0,count:pdf.pageCount)
        var pageIDs=[UUID?](repeating:nil,count:pdf.pageCount)
        for i in 0..<pdf.pageCount {
            guard let read=sourcePage(i,in:pdf) else {
                if skipUnreadable { skipped.append(i+1); continue }
                throw ImportError.page(i+1)
            }
            var p=read.page
            total += p.pdfBackground?.count ?? 0; guard total <= 100_000_000 else {throw ImportError.limit}
            p.layers[0].name="Annotations";pages.append(p)
            foundLinks[i]=read.links
            cropBoxes[i]=read.cropBox
            rotations[i]=read.rotation
            pageIDs[i]=p.id
        }
        guard UnreadablePages.canSkip(skipped: skipped, total: pdf.pageCount) else { throw ImportError.page(skipped.first ?? 1) }
        let resolved=PDFLinks.resolve(foundLinks,cropBoxes:cropBoxes,rotations:rotations,pageIDs:pageIDs,forTemplate:false)
        for index in pages.indices {
            // Only kept pages have an id in pageIDs; find their source index.
            guard let source=pageIDs.firstIndex(where:{$0==pages[index].id}), source<resolved.count, !resolved[source].isEmpty else{continue}
            pages[index].tapAreas=resolved[source]
        }
        var doc=DomainDocument();doc.title=title;doc.pages=pages;doc.selectedPageID=pages.first?.id;try doc.validate();return (doc, skipped)
    }
    /// The PDF, once its pages may be copied out of it.
    static func openDocument(_ data: Data) throws -> PDFDocument {
        guard data.count <= 100_000_000 else {throw ImportError.limit}
        guard let pdf = PDFDocument(data:data) else {throw ImportError.invalid}
        guard !pdf.isLocked else {throw ImportError.locked}
        // Grimoire keeps each source page as its own PDF; an owner restriction on copying blocks that.
        guard pdf.allowsCopying else {throw ImportError.restricted}
        guard pdf.pageCount > 0 else {throw ImportError.invalid}
        return pdf
    }
    /// One source page (counted from 0) as a notebook page with the PDF as its paper, and what is
    /// needed to place its links; nil when it cannot be read safely.
    private static func sourcePage(_ i:Int,in pdf:PDFDocument)->(page:DomainPage,links:[PDFFoundLink],cropBox:PDFRect,rotation:Int)? {
        guard let source=pdf.page(at:i), let ref=source.pageRef, PDFGeometry.usable(ref.getBoxRect(.cropBox)) else {return nil}
        let box=ref.getBoxRect(.cropBox)
        let rotation=((Int(ref.rotationAngle) % 360)+360)%360
        let sideways=rotation==90 || rotation==270
        var p=DomainPage(); p.name="Page \(i+1)"; p.width=Double(sideways ? box.height : box.width);p.height=Double(sideways ? box.width : box.height)
        p.printDPI=[300,150,72].first { dpi in var candidate=p;candidate.printDPI=dpi;return candidate.rasterPixels != nil }
        guard p.printDPI != nil, let bytes=source.dataRepresentation else {return nil}
        p.pdfBackground=bytes
        return (p,links(on:source,in:pdf),
                PDFRect(x:Double(box.minX),y:Double(box.minY),width:Double(box.width),height:Double(box.height)),rotation)
    }
    /// A template with one source page (counted from 0) as its paper, its websites and checkboxes
    /// kept; nil when the page cannot be read safely.
    static func template(page i:Int,in pdf:PDFDocument,name:String,collection:String)->PageTemplate? {
        guard let read=sourcePage(i,in:pdf), let bytes=read.page.pdfBackground else {return nil}
        let areas=PDFLinks.resolve([read.links],cropBoxes:[read.cropBox],rotations:[read.rotation],pageIDs:[nil],forTemplate:true)
        return PageTemplate.fromPDFPage(name:name,collection:collection,pdfPage:bytes,width:read.page.width,height:read.page.height,
                                        printDPI:read.page.printDPI,tapAreas:areas.first ?? [])
    }
    /// Links and checkboxes on one source page, as plain values in PDF user space.
    /// Page targets are 0-based indexes into `document`.
    static func links(on page:PDFPage,in document:PDFDocument)->[PDFFoundLink] {
        var found:[PDFFoundLink]=[]
        for annotation in page.annotations {
            let b=annotation.bounds
            let rect=PDFRect(x:Double(b.minX),y:Double(b.minY),width:Double(b.width),height:Double(b.height))
            switch annotation.type {
            case "Link":
                if let target=annotation.destination?.page {
                    let index=document.index(for:target)
                    if index != NSNotFound {found.append(PDFFoundLink(rect:rect,target:.page(index),name:nil))}
                } else if let url=annotation.url ?? (annotation.action as? PDFActionURL)?.url {
                    found.append(PDFFoundLink(rect:rect,target:.url(url.absoluteString),name:nil))
                } else if let target=(annotation.action as? PDFActionGoTo)?.destination.page {
                    let index=document.index(for:target)
                    if index != NSNotFound {found.append(PDFFoundLink(rect:rect,target:.page(index),name:nil))}
                }
            case "Widget":
                guard annotation.widgetFieldType == .button, annotation.widgetControlType == .checkBoxControl else{continue}
                found.append(PDFFoundLink(rect:rect,target:.checkbox(on:annotation.buttonWidgetState == .onState),name:annotation.fieldName))
            default: continue
            }
        }
        return found
    }
    @discardableResult static func draw(_ data:Data, in rect:CGRect, context:CGContext) -> Bool {
        guard let provider=CGDataProvider(data:data as CFData), let pdf=CGPDFDocument(provider), let p=pdf.page(at:1) else{return false}
        context.saveGState();context.clip(to:rect);context.setFillColor(UIColor.white.cgColor);context.fill(rect)
        context.translateBy(x:rect.minX,y:rect.maxY);context.scaleBy(x:1,y:-1)
        context.concatenate(p.getDrawingTransform(.cropBox,rect:CGRect(origin:.zero,size:rect.size),rotate:0,preserveAspectRatio:true));context.drawPDFPage(p);context.restoreGState();return true
    }
    /// The words a page prints, for search (KAN-169); nil when it is a scan or cannot be read.
    /// Works on its own copy of the document, away from the main thread.
    nonisolated static func printedText(_ data: Data) -> String? {
        autoreleasepool { PDFDocument(data: data)?.page(at: 0)?.string }
    }
    static func preview(_ page:DomainPage)->UIImage? {
        guard let data=page.pdfBackground else{return nil}
        let scale=min(page.rasterScale,2048/max(page.width,page.height));let size=CGSize(width:page.width*scale,height:page.height*scale)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        return UIGraphicsImageRenderer(size:size,format:format).image{ _ = draw(data,in:CGRect(origin:.zero,size:size),context:$0.cgContext) }
    }
}

// Thumbnail rendering constructs an offscreen Metal view and waits for GPU
// completion. Keep it away from rapid Pencil input rather than re-rendering
// after every completed stroke. All UI work stays on the main actor.
@MainActor enum PencilPreviewActivity {
    private static var lastContact = -Double.infinity
    private static var touching=false
    static func contact(_ active:Bool){touching=active;lastContact=ProcessInfo.processInfo.systemUptime}
    static var isIdle:Bool { !touching && ProcessInfo.processInfo.systemUptime-lastContact >= 0.9 }
}
struct PagePreview23: View {
    let page:DomainPage
    var maxWidth:CGFloat=220
    var maxDimension:Int=480
    @State private var thumbnail:UIImage?
    var body:some View {
        Group {if let thumbnail {Image(uiImage:thumbnail).resizable().aspectRatio(contentMode:.fit)}else{Rectangle().fill(Color(white:0.93))}}
            .aspectRatio(CGFloat(page.width/page.height),contentMode:.fit).frame(maxWidth:maxWidth)
            .task(id:page) { await refresh() }.onDisappear{thumbnail=nil}
    }
    @MainActor private func refresh() async {
        // Unchanged pages show at once when a panel reopens or scrolls back.
        if let hit = PageThumbnailCache.cached(page, maxDimension: maxDimension) { thumbnail = hit; return }
        do {
            if thumbnail != nil {try await Task.sleep(nanoseconds:900_000_000)}
            while !PencilPreviewActivity.isIdle {try await Task.sleep(nanoseconds:250_000_000)}
            try Task.checkCancellation()
            thumbnail=PageThumbnailCache.image(page,maxDimension:maxDimension)
        } catch { return }
    }
}
