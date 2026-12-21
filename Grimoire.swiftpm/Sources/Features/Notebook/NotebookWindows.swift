import SwiftUI
import UniformTypeIdentifiers

/// Which window edits which notebook (E3, GRI-1104). Each window has its own WorkspaceModel;
/// a notebook is edited by one of them at a time, so their saves never compete. Another
/// window showing the same notebook follows every change and can take over with Edit here.
@MainActor final class NotebookOwnership {
    static let shared = NotebookOwnership()
    private final class Weak { weak var model: WorkspaceModel?; init(_ m: WorkspaceModel) { model = m } }
    private var owners: [UUID: Weak] = [:]
    private var windows: [Weak] = []

    func register(_ model: WorkspaceModel) {
        windows.removeAll { $0.model == nil || $0.model === model }
        windows.append(Weak(model))
    }

    /// The window editing `id`, if it is not `model` and still open.
    func owner(of id: UUID, besides model: WorkspaceModel) -> WorkspaceModel? {
        guard let other = owners[id]?.model, other !== model else { return nil }
        return other
    }

    func isEditedElsewhere(_ id: UUID, by model: WorkspaceModel) -> Bool { owner(of: id, besides: model) != nil }

    /// `model` becomes the editor of `id`; the previous editor saves and follows.
    func claim(_ id: UUID, for model: WorkspaceModel) {
        if let other = owner(of: id, besides: model) {
            other.becomeFollower()
        }
        owners[id] = Weak(model)
    }

    func release(_ id: UUID, by model: WorkspaceModel) {
        if owners[id]?.model === model || owners[id]?.model == nil { owners[id] = nil }
    }

    /// Sends the editor's latest notebook to every window following it.
    func publish(_ document: DomainDocument, from model: WorkspaceModel) {
        guard owners[document.id]?.model === model else { return }
        windows.removeAll { $0.model == nil }
        for window in windows { if let other = window.model, other !== model { other.follow(document) } }
    }
}

/// Things that can be dragged between windows: a page, or layers as a clip.
enum NotebookDrag {
    static let pageType = "com.primo.grimoire.page"
    static let clipType = PageClip.pasteboardType
    static let pageUTType = UTType(exportedAs: pageType, conformingTo: .data)
    static let clipUTType = UTType(exportedAs: clipType, conformingTo: .data)
    static let maxPageBytes = 60_000_000

    static func provider(page: DomainPage) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = page.name
        provider.registerDataRepresentation(forTypeIdentifier: pageType, visibility: .ownProcess) { done in
            done(try? JSONEncoder().encode(page), nil)
            return nil
        }
        return provider
    }

    static func provider(clip: PageClip, name: String, preview: Data?) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        provider.registerDataRepresentation(forTypeIdentifier: clipType, visibility: .ownProcess) { done in
            done(try? clip.encoded(), nil)
            return nil
        }
        if let preview {
            provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { done in
                done(preview, nil)
                return nil
            }
        }
        return provider
    }

    /// What arrived in a drop, read on the main actor.
    enum Payload { case page(DomainPage), clip(PageClip), image(Data), text(String), quote(BookQuoteDrag) }

    static func load(_ providers: [NSItemProvider], completion: @escaping @MainActor (Payload) -> Void) -> Bool {
        guard let provider = providers.first else { return false }
        func deliver(_ payload: Payload?) {
            guard let payload else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(payload) } }
        }
        if provider.hasItemConformingToTypeIdentifier(BookQuoteDrag.type) {
            _ = provider.loadDataRepresentation(forTypeIdentifier: BookQuoteDrag.type) { data, _ in
                guard let data else { return }
                deliver((try? JSONDecoder().decode(BookQuoteDrag.self, from: data)).map(Payload.quote))
            }
            return true
        }
        if provider.hasItemConformingToTypeIdentifier(pageType) {
            _ = provider.loadDataRepresentation(forTypeIdentifier: pageType) { data, _ in
                guard let data, data.count <= maxPageBytes else { return }
                deliver((try? JSONDecoder().decode(DomainPage.self, from: data)).map(Payload.page))
            }
            return true
        }
        if provider.hasItemConformingToTypeIdentifier(clipType) {
            _ = provider.loadDataRepresentation(forTypeIdentifier: clipType) { data, _ in
                guard let data else { return }
                deliver((try? PageClip.decode(data)).map(Payload.clip))
            }
            return true
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                deliver(data.map(Payload.image))
            }
            return true
        }
        if provider.canLoadObject(ofClass: NSString.self) {
            _ = provider.loadObject(ofClass: NSString.self) { item, _ in
                deliver((item as? String).map(Payload.text))
            }
            return true
        }
        return false
    }

    static var dropTypes: [UTType] { [BookQuoteDrag.utType, pageUTType, clipUTType, .image, .plainText, .text] }
}

/// The banner on a window that shows a notebook another window is editing.
struct FollowingBanner: View {
    let onEditHere: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.split.2x1")
            Text("Open in another window. Changes there appear here.")
                .manuscriptText(.subheadline)
            Spacer(minLength: 8)
            Button("Edit here", action: onEditHere)
                .grimoirePrimaryButton()
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.panel)
        .foregroundStyle(ReleaseAppearance.ink)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border))
        .padding(.horizontal, ReleaseAppearance.Spacing.panel)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit here", onEditHere)
    }
}
