import SwiftUI

/// What the cover looks like when a notebook opens from the Library.
struct CoverOpening: Equatable {
    let id = UUID()
    let title: String
    let style: String
    let image: UIImage?
    static func == (lhs: CoverOpening, rhs: CoverOpening) -> Bool { lhs.id == rhs.id }
}

/// The closed notebook fills the screen for a moment, then its cover swings open on the
/// spine and the first page lies beneath. Tapping skips it.
struct CoverOpeningView: View {
    let cover: CoverOpening
    let onFinished: () -> Void
    @State private var angle = 0.0
    @State private var shade = 0.0
    @State private var finished = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.18 * (1 - min(1, abs(angle) / 100))).ignoresSafeArea() // content color
                coverFace
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .overlay(Color.black.opacity(shade)) // content color
                    .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
                    .shadow(color: .black.opacity(0.3), radius: 18, x: 8, y: 0)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityHidden(true)
        .allowsHitTesting(!finished)
        .task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            WritingSound.shared.pageTurn()
            withAnimation(.easeIn(duration: 0.75)) {
                angle = -96
                shade = 0.35
            }
            try? await Task.sleep(nanoseconds: 760_000_000)
            finish()
        }
    }

    private var coverFace: some View {
        ZStack {
            if let image = cover.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let jacket = NotebookJacket.designed(cover.style) {
                NotebookJacketView(design: jacket, title: cover.title)
            } else {
                ReleaseGallery.clothColor(cover.style)
                LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.14)], startPoint: .top, endPoint: .bottom)
                // A paper title plate, as on a bound notebook.
                Text(cover.title)
                    .manuscriptText(.display)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(red: 0.20, green: 0.15, blue: 0.22)) // content color
                    .padding(.horizontal, ReleaseAppearance.Spacing.margin).padding(.vertical, ReleaseAppearance.Spacing.section)
                    .background(Color(red: 0.96, green: 0.93, blue: 0.86), in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)) // content color
                    .shadow(color: .black.opacity(0.2), radius: 3, y: 2)
                    .padding(ReleaseAppearance.Spacing.margin)
            }
            // The spine's hinge along the left edge.
            if cover.image != nil || NotebookJacket.designed(cover.style) == nil {
                LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 34)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .clipped()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeOut(duration: 0.15)) { angle = -100 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { onFinished() }
    }
}
