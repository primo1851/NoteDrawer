import AVFoundation
import UIKit

/// The soft scratch of a nib on paper, made on the fly from filtered noise so it follows the
/// Pencil's speed and pressure exactly, and a short rustle when a page turns. Off by default;
/// it uses the ambient audio session, so the silent switch mutes it and other audio keeps playing.
@MainActor final class WritingSound {
    static let shared = WritingSound()

    static var enabled: Bool {
        // Calm mode (E19) keeps every sound off.
        UserDefaults.standard.bool(forKey: "grimoire.sound.writing") && !UserDefaults.standard.bool(forKey: "grimoire.calm")
    }

    private var engine: AVAudioEngine?
    private let state = WritingSoundState()
    private var idleTimer: Timer?

    /// Called as the Pencil moves; speed in points per second, pressure 0...1.
    func writing(speed: Double, pressure: Double) {
        guard Self.enabled else { return }
        start()
        state.set(target: Float(WritingSoundLevel.level(speed: speed, pressure: pressure)))
        scheduleIdle()
    }

    /// The pen about to write: each sounds like itself on paper.
    func use(_ pen: PenKind?) {
        state.set(voice: WritingVoice.voice(for: pen))
    }

    func lifted() {
        state.set(target: 0)
    }

    func pageTurn() {
        guard Self.enabled else { return }
        start()
        state.startRustle()
        scheduleIdle()
    }

    private var lastScheduled: TimeInterval = 0

    private func scheduleIdle() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastScheduled > 0.5 || idleTimer == nil else { return }
        lastScheduled = now
        idleTimer?.invalidate()
        // The engine stops after a quiet moment, so it costs nothing while reading.
        idleTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { _ in
            Task { @MainActor in WritingSound.shared.stop() }
        }
    }

    private func stop() {
        idleTimer = nil
        state.set(target: 0)
        engine?.stop()
        engine = nil
    }

    private func start() {
        guard engine == nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])
        let engine = AVAudioEngine()
        let output = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = output.sampleRate > 0 ? output.sampleRate : 44_100
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let source = Self.makeSource(format: format, synth: PaperSynth(state: state, sampleRate: Float(sampleRate)))
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.8
        do {
            try engine.start()
            self.engine = engine
        } catch {
            self.engine = nil
        }
    }

    /// Built outside the main actor: the audio thread calls the render block.
    nonisolated private static func makeSource(format: AVAudioFormat, synth: PaperSynth) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, buffers -> OSStatus in
            synth.render(frames: Int(frameCount), into: UnsafeMutableAudioBufferListPointer(buffers))
            return noErr
        }
    }
}

/// Band-passed noise for the nib and a falling hiss for a page turn. Runs on the audio thread
/// only, after it is made.
private final class PaperSynth: @unchecked Sendable {
    private let state: WritingSoundState
    private let rate: Float
    private var level: Float = 0
    private var low: Float = 0, band: Float = 0, rustleLow: Float = 0
    private var seed: UInt32 = 0x9E37_79B9
    private var phase: Float = 0
    /// A fibre catching under the point: a short click that dies away.
    private var snag: Float = 0

    init(state: WritingSoundState, sampleRate: Float) {
        self.state = state
        rate = max(8000, sampleRate)
    }

    func render(frames: Int, into list: UnsafeMutableAudioBufferListPointer) {
        let shared = state.read()
        let voice = state.voice()
        // Follow the target quickly on attack and gently on release, as a nib would.
        let attack: Float = 1 - exp(-1 / (0.012 * rate)), release: Float = 1 - exp(-1 / (0.06 * rate))
        let rustleStep = 1 / (0.45 * rate)
        var rustle = shared.rustle
        var samples = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let white = Float(Int32(bitPattern: seed)) / Float(Int32.max)
            level += (shared.target - level) * (shared.target > level ? attack : release)
            // Paper grain: band-passed noise with a slow flutter in its loudness.
            low += (white - low) * voice.grain
            band += ((white - low) - band) * voice.body
            phase += voice.flutter / rate
            if phase > 1 { phase -= 1 }
            let flutter = 0.8 + 0.2 * sin(phase * 2 * .pi)
            var sample = band * level * voice.loudness * flutter
            if voice.catches > 0, level > 0.05 {
                let chance = voice.catches * level / rate
                if abs(white) < chance { snag = 1 }
            }
            if snag > 0.001 {
                sample += white * snag * level * voice.loudness * 1.6
                snag *= 0.985
            }
            if rustle > 0 {
                rustleLow += (white - rustleLow) * 0.12
                sample += rustleLow * rustle * rustle * 0.35
                rustle = max(0, rustle - rustleStep)
            }
            samples[frame] = sample
        }
        if shared.rustle > 0 { state.decayRustle(by: Float(frames) * rustleStep) }
        for buffer in list {
            guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let count = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
            for index in 0..<count { data[index] = samples[index] }
        }
    }
}

/// Shared between the main actor and the audio thread; plain values guarded by a lock.
final class WritingSoundState: @unchecked Sendable {
    private let lock = NSLock()
    private var target: Float = 0
    private var rustle: Float = 0
    private var current = WritingVoice.voice(for: nil)
    func set(target value: Float) { lock.lock(); target = value; lock.unlock() }
    func set(voice value: WritingVoice) { lock.lock(); current = value; lock.unlock() }
    func voice() -> WritingVoice { lock.lock(); defer { lock.unlock() }; return current }
    func startRustle() { lock.lock(); rustle = 1; lock.unlock() }
    func read() -> (target: Float, rustle: Float) { lock.lock(); defer { lock.unlock() }; return (target, rustle) }
    func decayRustle(by amount: Float) { lock.lock(); rustle = max(0, rustle - amount); lock.unlock() }
}
