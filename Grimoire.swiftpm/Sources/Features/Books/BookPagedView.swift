import SwiftUI
import UIKit

/// The edit menu for selected book text, shared by the scrolling and the page-by-page views.
enum BookMarkMenu {
    static func menu(for range: NSRange, suggested: [UIMenuElement], hasMark: (NSRange) -> Bool,
                     onMark: @escaping (NSRange, BookMarkAction) -> Void) -> UIMenu {
        guard range.length > 0 else { return UIMenu(children: suggested) }
        var actions: [UIMenuElement] = [
            UIAction(title: "Highlight", image: UIImage(systemName: "highlighter")) { _ in onMark(range, .highlight) },
            UIAction(title: "Underline", image: UIImage(systemName: "underline")) { _ in onMark(range, .underline) },
            UIAction(title: "Quote to notes", image: UIImage(systemName: "text.quote")) { _ in onMark(range, .quote) },
        ]
        if hasMark(range) {
            actions.append(UIAction(title: "Remove mark", image: UIImage(systemName: "eraser"), attributes: .destructive) { _ in onMark(range, .remove) })
        }
        return UIMenu(children: actions + suggested)
    }
}

/// The reflowed text laid out page by page and turned sideways, like a printed book (E8).
/// Two pages sit side by side when the reader is wide and in landscape.
struct BookPagedView: UIViewRepresentable {
    let layout: BookTextLayout
    let key: String
    let typography: BookTypography
    let target: (location: Int, length: Int, token: UUID)?
    let hasMark: (NSRange) -> Bool
    let onMark: (NSRange, BookMarkAction) -> Void
    let onScroll: (Int) -> Void
    /// The page shown (from 1) and how many pages the chapter has.
    let onPage: (Int, Int) -> Void
    /// Turned before the first page (-1) or after the last (+1).
    let onPastEnd: (Int) -> Void

    func makeUIView(context: Context) -> PagedBookView { PagedBookView() }

    func updateUIView(_ view: PagedBookView, context: Context) {
        view.hasMark = hasMark
        view.onMark = onMark
        view.onScroll = onScroll
        view.onPage = onPage
        view.onPastEnd = onPastEnd
        let colors = BookTheme.colors(typography.theme)
        view.backgroundColor = colors.background
        view.tintColor = UIColor(red: 0.44, green: 0.28, blue: 0.56, alpha: 1)
        let newTarget = target.map { $0.token != view.targetToken } ?? false
        view.setText(layout.string, key: key, chapter: layout.chapter, margin: CGFloat(typography.margin),
                     keepsPlace: !newTarget)
        if let target, newTarget {
            view.targetToken = target.token
            view.show(location: target.location, length: target.length)
        }
    }
}

final class PagedBookView: UIView, UITextViewDelegate, UIGestureRecognizerDelegate {
    var hasMark: (NSRange) -> Bool = { _ in false }
    var onMark: (NSRange, BookMarkAction) -> Void = { _, _ in }
    var onScroll: (Int) -> Void = { _ in }
    var onPage: (Int, Int) -> Void = { _, _ in }
    var onPastEnd: (Int) -> Void = { _ in }
    var targetToken: UUID?

    private static let maxPages = 2000
    private let scroll = UIScrollView()
    private var text = NSAttributedString()
    private var storage: NSTextStorage?
    private var manager: NSLayoutManager?
    private var pages: [UITextView] = []
    private var key = ""
    private var chapter = -1
    private var margin: CGFloat = 48
    private var builtSize = CGSize.zero
    private var columns = 1
    private var pending: (location: Int, length: Int)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.isPagingEnabled = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.delegate = self
        addSubview(scroll)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        scroll.addGestureRecognizer(tap)
        accessibilityHint = "Swipe or tap the page edges to turn pages."
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var backgroundColor: UIColor? {
        didSet { scroll.backgroundColor = backgroundColor }
    }

    func setText(_ newText: NSAttributedString, key newKey: String, chapter newChapter: Int, margin newMargin: CGFloat, keepsPlace: Bool) {
        guard newKey != key || newMargin != margin else { return }
        let place = keepsPlace && newChapter == chapter ? currentLocation : nil
        text = newText
        key = newKey
        chapter = newChapter
        margin = newMargin
        rebuild(at: place ?? 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        if bounds.size != builtSize { rebuild(at: currentLocation ?? 0) }
    }

    /// Lays the chapter into page-sized text containers that share one layout.
    private func rebuild(at location: Int) {
        pages.forEach { $0.removeFromSuperview() }
        pages = []
        guard bounds.width > 80, bounds.height > 80 else { builtSize = .zero; return }
        builtSize = bounds.size
        columns = bounds.width > bounds.height && bounds.width >= 900 ? 2 : 1
        let pageWidth = bounds.width / CGFloat(columns)
        let side = columns == 2 ? min(margin, 72) : margin
        let inset = UIEdgeInsets(top: 28, left: side, bottom: 36, right: side)
        let size = CGSize(width: max(60, pageWidth - inset.left - inset.right), height: max(60, bounds.height - inset.top - inset.bottom))
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        self.storage = storage
        self.manager = manager
        let glyphs = manager.numberOfGlyphs
        while pages.count < Self.maxPages {
            let container = NSTextContainer(size: size)
            manager.addTextContainer(container)
            let range = manager.glyphRange(for: container)
            let view = UITextView(frame: CGRect(x: CGFloat(pages.count) * pageWidth, y: 0, width: pageWidth, height: bounds.height), textContainer: container)
            view.isEditable = false
            view.isSelectable = true
            view.isScrollEnabled = false
            view.dataDetectorTypes = []
            view.backgroundColor = .clear
            view.textContainerInset = inset
            view.adjustsFontForContentSizeCategory = false
            view.delegate = self
            view.tintColor = tintColor
            scroll.addSubview(view)
            pages.append(view)
            // Stop at the end, or when a page takes nothing (an image taller than the page).
            if NSMaxRange(range) >= glyphs || range.length == 0 { break }
        }
        if pages.count > 1, let last = pages.last, manager.glyphRange(for: last.textContainer).length == 0 {
            last.removeFromSuperview()
            pages.removeLast()
        }
        let screens = Int((Double(pages.count) / Double(columns)).rounded(.up))
        scroll.contentSize = CGSize(width: CGFloat(max(1, screens)) * bounds.width, height: bounds.height)
        turn(toPage: page(containing: location), animated: false)
        if let pending {
            self.pending = nil
            show(location: pending.location, length: pending.length)
        }
    }

    /// Brings a place into view; a length selects it, for search results.
    func show(location: Int, length: Int) {
        guard !pages.isEmpty, let storage else { pending = (location, length); return }
        let index = page(containing: location)
        turn(toPage: index, animated: false)
        if length > 0, location < storage.length {
            pages[index].selectedRange = NSRange(location: location, length: min(length, storage.length - location))
        }
    }

    private func page(containing location: Int) -> Int {
        guard let manager, let storage, storage.length > 0 else { return 0 }
        let glyph = manager.glyphIndexForCharacter(at: max(0, min(location, storage.length - 1)))
        guard let container = manager.textContainer(forGlyphAt: glyph, effectiveRange: nil) else { return 0 }
        return pages.firstIndex { $0.textContainer === container } ?? 0
    }

    private var currentPage: Int {
        guard bounds.width > 0 else { return 0 }
        return max(0, min(pages.count - 1, Int((scroll.contentOffset.x / bounds.width).rounded()) * columns))
    }

    private var currentLocation: Int? {
        guard let manager, pages.indices.contains(currentPage) else { return nil }
        let glyphs = manager.glyphRange(for: pages[currentPage].textContainer)
        return manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).location
    }

    private func turn(toPage index: Int, animated: Bool) {
        let screen = max(0, index) / columns
        scroll.setContentOffset(CGPoint(x: CGFloat(screen) * bounds.width, y: 0), animated: animated)
        if !animated { report() }
    }

    private func report() {
        let page = currentPage, count = pages.count
        let location = currentLocation
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onPage(page + 1, max(1, count))
            if let location { self.onScroll(location) }
        }
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        let x = gesture.location(in: self).x
        if x < bounds.width * 0.12 { step(-1) } else if x > bounds.width * 0.88 { step(1) }
    }

    private func step(_ direction: Int) {
        let next = currentPage + direction * columns
        if next < 0 { onPastEnd(-1) } else if next >= pages.count { onPastEnd(1) } else { turn(toPage: next, animated: true) }
    }

    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [], action: #selector(nextPage)),
         UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(previousPage))]
    }
    @objc private func nextPage() { step(1) }
    @objc private func previousPage() { step(-1) }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // MARK: Text and scrolling

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        BookMarkMenu.menu(for: range, suggested: suggestedActions, hasMark: hasMark, onMark: onMark)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView === scroll { report() }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        if scrollView === scroll { report() }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard scrollView === scroll else { return }
        // Pulling past the first or last page goes on to the next chapter.
        let pull: CGFloat = 70
        if scroll.contentOffset.x < -pull { onPastEnd(-1) }
        else if scroll.contentOffset.x > scroll.contentSize.width - bounds.width + pull { onPastEnd(1) }
        else if !decelerate { report() }
    }
}
