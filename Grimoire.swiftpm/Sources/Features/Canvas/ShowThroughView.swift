import UIKit

/// The back of the leaf, mirrored and faint, between the paper and the ink (KAN-150). Its picture
/// is drawn once the page has settled, so turning to a page waits for nothing.
@MainActor final class ShowThroughView: UIImageView {
    private(set) var page: DomainPage?
    /// Called when what shows through changes.
    var changed: (() -> Void)?
    private var drawing: Task<Void, Never>?
    private var wanted: (back: DomainPage?, paper: PaperFinish) = (nil, .smooth)

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .scaleToFill
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIAccessibility.darkerSystemColorsStatusDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) unsupported") }

    func show(_ back: DomainPage?, on paper: PaperFinish) {
        wanted = (back, paper)
        refresh()
    }
    /// Calm mode, Increase Contrast and turning Living ink off leave only this side's writing.
    @objc private func refresh() {
        let back = InkLook.current.isPlain ? nil : wanted.back
        let strength = CGFloat(ShowThrough.strength(on: wanted.paper))
        if alpha != strength { alpha = strength }
        guard back != page else { return }
        page = back
        drawing?.cancel()
        drawing = nil
        image = back.flatMap { Self.kept($0)?.image }
        changed?()
        guard let back, image == nil else { return }
        drawing = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 350_000_000)
                while !PencilPreviewActivity.isIdle { try await Task.sleep(nanoseconds: 200_000_000) }
            } catch { return }
            guard let self, self.page == back else { return }
            let made = Self.picture(of: back)
            if UIAccessibility.isReduceMotionEnabled { self.image = made } else {
                UIView.transition(with: self, duration: 0.3, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.image = made }
            }
            self.changed?()
        }
    }

    // MARK: Pictures

    private final class Kept {
        let page: DomainPage, look: InkLook, image: UIImage
        init(page: DomainPage, look: InkLook, image: UIImage) { self.page = page; self.look = look; self.image = image }
    }
    private static let pictures: NSCache<NSString, Kept> = {
        let cache = NSCache<NSString, Kept>()
        cache.countLimit = 12
        return cache
    }()
    private static func kept(_ page: DomainPage) -> Kept? {
        guard let kept = pictures.object(forKey: page.id.uuidString as NSString),
              kept.look == InkLook.current.settings, kept.page == page else { return nil }
        return kept
    }

    /// The page's layers without its paper, mirrored, as seen from the other side of the leaf.
    static func picture(of page: DomainPage) -> UIImage? {
        if let kept = kept(page) { return kept.image }
        let factor = Double(ShowThrough.pictureSize) / max(page.width, page.height, 1)
        let pixels = PagePixels(width: max(1, Int((page.width * factor).rounded())), height: max(1, Int((page.height * factor).rounded())))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let look = InkLook.current.settings
        let image = look.drawing {
            UIGraphicsImageRenderer(size: CGSize(width: pixels.width, height: pixels.height), format: format).image { renderer in
                let context = renderer.cgContext
                context.translateBy(x: CGFloat(pixels.width), y: 0)
                context.scaleBy(x: -CGFloat(pixels.width) / CGFloat(page.width), y: CGFloat(pixels.height) / CGFloat(page.height))
                ProofExport.drawLayers(page.layers, page: page, context: context, previewPixels: pixels, highPrecision: false, onFailure: nil)
            }
        }
        pictures.setObject(Kept(page: page, look: look, image: image), forKey: page.id.uuidString as NSString)
        return image
    }

    /// The backs drawn into pages for as long as `body` takes: for exports that ask for them, and
    /// the preview of a page with layer effects.
    private(set) static var backs: [UUID: DomainPage] = [:]
    static func drawing<T>(_ pages: [UUID: DomainPage], _ body: () -> T) -> T {
        let before = backs
        backs = pages
        defer { backs = before }
        return body()
    }
    static func drawBack(of page: DomainPage, in bounds: CGRect) {
        guard let back = backs[page.id], !InkLook.current.isPlain, let image = picture(of: back) else { return }
        image.draw(in: bounds, blendMode: .normal, alpha: CGFloat(ShowThrough.strength(on: page.inkPaper)))
    }
}
