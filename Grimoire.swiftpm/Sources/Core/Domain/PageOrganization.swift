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

/// Small enough to render at every supported DPI. Size changes leave document coordinates intact.
struct NotebookPageFormat: Codable, Equatable {
    enum Size: String, Codable, CaseIterable {
        case a4 = "A4", a5 = "A5", letter = "US Letter"

        var points: (Double, Double) {
            switch self {
            case .a4: return (210.0 / 25.4 * 72, 297.0 / 25.4 * 72)
            case .a5: return (148.0 / 25.4 * 72, 210.0 / 25.4 * 72)
            case .letter: return (612, 792)
            }
        }
    }

    var size: Size = .a4
    var landscape = false

    var dimensions: (width: Double, height: Double) {
        let (w, h) = size.points
        return landscape ? (h, w) : (w, h)
    }

    static func matching(_ page: DomainPage) -> Self? {
        for size in Size.allCases {
            let format = Self(size: size, landscape: page.width > page.height)
            let d = format.dimensions
            if abs(page.width - d.width) < 0.01 && abs(page.height - d.height) < 0.01 { return format }
        }
        return nil
    }

    func apply(to page: inout DomainPage) {
        let d = dimensions
        page.width = d.width
        page.height = d.height
        // An area that fell off a smaller page could not be tapped, or saved.
        let kept = (page.tapAreas ?? []).filter { TapAreas.valid([$0], pageWidth: d.width, pageHeight: d.height) }
        page.tapAreas = kept.isEmpty ? nil : kept
    }
}

extension DomainDocument {
    /// The page Add page creates after `source`. Order of precedence:
    /// source paper and section, then custom paper or the notebook's default setup
    /// (which also supplies the writing nib), then an explicitly chosen template.
    func newPage(following source: DomainPage, layers: [DomainLayer],
                 template: PaperPreset? = nil, image: Data? = nil) -> (page: DomainPage, setupNib: UUID?) {
        var next = DomainPage().inheritPaper(from: source)
        newPageFormat?.apply(to: &next)
        next.sectionID = source.sectionID
        next.layers = layers
        var nib: UUID?
        if let setup = defaultSetup {
            next.layers = []
            nib = setup.apply(to: &next)
        } else {
            newPagePaper?.applying(nil, to: &next)
        }
        template?.applying(image, to: &next)
        return (next, nib)
    }
}
