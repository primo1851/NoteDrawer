import SwiftUI
import UIKit

/// What happens on the companion pad (E20).
enum PadEvent {
    case down(PadButton)
    case up(PadButton, inside: Bool)
    case dial(Int)
    case dialEnded
    case dialCentre
}

/// The pad's buttons and dial, in UIKit: each button and the dial is its own control, so a
/// finger held on the pad and the Pencil on the page are separate touches. Nothing here draws
/// on the page or counts as a palm.
struct CompanionPadControls: UIViewRepresentable {
    var set: PadSet
    var held: PadHold?
    var tint: UIColor
    var onEvent: (PadEvent) -> Void

    func makeUIView(context: Context) -> CompanionPadStack {
        let view = CompanionPadStack()
        view.onEvent = onEvent
        return view
    }

    func updateUIView(_ view: CompanionPadStack, context: Context) {
        view.onEvent = onEvent
        view.configure(set: set, held: held, tint: tint)
    }
}

final class CompanionPadStack: UIView {
    static let buttonSide: CGFloat = 52
    static let dialSide: CGFloat = 64
    static let spacing: CGFloat = 6

    var onEvent: (PadEvent) -> Void = { _ in }
    private var buttons: [PadButtonControl] = []
    private let dial = PadDialControl()
    private var shownButtons: [PadButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        for index in 0..<PadSet.slots {
            let control = PadButtonControl()
            control.tag = index
            control.addTarget(self, action: #selector(down(_:)), for: .touchDown)
            control.addTarget(self, action: #selector(upInside(_:)), for: .touchUpInside)
            control.addTarget(self, action: #selector(upOutside(_:)), for: [.touchUpOutside, .touchCancel])
            addSubview(control)
            buttons.append(control)
        }
        dial.onSteps = { [weak self] steps in self?.onEvent(.dial(steps)) }
        dial.onEnded = { [weak self] in self?.onEvent(.dialEnded) }
        dial.onCentre = { [weak self] in self?.onEvent(.dialCentre) }
        addSubview(dial)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize {
        let count = CGFloat(PadSet.slots)
        let height = count * Self.buttonSide + count * Self.spacing + Self.dialSide
        return CGSize(width: Self.dialSide, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        var y: CGFloat = 0
        let x = (bounds.width - Self.buttonSide) / 2
        for control in buttons {
            control.frame = CGRect(x: x, y: y, width: Self.buttonSide, height: Self.buttonSide)
            y += Self.buttonSide + Self.spacing
        }
        dial.frame = CGRect(x: (bounds.width - Self.dialSide) / 2, y: y, width: Self.dialSide, height: Self.dialSide)
    }

    func configure(set: PadSet, held: PadHold?, tint: UIColor) {
        shownButtons = set.buttons
        for (index, control) in buttons.enumerated() {
            let button = set.buttons.indices.contains(index) ? set.buttons[index] : .empty
            var pressed = false
            if case .hold(let hold) = button, hold == held { pressed = true }
            control.show(button, pressed: pressed, tint: tint)
        }
        dial.show(set.dial, tint: tint)
    }

    private func button(_ sender: UIControl) -> PadButton {
        shownButtons.indices.contains(sender.tag) ? shownButtons[sender.tag] : .empty
    }

    @objc private func down(_ sender: UIControl) {
        let pressed = button(sender)
        guard pressed != .empty else { return }
        onEvent(.down(pressed))
    }

    @objc private func upInside(_ sender: UIControl) {
        let pressed = button(sender)
        guard pressed != .empty else { return }
        onEvent(.up(pressed, inside: true))
    }

    @objc private func upOutside(_ sender: UIControl) {
        let pressed = button(sender)
        guard pressed != .empty else { return }
        onEvent(.up(pressed, inside: false))
    }
}

/// One square pad button: a symbol, a pressed look while held, a light tap when pressed.
final class PadButtonControl: UIControl {
    private let icon = UIImageView()
    private let feedback = UIImpactFeedbackGenerator(style: .light)
    private var tintColour = UIColor.label
    private var pressedLook = false
    private var isEmptySlot = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        icon.frame = bounds
    }

    func show(_ button: PadButton, pressed: Bool, tint: UIColor) {
        tintColour = tint
        pressedLook = pressed
        isEmptySlot = button == .empty
        let configuration = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        icon.image = UIImage(systemName: button.symbol, withConfiguration: configuration)
        accessibilityLabel = button.title
        accessibilityIdentifier = "Pad " + button.title
        accessibilityHint = button.isHold ? "Hold, and the Pencil does this until you let go." : nil
        isEnabled = !isEmptySlot
        refresh()
    }

    override var isHighlighted: Bool { didSet { refresh() } }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        feedback.impactOccurred()
        return super.beginTracking(touch, with: event)
    }

    private func refresh() {
        let active = pressedLook || isHighlighted
        backgroundColor = active ? tintColour.withAlphaComponent(0.22) : UIColor.secondarySystemFill
        icon.tintColor = isEmptySlot ? .tertiaryLabel : (active ? tintColour : .label)
        layer.borderWidth = active ? 1.5 : 0
        layer.borderColor = tintColour.cgColor
    }
}

/// The dial: a ring turned with one finger, a soft detent felt at each step; a tap on its
/// centre changes what it steps.
final class PadDialControl: UIControl {
    var onSteps: (Int) -> Void = { _ in }
    var onEnded: () -> Void = {}
    var onCentre: () -> Void = {}
    private var stepper = DialStepper()
    private var lastAngle: Double?
    private var travelled: CGFloat = 0
    private var start: CGPoint = .zero
    private let ring = CAShapeLayer()
    private let notch = CAShapeLayer()
    private let icon = UIImageView()
    private let detent = UISelectionFeedbackGenerator()
    private var rotation: Double = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        ring.fillColor = UIColor.secondarySystemFill.cgColor
        ring.lineWidth = 2
        layer.addSublayer(ring)
        notch.lineWidth = 4
        notch.lineCap = .round
        layer.addSublayer(notch)
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityIdentifier = "Pad dial"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2)).cgPath
        icon.frame = bounds.insetBy(dx: bounds.width * 0.3, dy: bounds.height * 0.3)
        drawNotch()
    }

    func show(_ dial: PadDial, tint: UIColor) {
        ring.strokeColor = tint.withAlphaComponent(0.6).cgColor
        notch.strokeColor = tint.cgColor
        icon.tintColor = .label
        icon.image = UIImage(systemName: dial.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        accessibilityLabel = "Dial: " + dial.rawValue
        accessibilityHint = "Turn to change. Tap the middle to choose what it changes."
    }

    private func drawNotch() {
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = bounds.width / 2 - 8
        let angle: Double = rotation * Double.pi / 180 - Double.pi / 2
        let cosine: Double = cos(angle)
        let sine: Double = sin(angle)
        let dx = CGFloat(cosine)
        let dy = CGFloat(sine)
        let outer = CGPoint(x: centre.x + dx * radius, y: centre.y + dy * radius)
        let inner = CGPoint(x: centre.x + dx * (radius - 7), y: centre.y + dy * (radius - 7))
        let path = UIBezierPath()
        path.move(to: inner)
        path.addLine(to: outer)
        notch.path = path.cgPath
    }

    private func angle(of touch: UITouch) -> Double {
        let point = touch.location(in: self)
        return atan2(Double(point.y - bounds.midY), Double(point.x - bounds.midX)) * 180 / .pi
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        lastAngle = angle(of: touch)
        travelled = 0
        start = touch.location(in: self)
        stepper.reset()
        detent.prepare()
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let point = touch.location(in: self)
        travelled = max(travelled, hypot(point.x - start.x, point.y - start.y))
        let now = angle(of: touch)
        if let last = lastAngle {
            let steps = stepper.steps(turning: now - last)
            if steps != 0 {
                rotation += Double(steps) * PadDial.degreesPerStep
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                drawNotch()
                CATransaction.commit()
                detent.selectionChanged()
                onSteps(steps)
            }
        }
        lastAngle = now
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        lastAngle = nil
        if travelled < 6 { onCentre() } else { onEnded() }
    }

    override func cancelTracking(with event: UIEvent?) {
        lastAngle = nil
        onEnded()
    }

    override func accessibilityIncrement() { onSteps(1); onEnded() }
    override func accessibilityDecrement() { onSteps(-1); onEnded() }
}
