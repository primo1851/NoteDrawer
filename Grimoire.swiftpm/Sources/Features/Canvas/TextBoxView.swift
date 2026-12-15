import UIKit

/// Turns a text box's Markdown-style text into styled text, for the page, exports and the
/// editor (E2). On the page the markers are hidden; while editing they stay, dimmed, so the
/// text being edited is exactly what is stored.
enum TextBoxRenderer {
    static let ink = UIColor(red: 0.11, green: 0.10, blue: 0.13, alpha: 1)

    static func color(_ style: TextBoxStyle) -> UIColor {
        guard let c = style.rgba, c.count == 4 else { return ink }
        return UIColor(red: c[0], green: c[1], blue: c[2], alpha: c[3])
    }

    static func font(_ face: TextBoxStyle.Face?, size: CGFloat, bold: Bool, italic: Bool) -> UIFont {
        if face == .hand {
            let name = bold ? "Noteworthy-Bold" : "Noteworthy-Light"
            return UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        }
        var descriptor = UIFont.systemFont(ofSize: size).fontDescriptor
        switch face ?? .serif {
        case .serif: descriptor = descriptor.withDesign(.serif) ?? descriptor
        case .mono: descriptor = descriptor.withDesign(.monospaced) ?? descriptor
        case .sans, .hand: break
        }
        var traits = descriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        descriptor = descriptor.withSymbolicTraits(traits) ?? descriptor
        return UIFont(descriptor: descriptor, size: size)
    }

    static func headingScale(_ level: Int) -> CGFloat { [1.0, 1.6, 1.3, 1.12][max(0, min(3, level))] }

    static func attributed(_ text: String, style: TextBoxStyle, editing: Bool) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let body = CGFloat(style.size)
        let color = color(style)
        let dim = color.withAlphaComponent(0.35)
        let lines = TextBoxMarkup.parse(text)
        for (index, line) in lines.enumerated() {
            var level = 0
            if case let .heading(h) = line.kind { level = h }
            let size = body * headingScale(level)
            let paragraph = NSMutableParagraphStyle()
            switch style.alignment ?? .left {
            case .left: paragraph.alignment = .natural
            case .center: paragraph.alignment = .center
            case .right: paragraph.alignment = .right
            }
            paragraph.lineSpacing = size * 0.18
            paragraph.paragraphSpacingBefore = level > 0 && index > 0 ? size * 0.45 : 0
            paragraph.paragraphSpacing = level > 0 ? size * 0.2 : 0
            let listItem: Bool = { switch line.kind { case .bullet, .numbered: return true; default: return false } }()
            if listItem {
                let step = body * 1.4
                let lead = step * CGFloat(line.indent)
                paragraph.firstLineHeadIndent = lead
                paragraph.headIndent = lead + step
                paragraph.tabStops = [NSTextTab(textAlignment: .natural, location: lead + step)]
                paragraph.defaultTabInterval = step
            }
            let base: [NSAttributedString.Key: Any] = [.font: font(style.face, size: size, bold: level > 0, italic: false),
                                                      .foregroundColor: color, .paragraphStyle: paragraph]
            if editing {
                if !line.prefix.isEmpty {
                    var attributes = base; attributes[.foregroundColor] = dim
                    result.append(NSAttributedString(string: line.prefix, attributes: attributes))
                }
            } else {
                switch line.kind {
                case .bullet: result.append(NSAttributedString(string: "•\t", attributes: base))
                case let .numbered(n): result.append(NSAttributedString(string: "\(n).\t", attributes: base))
                default: break
                }
            }
            for run in line.runs where editing || !run.marker {
                var attributes = base
                attributes[.font] = font(style.face, size: size, bold: run.bold || level > 0, italic: run.italic)
                if run.marker { attributes[.foregroundColor] = dim }
                result.append(NSAttributedString(string: run.text, attributes: attributes))
            }
            if index < lines.count - 1 { result.append(NSAttributedString(string: "\n", attributes: base)) }
        }
        return result
    }

    /// Draws a text box in page points; a layer without a box keeps the original centred label.
    static func draw(_ text: String, style: TextBoxStyle?, in context: CGContext, bounds: CGRect) {
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        guard let style else {
            let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center
            let label = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 24),
                                                                     .foregroundColor: UIColor.black, .paragraphStyle: paragraph])
            let height = label.boundingRect(with: bounds.size, options: .usesLineFragmentOrigin, context: nil).height
            label.draw(with: CGRect(x: 0, y: bounds.midY - height / 2, width: bounds.width, height: height),
                       options: .usesLineFragmentOrigin, context: nil)
            return
        }
        attributed(text, style: style, editing: false)
            .draw(with: CGRect(x: style.x, y: style.y, width: style.width, height: 100_000),
                  options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }

    /// Which line of the stored text, counted from 0, is at `y` page points below the box's
    /// top, with lines wrapped as on the page (E10). Nil below the text.
    static func line(at y: CGFloat, in text: String, style: TextBoxStyle) -> Int? {
        let shown = attributed(text, style: style, editing: false)
        guard y >= 0, shown.length > 0 else { return nil }
        let storage = NSTextStorage(attributedString: shown)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: style.width, height: 100_000))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        guard y <= layout.usedRect(for: container).maxY else { return nil }
        let glyph = layout.glyphIndex(for: CGPoint(x: 1, y: y), in: container)
        let character = layout.characterIndexForGlyph(at: glyph)
        // One stored line is one paragraph of the shown text.
        let before = (shown.string as NSString).substring(to: min(character, shown.length))
        return before.reduce(0) { $1 == "\n" ? $0 + 1 : $0 }
    }

    /// The box's height for its text, in page points.
    static func height(_ text: String, style: TextBoxStyle) -> CGFloat {
        ceil(attributed(text, style: style, editing: false)
            .boundingRect(with: CGSize(width: style.width, height: 100_000),
                          options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
    }
}

/// A text layer on the live page.
final class TextBoxView: UIView {
    var text = "" { didSet { if text != oldValue { setNeedsDisplay() } } }
    var style: TextBoxStyle? { didSet { if style != oldValue { setNeedsDisplay() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        TextBoxRenderer.draw(text, style: style, in: context, bounds: bounds)
        accessibilityLabel = text
    }
}
