import UIKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Deliberately separate from the existing proof export. Preserve the full precision
// of advanced layers, then composite into a linear-light half-float page context.
// Basic/PencilKit/image sources retain their original precision.
@MainActor enum ProfessionalExport {
    static func png16(_ page:DomainPage)->Data? {
        let interval = RenderingDiagnostics.signposter.beginInterval("16-bit PNG export")
        defer { RenderingDiagnostics.signposter.endInterval("16-bit PNG export", interval) }
        guard let pixels=page.rasterPixels else{return nil}
        let w=pixels.width,h=pixels.height
        let p3=page.exportProfile == .displayP3
        guard let linear=CGColorSpace(name:p3 ? CGColorSpace.extendedLinearDisplayP3 : CGColorSpace.extendedLinearSRGB),
              let encoded=CGColorSpace(name:p3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB) else{return nil}
        let info=CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue).union(.floatComponents).union(.byteOrder16Little)
        guard let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:16,bytesPerRow:0,space:linear,bitmapInfo:info.rawValue),
              let raw=context.data,context.bitsPerComponent==16 else{return nil}
        var failed=false
        context.translateBy(x:0,y:CGFloat(h));context.scaleBy(x:CGFloat(w)/CGFloat(page.width),y:-CGFloat(h)/CGFloat(page.height))
        UIGraphicsPushContext(context)
        ProofExport.draw(page,context,highPrecision:true,onFailure:{failed=true})
        UIGraphicsPopContext()
        context.flush()
        guard !failed else{return nil}
        // The page is opaque. Convert half-float linear channels to 16-bit encoded
        // values using a lookup table to avoid millions of pow() calls.
        let lookup=(0...Int(UInt16.max)).map{ProfessionalColor.output16(Float(Float16(bitPattern:UInt16($0)))).bigEndian}
        var bytes=Data(count:w*h*8)
        bytes.withUnsafeMutableBytes { destination in
            guard let out=destination.baseAddress?.assumingMemoryBound(to:UInt16.self) else{return}
            for y in 0..<h {
                let row=raw.advanced(by:y*context.bytesPerRow).assumingMemoryBound(to:UInt16.self)
                for x in 0..<w {
                    let i=x*4,j=(y*w+x)*4
                    out[j]=lookup[Int(row[i])];out[j+1]=lookup[Int(row[i+1])];out[j+2]=lookup[Int(row[i+2])];out[j+3]=UInt16.max
                }
            }
        }
        let bitmap=CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue).union(.byteOrder16Big)
        guard let provider=CGDataProvider(data:bytes as CFData),let image=CGImage(width:w,height:h,bitsPerComponent:16,bitsPerPixel:64,bytesPerRow:w*8,space:encoded,bitmapInfo:bitmap,provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return nil}
        let output=NSMutableData()
        guard let destination=CGImageDestinationCreateWithData(output as CFMutableData,UTType.png.identifier as CFString,1,nil) else{return nil}
        let properties=[kCGImagePropertyDPIWidth:Double(page.effectiveDPI),kCGImagePropertyDPIHeight:Double(page.effectiveDPI)] as CFDictionary
        CGImageDestinationAddImage(destination,image,properties)
        guard CGImageDestinationFinalize(destination),
              ProfessionalColor.matchesPNG(output as Data, pixels: pixels, depth: 16) else{return nil}
        return output as Data
    }
}

extension ProfessionalExport {
    /// Coordinate a private directory for upload so Foundation creates a standard ZIP.
    /// Read the coordinated URL inside the accessor, before its temporary lifetime ends.
    static func markdown(_ page: DomainPage, notebook: UUID) throws -> Data {
        guard let png = ProofExport.png(page) else { throw DomainError.invalid }
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let folder = root.appendingPathComponent("Page", isDirectory: true)
        let asset = folder.appendingPathComponent(NotebookMarkdown.assetName)
        try fm.createDirectory(at: asset.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: asset)
        let text = NotebookMarkdown.text(page: page, notebook: notebook)
        try text.write(to: folder.appendingPathComponent(NotebookMarkdown.documentName), atomically: true, encoding: .utf8)

        var error: NSError?
        var archive: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &error) { url in
            archive = Result { try Data(contentsOf: url) }
        }
        if let error { throw error }
        guard let archive else { throw DomainError.missing }
        let data = try archive.get()
        let index = try ZipIndex(data)
        guard !index.recovered, index.entries.keys.contains(where: { path in
            guard path.hasSuffix(NotebookMarkdown.documentName) else { return false }
            let prefix = String(path.dropLast(NotebookMarkdown.documentName.count))
            return index.entries[prefix + NotebookMarkdown.assetName]?.size == png.count
                && index.entries[path]?.size == text.utf8.count
        }) else { throw DomainError.invalid }
        return data
    }
}
