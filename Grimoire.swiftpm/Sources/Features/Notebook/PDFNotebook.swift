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
    nonisolated static func make(data: Data, title: String, skipUnreadable: Bool = false) throws -> (document: DomainDocument, skipped: [Int]) {
        guard data.count <= 100_000_000 else {throw ImportError.limit}
        guard let pdf = PDFDocument(data:data) else {throw ImportError.invalid}
        guard !pdf.isLocked else {throw ImportError.locked}
        // Grimoire keeps each source page as its own PDF; an owner restriction on copying blocks that.
        guard pdf.allowsCopying else {throw ImportError.restricted}
        guard pdf.pageCount > 0 else {throw ImportError.invalid}
        guard pdf.pageCount <= 100 else {throw ImportError.limit}
        var pages:[DomainPage]=[]
        var total=0
        var skipped:[Int]=[]
        for i in 0..<pdf.pageCount {
            guard let source=pdf.page(at:i), let ref=source.pageRef, PDFGeometry.usable(ref.getBoxRect(.cropBox)) else {
                if skipUnreadable { skipped.append(i+1); continue }
                throw ImportError.page(i+1)
            }
            let box=ref.getBoxRect(.cropBox)
            let rotation=((ref.rotationAngle % 360)+360)%360
            let sideways=rotation==90 || rotation==270
            var p=DomainPage(); p.name="Page \(i+1)"; p.width=Double(sideways ? box.height : box.width);p.height=Double(sideways ? box.width : box.height)
            guard p.fitPrintDPI(), let bytes = source.dataRepresentation else {
                if skipUnreadable { skipped.append(i+1); continue }
                throw ImportError.page(i+1)
            }
            total += bytes.count; guard total <= 100_000_000 else {throw ImportError.limit}
            p.pdfBackground=bytes; p.layers[0].name="Annotations";pages.append(p)
        }
        guard UnreadablePages.canSkip(skipped: skipped, total: pdf.pageCount) else { throw ImportError.page(skipped.first ?? 1) }
        var doc=DomainDocument();doc.title=title;doc.pages=pages;doc.selectedPageID=pages.first?.id;try doc.validate();return (doc, skipped)
    }
    @discardableResult static func draw(_ data:Data, in rect:CGRect, context:CGContext) -> Bool {
        guard let provider=CGDataProvider(data:data as CFData), let pdf=CGPDFDocument(provider), let p=pdf.page(at:1) else{return false}
        context.saveGState();context.clip(to:rect);context.setFillColor(UIColor.white.cgColor);context.fill(rect)
        context.translateBy(x:rect.minX,y:rect.maxY);context.scaleBy(x:1,y:-1)
        // getDrawingTransform shrinks a page to fit but never enlarges it, so it gets the page's own size
        // and the scale is set here. The canvas draws into a picture several times larger than the page.
        let box=p.getBoxRect(.cropBox),size=p.rotationAngle % 180 == 0 ? box.size : CGSize(width:box.height,height:box.width)
        let fit=PDFGeometry.fit(size,in:rect.size)
        context.translateBy(x:fit.x,y:fit.y);context.scaleBy(x:fit.scale,y:fit.scale)
        context.concatenate(p.getDrawingTransform(.cropBox,rect:CGRect(origin:.zero,size:size),rotate:0,preserveAspectRatio:true));context.drawPDFPage(p);context.restoreGState();return true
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
