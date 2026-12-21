import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// The noninteractive reference view is the exact coordinate space of the canvas overlay.
// UIKit conversion avoids safe-area, split-screen, scroll and canvas zoom offsets.
final class PencilMenuCoordinates {
    weak var view:UIView?
    @MainActor func local(_ windowPoint:CGPoint?)->CGPoint? {
        guard let windowPoint,let view,let window=view.window else{return nil}
        return view.convert(windowPoint,from:window)
    }
}
struct PencilMenuReference:UIViewRepresentable {
    let coordinates:PencilMenuCoordinates
    func makeUIView(context:Context)->UIView {let view=UIView();view.isUserInteractionEnabled=false;view.backgroundColor = .clear;coordinates.view=view;return view}
    func updateUIView(_ uiView:UIView,context:Context){coordinates.view=uiView}
}
struct WorkspaceFloatingPanel<Content: View>: View {
    let size: CGSize
    let opacity: Double
    let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
        content
            .frame(width: size.width, height: size.height)
            .background(ReleaseAppearance.panel.opacity(opacity))
            .clipShape(shape)
            .contentShape(Rectangle())
            .overlay(shape.strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
            .shadow(color: ReleaseAppearance.ink.opacity(0.15), radius: 12, y: 5)
    }
}

struct BackupExportPicker:UIViewControllerRepresentable {
    let url:URL
    var onSaved:()->Void = {}
    let onFinished:()->Void
    final class Coordinator:NSObject,UIDocumentPickerDelegate {
        let onSaved:()->Void
        let onFinished:()->Void
        init(_ onSaved:@escaping ()->Void, _ onFinished:@escaping ()->Void){self.onSaved=onSaved;self.onFinished=onFinished}
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController){onFinished()}
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]){onSaved();onFinished()}
    }
    func makeCoordinator()->Coordinator{Coordinator(onSaved, onFinished)}
    func makeUIViewController(context:Context)->UIDocumentPickerViewController{let picker=UIDocumentPickerViewController(forExporting:[url],asCopy:true);picker.delegate=context.coordinator;return picker}
    func updateUIViewController(_ uiViewController:UIDocumentPickerViewController,context:Context){}
}


/// Shown once, over the corner of the page, until dismissed (GRI-1202). Non-modal: the page
/// and toolbar stay usable, and nothing here starts a tour or asks for anything.
struct WelcomeCard: View {
    let dismiss: () -> Void
    var onTour: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Welcome to Grimoire").manuscriptText(.title2).fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
            tip("Apple Pencil writes and draws. Your finger never leaves ink.", "applepencil")
            tip("Pinch to zoom. Double-tap with a finger to fit the page.", "hand.tap")
            tip("Tap the page counter for pages, outline and paper. Notebooks live in the Library.", "book")
            tip("Settings › About shows the version and how to report a problem.", "info.circle")
            HStack {
                Button { dismiss(); onTour() } label: {
                    Label("Take the tour", systemImage: "signpost.right").frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                Spacer()
                // The height goes on the label, so the whole 44 points can be tapped.
                Button(action: dismiss) { Text("Got it").frame(minWidth: 60, minHeight: 44).contentShape(Rectangle()) }
                    .grimoirePrimaryButton()
            }
        }
        .manuscriptText(.subheadline)
        .padding(ReleaseAppearance.Spacing.inset)
        .frame(maxWidth: 420, alignment: .leading)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border))
        .shadow(color: ReleaseAppearance.ink.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Welcome to Grimoire")
    }

    func tip(_ text: String, _ symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(ReleaseAppearance.accent).frame(width: 22)
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

