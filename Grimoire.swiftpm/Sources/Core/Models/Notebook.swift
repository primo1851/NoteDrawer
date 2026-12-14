import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

struct Page: Codable, Identifiable {
    var id = UUID(); var name = "Page"; var dabs: [Dab] = []; var ink = Data(); var image: Data?; var vector = CGPoint(x:384,y:480)
    var visible = [true,true,true,true]; var opacity = [1.0,1.0,1.0,1.0]; var order = [3,1,0,2]; var multiply = false; var size = 24.0
}
struct Notebook: Codable, Identifiable {
    var version = 1; var id = UUID(); var name = "Untitled notebook"; var pages = [Page()]; var selected = 0; var revision = 0
    func validate() throws {
        guard version == 1, !pages.isEmpty, pages.indices.contains(selected), Set(pages.map(\.id)).count == pages.count, pages.allSatisfy({ $0.visible.count == 4 && $0.opacity.count == 4 && $0.opacity.allSatisfy { $0.isFinite && (0...1).contains($0) } && $0.order.sorted() == [0,1,2,3] && $0.size.isFinite && (2...80).contains($0.size) }) else { throw CocoaError(.fileReadCorruptFile) }
        for p in pages { if !p.ink.isEmpty { _ = try PKDrawing(data:p.ink) }; if let data = p.image, UIImage(data:data) == nil { throw CocoaError(.fileReadCorruptFile) } }
    }
}
