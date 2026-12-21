import SwiftUI
import UIKit

extension View {
    func readerSheet(_ chrome: ReaderChrome) -> some View {
        self.presentationBackground(chrome.background)
            .foregroundStyle(chrome.text)
            .tint(chrome.text)
            .preferredColorScheme(chrome.scheme)
    }
}

/// A note shown over the text, from a note number in the book (E13).
struct BookNotePopup: Identifiable {
    let id = UUID()
    let position: BookPosition
    let text: String
}

/// A picture from the book, opened full screen.
struct BookPicture: Identifiable {
    let id = UUID()
    let name: String
}

/// Pictures read once and kept while the book is open, so laying out the chapters either side
/// does not read them from disk again.
final class BookImageCache {
    private let cache = NSCache<NSString, UIImage>()
    private var warning: NSObjectProtocol?

    /// Capped by decoded bytes as well as count (KAN-75), and emptied on a memory warning.
    init() {
        cache.countLimit = 60
        cache.totalCostLimit = ImageCacheBudget.bytes(physicalMemory: ProcessInfo.processInfo.physicalMemory)
        warning = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                         object: nil, queue: .main) { [weak cache] _ in
            cache?.removeAllObjects()
        }
    }

    deinit { if let warning { NotificationCenter.default.removeObserver(warning) } }

    func image(_ name: String, url: () -> URL?) -> UIImage? {
        if let known = cache.object(forKey: name as NSString) { return known }
        guard let file = url(), let image = UIImage(contentsOfFile: file.path) else { return nil }
        let cost = ImageCacheBudget.cost(width: image.size.width, height: image.size.height, scale: image.scale)
        cache.setObject(image, forKey: name as NSString, cost: cost)
        return image
    }
}

/// A picture on black, to pinch or double-tap to zoom (E13).
struct BookPictureViewer: View {
    let chrome: ReaderChrome
    let image: UIImage?
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            chrome.background.ignoresSafeArea()
            if let image {
                BookZoomImage(image: image).ignoresSafeArea()
                    .accessibilityLabel("Picture from the book")
                    .accessibilityHint("Pinch or double-tap to zoom.")
            } else {
                Text("This picture could not be opened.")
                    .foregroundStyle(chrome.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .manuscriptText(.headline)
                    .foregroundStyle(chrome.text)
                    .frame(width: 44, height: 44)
                    .background(chrome.background, in: Circle())
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .accessibilityLabel("Close picture")
            .keyboardShortcut(.cancelAction)
        }
    }
}

struct BookZoomImage: UIViewRepresentable {
    let image: UIImage
    func makeUIView(context: Context) -> BookZoomView { BookZoomView(image: image) }
    func updateUIView(_ view: BookZoomView, context: Context) {}
}

final class BookZoomView: UIScrollView, UIScrollViewDelegate {
    private let imageView: UIImageView
    private var laidOut = CGSize.zero

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 6
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        backgroundColor = .black
        contentInsetAdjustmentBehavior = .never
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1 {
            setZoomScale(1, animated: true)
        } else {
            let p = gesture.location(in: imageView)
            let width = bounds.width / 3, height = bounds.height / 3
            zoom(to: CGRect(x: p.x - width / 2, y: p.y - height / 2, width: width, height: height), animated: true)
        }
    }
}

// MARK: - Highlight notes and sharing exports

/// A file written for sharing, such as a highlights export.
struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// The system share sheet for a file: Files, Mail, Obsidian and other apps.
struct ShareFileSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Writes the reader's note on a highlighted passage, in Markdown.
struct BookNoteEditor: View {
    let chrome: ReaderChrome
    @Environment(\.dismiss) private var dismiss
    let excerpt: String
    @State var note: String
    /// The highlight's themes (KAN-114), comma separated while editing.
    @State var themes: String
    let save: (String, [String]?) -> Void
    @FocusState private var focused: Bool

    init(chrome: ReaderChrome, excerpt: String, note: String, themes: [String]? = nil, save: @escaping (String, [String]?) -> Void) {
        self.chrome = chrome
        self.excerpt = excerpt
        _note = State(initialValue: note)
        _themes = State(initialValue: (themes ?? []).joined(separator: ", "))
        self.save = save
    }

    private var themeList: [String]? {
        let list = Themes.unique(KnowledgeGraph.tags(themes))
        return list.isEmpty ? nil : list
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Passage") {
                    Text(excerpt).foregroundStyle(chrome.secondary).lineLimit(8)
                }
                .listRowBackground(chrome.background)
                Section {
                    TextEditor(text: $note)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 180)
                        .focused($focused)
                        .accessibilityLabel("Note")
                } header: {
                    Text("Note")
                } footer: {
                    Text("Notes go with the highlight into every export. Markdown is kept as written.")
                }
                .listRowBackground(chrome.background)
                Section {
                    TextField("Moon, herbalism", text: $themes)
                        .textInputAutocapitalization(.never)
                        .accessibilityLabel("Themes")
                } header: {
                    Text("Themes")
                } footer: {
                    Text("Separate themes with commas. Search and the Library's theme graph use them.")
                }
                .listRowBackground(chrome.background)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(note, themeList); dismiss() } }
            }
            .onAppear { focused = true }
        }
        .readerSheet(chrome)
    }
}


struct UnanchoredMarksSection: View {
    let chrome: ReaderChrome
    let orphans: [BookAnnotation]
    let removeOrphans: (Set<UUID>) -> Void
    var attachSuggested: (BookAnnotation) -> Void = { _ in }
    var reattach: (BookAnnotation) -> Void = { _ in }

    var body: some View {
        Section {
            ForEach(orphans) { mark in
                VStack(alignment: .leading, spacing: 6) {
                    Text(mark.excerpt).lineLimit(4).foregroundStyle(chrome.secondary)
                    if let text = mark.note, !text.isEmpty { Text(text).manuscriptText(.callout).lineLimit(3) }
                    if let reason = mark.unanchored {
                        Label(reason.explanation, systemImage: "info.circle").manuscriptText(.caption).foregroundStyle(chrome.secondary)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack { actions(mark) }
                        VStack(alignment: .leading) { actions(mark) }
                    }
                    .manuscriptText(.caption).buttonStyle(.bordered)
                }
                .accessibilityElement(children: .contain)
            }
            .onDelete { offsets in removeOrphans(Set(offsets.map { orphans[$0].id })) }
        } header: {
            Text("Unanchored · \(orphans.count)")
        } footer: {
            Text("The book's text changed and these passages could not be attached with confidence. They are kept here rather than attached to similar words elsewhere. Attach here uses the closest match; Reattach lets you select the passage.")
        }
    }

    @ViewBuilder private func actions(_ mark: BookAnnotation) -> some View {
        if mark.suggestedStart != nil {
            Button("Attach here", systemImage: "link") { attachSuggested(mark) }
        }
        Button("Reattach…", systemImage: "link.badge.plus") { reattach(mark) }
        Button("Copy text", systemImage: "doc.on.doc") { UIPasteboard.general.string = mark.excerpt }
        Button("Remove", systemImage: "trash", role: .destructive) { removeOrphans([mark.id]) }
    }
}

