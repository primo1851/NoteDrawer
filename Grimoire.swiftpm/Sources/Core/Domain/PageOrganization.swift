import Foundation

// Page creation and duplication rules shared by every Add page entry point (GRI-301, GRI-602).

extension DomainLayer {
    /// An editable copy: new layer and stroke IDs, detached from any linked asset.
    func cloned() -> DomainLayer {
        var copy = self
        copy.id = UUID()
        copy.detachAsset()
        copy.children = children.map { $0.cloned() }
        copy.renewVectorIDs()
        return copy
    }
}

extension DomainPage {
    /// A copy that sits after the original. It keeps paper, section, tags and outgoing links;
    /// it is not bookmarked, so the bookmark list does not gain a second entry for the same sheet.
    func duplicated() -> DomainPage {
        var copy = self
        copy.id = UUID()
        copy.name = name + " copy"
        copy.bookmarked = nil
        copy.layers = layers.map { $0.cloned() }
        return copy
    }
}

extension DomainDocument {
    /// The page Add page creates after `source`. Order of precedence:
    /// the source page's paper and section, then the notebook's default setup
    /// (which also supplies the writing nib), then an explicitly chosen template.
    func newPage(following source: DomainPage, layers: [DomainLayer],
                 template: PaperPreset? = nil, image: Data? = nil) -> (page: DomainPage, setupNib: UUID?) {
        var next = DomainPage().inheritPaper(from: source)
        next.sectionID = source.sectionID
        next.layers = layers
        var nib: UUID?
        if let setup = defaultSetup {
            next.layers = []
            nib = setup.apply(to: &next)
        }
        template?.applying(image, to: &next)
        return (next, nib)
    }
}
