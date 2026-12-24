import SwiftUI
import UIKit

/// A floating reference image beside the page (Procreate-style Reference window):
/// drag the title bar to move it, drag the corner to resize, pinch to zoom,
/// and turn on Pick color to take colors straight from the image.
struct ReferenceWindow: View {
    let image: UIImage
    @Binding var center: CGPoint?
    @Binding var size: CGSize
    var onPick: (UIColor) -> Void
    var onClose: () -> Void

    @GestureState private var moving: CGSize = .zero
    @GestureState private var resizing: CGSize = .zero
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var panning: CGSize = .zero
    @State private var picking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let minimum = CGSize(width: 200, height: 170)

    var body: some View {
        GeometryReader { geometry in
            let bounds = geometry.size
            let width = min(max(Self.minimum.width, size.width + resizing.width), max(Self.minimum.width, bounds.width - 16))
            let height = min(max(Self.minimum.height, size.height + resizing.height), max(Self.minimum.height, bounds.height - 16))
            let base = center ?? CGPoint(x: bounds.width - width / 2 - 12, y: height / 2 + 12)
            let x = max(width / 2, min(bounds.width - width / 2, base.x + moving.width))
            let y = max(height / 2, min(bounds.height - height / 2, base.y + moving.height))
            VStack(spacing: 6) {
                titleBar(bounds: bounds, width: width, height: height, base: base)
                imageArea
            }
            .padding(ReleaseAppearance.Spacing.control)
            .frame(width: width, height: height)
            .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .overlay(alignment: .bottomTrailing) { resizeHandle(bounds: bounds) }
            .position(x: x, y: y)
        }
    }

    private func titleBar(bounds: CGSize, width: CGFloat, height: CGFloat, base: CGPoint) -> some View {
        HStack(spacing: 2) {
            Label("Reference", systemImage: "line.3.horizontal")
                .manuscriptText(.caption).fontWeight(.semibold)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(DragGesture(coordinateSpace: .global)
                    .updating($moving) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        center = CGPoint(
                            x: max(width / 2, min(bounds.width - width / 2, base.x + value.translation.width)),
                            y: max(height / 2, min(bounds.height - height / 2, base.y + value.translation.height)))
                    })
                .accessibilityHint("Drag to move the reference window")
            Button { picking.toggle(); Haptics.selection() } label: {
                Image(systemName: "eyedropper")
                    .foregroundStyle(picking ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                    .frame(width: 36, height: 36)
                    .background(picking ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            }
            .buttonStyle(.plain)
            .grimoireTip(picking ? "Stop picking colors" : "Pick color", detail: "Tap the reference image to use its color.")
            .accessibilityAddTraits(picking ? .isSelected : [])
            Button { withAnimation(.calm(.snappy, reduceMotion: reduceMotion)) { zoom = 1; pan = .zero } } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(zoom == 1 && pan == .zero)
            .grimoireTip("Fit image")
            Button(action: onClose) { Image(systemName: "xmark").frame(width: 36, height: 36) }
                .buttonStyle(.plain)
                .grimoireTip("Close floating reference")
        }
    }

    private var imageArea: some View {
        GeometryReader { area in
            let scale = min(4, max(1, zoom * pinch))
            let offset = CGSize(width: pan.width + panning.width, height: pan.height + panning.height)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: area.size.width, height: area.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .frame(width: area.size.width, height: area.size.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(MagnificationGesture()
                    .updating($pinch) { value, state, _ in state = value }
                    .onEnded { value in zoom = min(4, max(1, zoom * value)) })
                .simultaneousGesture(DragGesture(minimumDistance: 8)
                    .updating($panning) { value, state, _ in if zoom > 1 { state = value.translation } }
                    .onEnded { value in
                        if zoom > 1 { pan = CGSize(width: pan.width + value.translation.width, height: pan.height + value.translation.height) }
                    })
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    guard picking else { return }
                    pick(at: tap.location, in: area.size, scale: scale, offset: offset)
                })
                .accessibilityLabel("Reference image")
                .accessibilityHint(picking ? "Tap to pick a color from the image." : "Pinch to zoom.")
        }
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)) // content color
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
    }

    private func resizeHandle(bounds: CGSize) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.grimoireSymbol(.caption2, weight: .bold))
            .foregroundStyle(ReleaseAppearance.inkMuted)
            .rotationEffect(.degrees(90))
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
            .gesture(DragGesture(coordinateSpace: .global)
                .updating($resizing) { value, state, _ in state = value.translation }
                .onEnded { value in
                    size = CGSize(width: max(Self.minimum.width, min(bounds.width - 16, size.width + value.translation.width)),
                                  height: max(Self.minimum.height, min(bounds.height - 16, size.height + value.translation.height)))
                })
            .accessibilityLabel("Resize reference window")
            .accessibilityAdjustableAction { direction in
                let step: CGFloat = direction == .increment ? 40 : -40
                size = CGSize(width: max(Self.minimum.width, size.width + step),
                              height: max(Self.minimum.height, size.height + step * 0.8))
            }
    }

    /// Maps a tap in the image area back to a pixel of the image, allowing for fit, zoom and pan.
    private func pick(at point: CGPoint, in area: CGSize, scale: CGFloat, offset: CGSize) {
        guard let cg = image.cgImage, image.size.width > 0, image.size.height > 0 else { return }
        let fit = min(area.width / image.size.width, area.height / image.size.height)
        let shown = CGSize(width: image.size.width * fit, height: image.size.height * fit)
        let middle = CGPoint(x: area.width / 2, y: area.height / 2)
        let local = CGPoint(x: (point.x - middle.x - offset.width) / scale + shown.width / 2,
                            y: (point.y - middle.y - offset.height) / scale + shown.height / 2)
        guard local.x >= 0, local.y >= 0, local.x <= shown.width, local.y <= shown.height else { return }
        let fraction = CGPoint(x: local.x / shown.width, y: local.y / shown.height)
        guard let color = ColorSampler.color(in: cg, at: fraction) else { return }
        onPick(color)
        Haptics.success()
    }
}
