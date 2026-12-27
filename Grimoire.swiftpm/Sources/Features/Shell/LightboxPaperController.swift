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
    /// Told as the sheet closes, with whether iPadOS kept the screen from turning.
    private let closed: (_ heldStill: Bool) -> Void
    private let lamp = LightboxLamp()
    private var watching: [AnyCancellable] = []

    init(rootView: LightboxPaper, closed: @escaping (_ heldStill: Bool) -> Void) {
        self.closed = closed
        super.init(rootView: rootView)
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
        closed(heldStill)
        watching = []
        lamp.turnOff()
    }
}

/// Shows the paper mode over the setup while `isPresented` is true, as a full-screen cover would.
struct LightboxPaperPresenter: UIViewControllerRepresentable {
    let isPresented: Bool
    let paper: () -> LightboxPaper
    let closed: (_ heldStill: Bool) -> Void

    @MainActor final class Coordinator {
        weak var shown: LightboxPaperController?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        // One that was dismissed doesn't count, even if something still holds on to it.
        let shown = context.coordinator.shown.flatMap { $0.presentingViewController == nil ? nil : $0 }
        if isPresented, shown == nil {
            let controller = LightboxPaperController(rootView: paper(), closed: closed)
            context.coordinator.shown = controller
            host.present(controller, animated: true)
        } else if !isPresented, let shown, !shown.isBeingDismissed {
            shown.dismiss(animated: true)
        }
    }

    /// The setup can go away under the sheet, for one when a widget opens another place.
    static func dismantleUIViewController(_ host: UIViewController, coordinator: Coordinator) {
        coordinator.shown?.dismiss(animated: false)
    }
}
