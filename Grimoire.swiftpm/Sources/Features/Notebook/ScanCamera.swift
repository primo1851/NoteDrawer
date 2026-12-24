import SwiftUI
import VisionKit

/// The system's document scanner. It finds the page's edges, straightens it, takes several pages in a
/// row and lets the corners be fixed by hand.
struct ScanCamera: UIViewControllerRepresentable {
    /// Called once, with nil when the scan was canceled.
    let finish: (Result<VNDocumentCameraScan?, Error>) -> Void

    /// False in the simulator, which has no camera.
    @MainActor static var available: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let finish: (Result<VNDocumentCameraScan?, Error>) -> Void
        init(finish: @escaping (Result<VNDocumentCameraScan?, Error>) -> Void) { self.finish = finish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            finish(.success(scan))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            finish(.success(nil))
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            finish(.failure(error))
        }
    }
}
