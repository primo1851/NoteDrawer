import Combine
import SwiftUI
import UIKit

/// Full brightness and no auto-lock while paper lies on the screen, then both as they were.
@MainActor final class LightboxLamp {
    private var before: (screen: UIScreen, brightness: CGFloat, staysOn: Bool)?

    func turnOn(in scene: UIWindowScene) {
        guard before == nil else { return }
        before = (scene.screen, scene.screen.brightness, UIApplication.shared.isIdleTimerDisabled)
        scene.screen.brightness = 1
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func turnOff() {
        guard let before else { return }
        before.screen.brightness = before.brightness
        UIApplication.shared.isIdleTimerDisabled = before.staysOn
        self.before = nil
    }
}

/// The paper mode on the screen, and what it asks of iPadOS meanwhile: brightness, no auto-lock and
/// no turning. It is a view controller because only the one on the screen can ask not to turn.
@MainActor final class LightboxPaperController: UIHostingController<LightboxPaper> {
    typealias Closed = (_ sheet: Int, _ heldStill: Bool) -> Void

    private let closed: Closed
    private let lamp = LightboxLamp()
    private var watching: [AnyCancellable] = []

    /// `closed` is told which sheet was showing, and whether iPadOS kept the screen from turning.
    init(settings: LightboxSettings, sheet: Int, pointsPerMillimetre: Double, closed: @escaping Closed) {
        self.closed = closed
        func paper(_ close: @escaping (Int) -> Void) -> LightboxPaper {
            LightboxPaper(settings: settings, sheet: sheet, pointsPerMillimetre: pointsPerMillimetre, close: close)
        }
        super.init(rootView: paper { _ in })
        rootView = paper { [weak self] in self?.close(from: $0) }
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("The paper mode has no storyboard") }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    override var prefersInterfaceOrientationLocked: Bool { true }
    #endif

    /// iPadOS may refuse, for one when the window doesn't fill the screen.
    private var heldStill: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return view.window?.windowScene?.effectiveGeometry.isInterfaceOrientationLocked ?? false }
        #endif
        return false
    }

    /// Closes the sheet from here, not through the setup, which is off the screen meanwhile. Holding
    /// the corner again tries again.
    private func close(from sheet: Int) {
        guard !isBeingDismissed else { return }
        closed(sheet, heldStill)
        dismiss(animated: true)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let scene = view.window?.windowScene else { return }
        if scene.activationState == .foregroundActive { lamp.turnOn(in: scene) }
        // Control Center and the app switcher get the usual brightness back too.
        let center = NotificationCenter.default
        watching = [
            center.publisher(for: UIScene.willDeactivateNotification, object: scene).sink { [weak self] _ in self?.lamp.turnOff() },
            center.publisher(for: UIScene.didActivateNotification, object: scene).sink { [weak self] _ in self?.lamp.turnOn(in: scene) },
        ]
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        watching = []
        lamp.turnOff()
    }
}

/// Opens the paper mode over a window's Lightbox. Each call is a request of its own: when iPadOS
/// refuses one, as it does while a menu is still closing, the next one works.
@MainActor final class LightboxStage: ObservableObject {
    fileprivate weak var host: UIViewController?
    private weak var paper: LightboxPaperController?

    func open(_ settings: LightboxSettings, sheet: Int, pointsPerMillimetre: Double, closed: @escaping LightboxPaperController.Closed) {
        guard let host, host.presentedViewController == nil else { return }
        let paper = LightboxPaperController(settings: settings, sheet: sheet, pointsPerMillimetre: pointsPerMillimetre, closed: closed)
        self.paper = paper
        host.present(paper, animated: true)
    }

    /// Takes the sheet away at once, if there is one, and then does `next`. False when there is none.
    @discardableResult func clear(then next: @escaping () -> Void = {}) -> Bool {
        guard let paper, paper.presentingViewController != nil else { return false }
        if !paper.isBeingDismissed { paper.dismiss(animated: false, completion: next) }
        return true
    }
}

/// The setup's own place among the view controllers, for `LightboxStage` to present from.
struct LightboxStageView: UIViewControllerRepresentable {
    let stage: LightboxStage

    func makeCoordinator() -> LightboxStage { stage }

    func makeUIViewController(context: Context) -> UIViewController {
        let host = UIViewController()
        stage.host = host
        return host
    }

    func updateUIViewController(_ host: UIViewController, context: Context) {}

    /// The setup can go away under the sheet.
    static func dismantleUIViewController(_ host: UIViewController, coordinator stage: LightboxStage) {
        stage.clear()
    }
}
