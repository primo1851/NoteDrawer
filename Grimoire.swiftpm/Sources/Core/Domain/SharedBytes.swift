import Foundation

// Pictures on pages (imported PDFs, scans, custom paper) are large and almost never change. Copies of
// a document share their bytes, so the same storage is the same picture and needs no reading.

extension Data {
    /// The same bytes in the same place in memory. False says nothing: compare the contents then.
    func isSameStorage(as other: Data) -> Bool {
        guard count == other.count, count > 0 else { return false }
        return withUnsafeBytes { mine in other.withUnsafeBytes { mine.baseAddress == $0.baseAddress } }
    }
}

extension DomainPage {
    /// The same answer as `==`, without reading a background that both pages share.
    func matches(_ other: DomainPage) -> Bool {
        var mine = self, theirs = other
        Self.dropShared(&mine.pdfBackground, &theirs.pdfBackground)
        Self.dropShared(&mine.paperBackground, &theirs.paperBackground)
        return mine == theirs
    }

    private static func dropShared(_ mine: inout Data?, _ theirs: inout Data?) {
        guard let a = mine, let b = theirs, a.isSameStorage(as: b) else { return }
        mine = nil
        theirs = nil
    }
}

extension DomainDocument {
    /// The same answer as `==`, without reading the backgrounds that both documents share.
    func matches(_ other: DomainDocument) -> Bool {
        guard pages.count == other.pages.count else { return false }
        var mine = self, theirs = other
        mine.pages = []
        theirs.pages = []
        return mine == theirs && zip(pages, other.pages).allSatisfy { $0.matches($1) }
    }
}
