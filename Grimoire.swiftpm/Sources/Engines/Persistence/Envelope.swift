import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

struct Envelope: Codable {
    var payload: Data; var digest: Data
    init(_ book: Notebook) throws { payload = try JSONEncoder().encode(book); digest = Data(SHA256.hash(data:payload)) }
    func decode() throws -> Notebook { guard digest == Data(SHA256.hash(data:payload)) else { throw CocoaError(.fileReadCorruptFile) }; let b = try JSONDecoder().decode(Notebook.self,from:payload); try b.validate(); return b }
}
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .data, .png, .pdf, .svg, .zip] }
    var data: Data
    init(data:Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }; data = d }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}
