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
/// Two pages sit side by side when the reader is wide and in landscape, or when asked for.
struct BookPagedView: UIViewRepresentable {
    let layout: BookTextLayout
    let key: String
    let typography: BookTypography
    let target: BookTarget?
    let hasMark: (NSRange) -> Bool
    let onMark: (NSRange, BookMarkAction) -> Void
    let onScroll: (Int) -> Void
    /// The page shown (from 1) and how many pages the chapter has.
    let onPage: (Int, Int) -> Void
    /// Turned before the first page (-1) or after the last (+1).
    let onPastEnd: (Int) -> Void
    /// "slide", "curl" or "none" (E13).
    var turnStyle = "slide"
    /// Taps anywhere but the left edge go forward.
    var tapForward = false
    var onLink: (BookReaderLink) -> Void = { _ in }
    /// A tap in the middle of the page (or along the top, when taps go forward).
    var onTap: () -> Void = {}
    /// A page was turned.
    var onReading: () -> Void = {}
    /// The size pages are cut for.
    var onPageSize: (CGSize) -> Void = { _ in }

    func makeUIView(context: Context) -> PagedBookView { PagedBookView() }

    func updateUIView(_ view: PagedBookView, context: Context) {
        view.hasMark = hasMark
        view.onMark = onMark
        view.onScroll = onScroll
        view.onPage = onPage
        view.onPastEnd = onPastEnd
        view.onLink = onLink
        view.onTap = onTap
        view.onReading = onReading
        view.onPageSize = onPageSize
        view.tapForward = tapForward
        view.turnStyle = turnStyle
        let colors = BookTheme.colors(typography.theme)
        view.backgroundColor = colors.background
        view.tintColor = BookTheme.tint
        let newTarget = target.map { $0.token != view.targetToken } ?? false
        view.setText(layout.string, key: key, chapter: layout.chapter,
                     measure: PagedBookView.Measure(margin: CGFloat(typography.margin), lineLength: typography.lineLength,
                                                    size: typography.size, columns: typography.columns),
                     keepsPlace: !newTarget)
        if let target, newTarget {
            view.targetToken = target.token
            view.show(location: target.location, length: target.length)
        }
    }
}

final class PagedBookView: UIView, UITextViewDelegate, UIGestureRecognizerDelegate {
    /// What sets the page size: margins, line length, type size and columns.
    struct Measure: Equatable {
        var margin: CGFloat = 48
        var lineLength: Double?
        var size = 19.0
        var columns: Int?
    }

    var hasMark: (NSRange) -> Bool = { _ in false }
    var onMark: (NSRange, BookMarkAction) -> Void = { _, _ in }
    var onScroll: (Int) -> Void = { _ in }
    var onPage: (Int, Int) -> Void = { _, _ in }
    /// The size pages are cut for, so the whole book can be counted at the same size.
    var onPageSize: (CGSize) -> Void = { _ in }
    var onPastEnd: (Int) -> Void = { _ in }
    var onLink: (BookReaderLink) -> Void = { _ in }
    var onTap: () -> Void = {}
    var onReading: () -> Void = {}
    var tapForward = false
    var turnStyle = "slide" {
        didSet { if turnStyle != oldValue { applyTurnStyle() } }
    }
    var targetToken: UUID?

    private static let maxPages = 2000
    private let scroll = UIScrollView()
    private let swipeForward = UISwipeGestureRecognizer()
    private let swipeBack = UISwipeGestureRecognizer()
    private var text = NSAttributedString()
    private var storage: NSTextStorage?
    private var manager: NSLayoutManager?
    private var pages: [UITextView] = []
    private var key = ""
    private var chapter = -1
    private var measure = Measure()
    private var builtSize = CGSize.zero
    private var columns = 1
    private var pending: (location: Int, length: Int)?
    /// The place being read, kept through every relayout (rotation, Split View, type changes)
    /// so the page shown never drifts; it moves only when the reader turns a page or jumps (E16).
    private var anchor: Int?
    /// A pull past the first or last page, carried out once the bounce has settled.
    private var pastEnd: Int?
    private var selectionLength = 0
    private var cleared = Date.distantPast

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
        let swipes: [(UISwipeGestureRecognizer, UISwipeGestureRecognizer.Direction)] = [(swipeForward, .left), (swipeBack, .right)]
        for (swipe, direction) in swipes {
            swipe.direction = direction
            swipe.addTarget(self, action: #selector(swiped(_:)))
            swipe.delegate = self
            scroll.addGestureRecognizer(swipe)
        }
        applyTurnStyle()
        accessibilityHint = "Swipe or tap the sides of the page to turn pages."
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var backgroundColor: UIColor? {
        didSet { scroll.backgroundColor = backgroundColor }
    }

    /// Sliding pages follow the finger; a curl or an instant turn comes from a swipe or a tap.
    private func applyTurnStyle() {
        let slides = turnStyle != "curl" && turnStyle != "none"
        scroll.isScrollEnabled = slides
        swipeForward.isEnabled = !slides
        swipeBack.isEnabled = !slides
    }

    func setText(_ newText: NSAttributedString, key newKey: String, chapter newChapter: Int, measure newMeasure: Measure, keepsPlace: Bool) {
        guard newKey != key || newMeasure != measure else { return }
        let place = keepsPlace && newChapter == chapter ? (anchor ?? currentLocation) : nil
        text = newText
        key = newKey
        chapter = newChapter
        measure = newMeasure
        anchor = place
        rebuild(at: place ?? 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        if bounds.size != builtSize { rebuild(at: anchor ?? currentLocation ?? 0) }
    }

    /// The page shape for a view size: columns, each page's width, the room around the text
    /// (the header and footer float over the page) and the text's size on a page.
    struct Geometry: Equatable {
        var columns: Int
        var pageWidth: CGFloat
        var inset: UIEdgeInsets
        var textSize: CGSize
    }

    static func geometry(bounds: CGSize, measure: Measure) -> Geometry {
        let automatic = bounds.width > bounds.height && bounds.width >= 900 ? 2 : 1
        let columns = measure.columns.map { $0 == 2 && bounds.width < 600 ? 1 : max(1, min(2, $0)) } ?? automatic
        let pageWidth = bounds.width / CGFloat(columns)
        let base = columns == 2 ? min(measure.margin, 72) : measure.margin
        let side = CGFloat(BookTypesetting.margin(width: Double(pageWidth), size: measure.size, characters: measure.lineLength, margin: Double(base)))
        let inset = UIEdgeInsets(top: 64, left: side, bottom: 76, right: side)
        let size = CGSize(width: max(60, pageWidth - inset.left - inset.right), height: max(60, bounds.height - inset.top - inset.bottom))
        return Geometry(columns: columns, pageWidth: pageWidth, inset: inset, textSize: size)
    }

    /// Cuts text into pages of one size. The reader and the whole-book page count both use this,
    /// so their pages break in the same places (E16).
    static func paginate(_ text: NSAttributedString, size: CGSize) -> (storage: NSTextStorage, manager: NSLayoutManager, containers: [NSTextContainer]) {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let glyphs = manager.numberOfGlyphs
        var containers: [NSTextContainer] = []
        while containers.count < maxPages {
            let container = NSTextContainer(size: size)
            manager.addTextContainer(container)
            containers.append(container)
            let range = manager.glyphRange(for: container)
            // Stop at the end, or when a page takes nothing (an image taller than the page).
            if NSMaxRange(range) >= glyphs || range.length == 0 { break }
        }
        if containers.count > 1, let last = containers.last, manager.glyphRange(for: last).length == 0 {
            manager.removeTextContainer(at: containers.count - 1)
            containers.removeLast()
        }
        return (storage, manager, containers)
    }

    /// Where each page starts in the text, as character locations.
    static func pageStarts(_ text: NSAttributedString, size: CGSize) -> [Int] {
        let cut = paginate(text, size: size)
        return cut.containers.map { container in
            cut.manager.characterRange(forGlyphRange: cut.manager.glyphRange(for: container), actualGlyphRange: nil).location
        }
    }

    /// Lays the chapter into page-sized text containers that share one layout.
    private func rebuild(at location: Int) {
        pages.forEach { $0.removeFromSuperview() }
        pages = []
        guard bounds.width > 80, bounds.height > 80 else { builtSize = .zero; return }
        builtSize = bounds.size
        let size = bounds.size
        DispatchQueue.main.async { [weak self] in self?.onPageSize(size) }
        let shape = Self.geometry(bounds: bounds.size, measure: measure)
        columns = shape.columns
        let cut = Self.paginate(text, size: shape.textSize)
        storage = cut.storage
        manager = cut.manager
        for container in cut.containers {
            let view = UITextView(frame: CGRect(x: CGFloat(pages.count) * shape.pageWidth, y: 0, width: shape.pageWidth, height: bounds.height), textContainer: container)
            view.isEditable = false
            view.isSelectable = true
            view.isScrollEnabled = false
            view.dataDetectorTypes = []
            view.backgroundColor = .clear
            view.textContainerInset = shape.inset
            view.adjustsFontForContentSizeCategory = false
            view.linkTextAttributes = [.foregroundColor: BookTheme.tint]
            view.delegate = self
            view.tintColor = tintColor
            scroll.addSubview(view)
            pages.append(view)
        }
        let screens = Int((Double(pages.count) / Double(columns)).rounded(.up))
        scroll.contentSize = CGSize(width: CGFloat(max(1, screens)) * bounds.width, height: bounds.height)
        turn(toPage: page(containing: location), animated: false, moved: false)
        if let pending {
            self.pending = nil
            show(location: pending.location, length: pending.length)
        }
    }

    /// Brings a place into view; a length selects it, for search results.
    func show(location: Int, length: Int) {
        guard !pages.isEmpty, let storage else { pending = (location, length); return }
        anchor = location
        let index = page(containing: location)
        turn(toPage: index, animated: false, moved: false)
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

    /// `moved` is a turn by the reader, which moves the place; a relayout or jump only shows it.
    private func turn(toPage index: Int, animated: Bool, moved: Bool) {
        let screen = max(0, index) / columns
        scroll.setContentOffset(CGPoint(x: CGFloat(screen) * bounds.width, y: 0), animated: animated)
        if !animated { report(moved: moved) }
    }

    private func report(moved: Bool) {
        let page = currentPage, count = pages.count
        let location = currentLocation
        if moved, let location { anchor = location }
        let reported = key
        DispatchQueue.main.async { [weak self] in
            // A report from text that has since been replaced says nothing about the new text.
            guard let self, self.key == reported else { return }
            self.onPage(page + 1, max(1, count))
            if moved, let location { self.onScroll(location) }
        }
    }

    // MARK: Turning

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        // A tap that clears a selection or opens a link does not turn the page.
        if Date().timeIntervalSince(cleared) < 0.35 || pages.contains(where: { $0.selectedRange.length > 0 }) { return }
        let inScroll = gesture.location(in: scroll)
        if let page = pages.first(where: { $0.frame.contains(inScroll) }), BookTextHits.isLink(at: gesture.location(in: page), in: page) { return }
        // Taking the keyboard here lets the arrow keys and space turn pages.
        _ = becomeFirstResponder()
        let point = gesture.location(in: self)
        let x = point.x / max(1, bounds.width), y = point.y / max(1, bounds.height)
        if tapForward {
            if y < 0.12 { onTap() } else if x < 0.25 { step(-1) } else { step(1) }
        } else {
            if x < 0.3 { step(-1) } else if x > 0.7 { step(1) } else { onTap() }
        }
    }

    @objc private func swiped(_ gesture: UISwipeGestureRecognizer) {
        step(gesture.direction == .left ? 1 : -1)
    }

    private func step(_ direction: Int) {
        let next = currentPage + direction * columns
        if next < 0 { onPastEnd(-1); return }
        if next >= pages.count { onPastEnd(1); return }
        onReading()
        switch turnStyle {
        case "curl":
            UIView.transition(with: self, duration: 0.45, options: direction > 0 ? .transitionCurlUp : .transitionCurlDown,
                              animations: { self.turn(toPage: next, animated: false, moved: true) })
        case "none":
            turn(toPage: next, animated: false, moved: true)
        default:
            turn(toPage: next, animated: true, moved: true)
        }
    }

    override var canBecomeFirstResponder: Bool { true }

    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [], action: #selector(nextPage)),
         UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(previousPage)),
         UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(nextPage)),
         UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(previousPage)),
         UIKeyCommand(input: UIKeyCommand.inputPageDown, modifierFlags: [], action: #selector(nextPage)),
         UIKeyCommand(input: UIKeyCommand.inputPageUp, modifierFlags: [], action: #selector(previousPage)),
         UIKeyCommand(input: " ", modifierFlags: [], action: #selector(nextPage)),
         UIKeyCommand(input: " ", modifierFlags: .shift, action: #selector(previousPage))]
    }
    @objc private func nextPage() { step(1) }
    @objc private func previousPage() { step(-1) }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // MARK: Text and scrolling

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        BookMarkMenu.menu(for: range, suggested: suggestedActions, hasMark: hasMark, onMark: onMark)
    }

    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
        guard let link = BookTextHits.link(textItem) else { return defaultAction }
        return UIAction { [weak self] _ in self?.onLink(link) }
    }

    func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
        BookTextHits.link(textItem) == nil ? UITextItem.MenuConfiguration(menu: defaultMenu) : nil
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        if selectionLength > 0 && textView.selectedRange.length == 0 { cleared = Date() }
        selectionLength = textView.selectedRange.length
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === scroll else { return }
        pastEnd = nil
        onReading()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView === scroll else { return }
        if let direction = pastEnd {
            pastEnd = nil
            onPastEnd(direction)
        } else {
            report(moved: true)
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        if scrollView === scroll { report(moved: true) }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard scrollView === scroll else { return }
        // Pulling past the first or last page goes on to the chapter before or after, once the
        // bounce has settled: changing the text mid-bounce let the bounce choose the page.
        let pull: CGFloat = 70
        var direction: Int? = nil
        if scroll.contentOffset.x < -pull { direction = -1 }
        else if scroll.contentOffset.x > scroll.contentSize.width - bounds.width + pull { direction = 1 }
        if let direction {
            if decelerate { pastEnd = direction } else { onPastEnd(direction) }
        } else if !decelerate {
            report(moved: true)
        }
    }
}
