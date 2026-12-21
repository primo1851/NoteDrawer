import AVFoundation
import SwiftUI
import UIKit

/// Replays a page's pen strokes in the order and at the pace they were written (KAN-51), and
/// exports the replay as a video. Frames come from the same renderer as PDF and PNG export.
@MainActor struct InkReplaySheet: View {
    let replay: InkReplay
    @Environment(\.dismiss) private var dismiss
    @State private var time = 0.0
    @State private var playing = false
    @State private var speed = 2.0
    @State private var frame: UIImage?
    @State private var player: Task<Void, Never>?
    @State private var exportProgress: Double?
    @State private var exported: URL?
    @State private var failure: String?

    init(page: DomainPage) { replay = InkReplay(page: page) }

    var body: some View {
        NavigationStack {
            VStack(spacing: ReleaseAppearance.Spacing.inset) {
                if replay.entries.isEmpty {
                    ManuscriptEmptyState("Nothing to replay", symbol: "scribble", note: "Replay shows pen strokes as they were written. This page has none yet.")
                } else {
                    preview
                    controls
                }
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Replay page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { stop(); dismiss() } }
            }
        }
        .onAppear { render() }
        .onDisappear { stop() }
        .alert("Couldn't export the video", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(failure ?? "") }
    }

    private var preview: some View {
        Group {
            if let frame {
                Image(uiImage: frame).resizable().aspectRatio(contentMode: .fit)
            } else {
                Rectangle().fill(Color(white: 0.93)) // content color
                    .aspectRatio(CGFloat(replay.page.width / replay.page.height), contentMode: .fit)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .shadow(radius: 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Page replay")
    }

    private var controls: some View {
        VStack(spacing: ReleaseAppearance.Spacing.panel) {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Button(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") {
                    playing ? stop() : play()
                }
                .labelStyle(.iconOnly).font(.grimoireSymbol(.title2)).frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
                Slider(value: Binding(get: { time }, set: { stop(); time = $0; render() }),
                       in: 0...max(replay.duration, 0.01))
                    .accessibilityLabel("Replay position")
                Text(clock(time / speed) + " / " + clock(replay.duration / speed))
                    .manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
            }
            HStack {
                Picker("Speed", selection: $speed) {
                    Text("1×").tag(1.0)
                    Text("2×").tag(2.0)
                    Text("4×").tag(4.0)
                    Text("8×").tag(8.0)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)
                Spacer()
                if let progress = exportProgress {
                    ProgressView(value: progress) { Text("Exporting video") }.frame(maxWidth: 180)
                } else if let exported {
                    ShareLink(item: exported) { Label("Share video", systemImage: "square.and.arrow.up") }
                } else {
                    Button("Export video", systemImage: "film") { exportVideo() }
                }
            }
            Text("Long pauses are shortened. Strokes from imported brushes appear with the rest of the page.")
                .manuscriptNote(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private func render() {
        frame = ProofExport.thumbnail(replay.page(at: time), maxDimension: 1200)
    }

    private func play() {
        if time >= replay.duration { time = 0 }
        playing = true
        player = Task { @MainActor in
            var last = CACurrentMediaTime()
            while !Task.isCancelled && playing {
                let now = CACurrentMediaTime()
                time = min(replay.duration, time + (now - last) * speed)
                last = now
                render()
                if time >= replay.duration { playing = false; break }
                try? await Task.sleep(nanoseconds: 33_000_000)
            }
        }
    }

    private func stop() {
        playing = false
        player?.cancel()
        player = nil
    }

    private func exportVideo() {
        stop()
        exportProgress = 0
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Replay \(replay.page.name)".replacingOccurrences(of: "/", with: "-"))
            .appendingPathExtension("mp4")
        Task { @MainActor in
            do {
                try await InkReplayVideo.write(replay, speed: speed, to: url) { exportProgress = $0 }
                exported = url
            } catch {
                failure = error.localizedDescription
            }
            exportProgress = nil
        }
    }
}

/// Writes a replay as an H.264 video, 30 frames a second, the page's longer side 1080 pixels.
@MainActor enum InkReplayVideo {
    enum Failure: LocalizedError {
        case writer
        var errorDescription: String? { "The video could not be written. Check there is space on the iPad and try again." }
    }

    static let fps = 30.0
    /// The finished page stays on screen this long at the end.
    static let hold = 1.5

    static func write(_ replay: InkReplay, speed: Double, to url: URL, progress: (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        let page = replay.page
        let scale = 1080 / max(page.width, page.height)
        let width = Int((page.width * scale / 2).rounded()) * 2, height = Int((page.height * scale / 2).rounded()) * 2
        guard width > 0, height > 0 else { throw Failure.writer }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        guard writer.canAdd(input) else { throw Failure.writer }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.writer }
        writer.startSession(atSourceTime: .zero)

        let playing = Int((replay.duration / max(0.25, speed) * fps).rounded(.up))
        let total = playing + Int(hold * fps)
        for index in 0...total {
            if Task.isCancelled { writer.cancelWriting(); throw CancellationError() }
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            let at = min(replay.duration, Double(index) / fps * speed)
            guard let pool = adaptor.pixelBufferPool, let buffer = frame(replay.page(at: at), pool: pool,
                                                                          width: width, height: height) else {
                writer.cancelWriting(); throw Failure.writer
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))) else {
                writer.cancelWriting(); throw writer.error ?? Failure.writer
            }
            progress(Double(index) / Double(total))
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.writer }
    }

    private static func frame(_ page: DomainPage, pool: CVPixelBufferPool, width: Int, height: Int) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // The page draws in UIKit's top-left coordinates.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width) / CGFloat(page.width), y: -CGFloat(height) / CGFloat(page.height))
        UIGraphicsPushContext(context)
        ProofExport.draw(page, context)
        UIGraphicsPopContext()
        return buffer
    }
}
