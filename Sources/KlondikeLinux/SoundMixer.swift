import CPulseSimple
import Foundation
import KlondikeCore

/// Plays the synthesized sound effects through PulseAudio's protocol, which PipeWire also speaks.
/// A background thread mixes overlapping sounds. The audio stream is opened on the first sound and closed
/// again after a short silence, so an idle or muted game never keeps the audio device awake.
final class SoundMixer {
    private struct Voice {
        let samples: [Float]
        let volume: Float
        /// Negative while the sound is still waiting for its delay to pass.
        var position: Int
    }

    private static let masterVolume: Float = 0.6
    private static let chunk = 441 // 10 ms
    private static let idleChunks = 200 // 2 s

    private let samples: [SoundEffect: [Float]]
    private let condition = NSCondition()
    private var voices: [Voice] = []

    init() {
        samples = Dictionary(uniqueKeysWithValues: SoundEffect.allCases.map { ($0, SoundSynth.samples(for: $0)) })
        let thread = Thread { [weak self] in
            while let mixer = self { mixer.playUntilIdle() }
        }
        thread.name = "sound"
        thread.start()
    }

    func play(_ effect: SoundEffect, volume: Float, after delay: Double) {
        guard let buffer = samples[effect] else { return }
        condition.lock()
        voices.append(Voice(samples: buffer, volume: volume, position: -Int(delay * SoundSynth.sampleRate)))
        condition.signal()
        condition.unlock()
    }

    /// Stops everything at once, for when sound is switched off.
    func silence() {
        condition.lock()
        voices.removeAll()
        condition.unlock()
    }

    private func playUntilIdle() {
        condition.lock()
        while voices.isEmpty { condition.wait() }
        condition.unlock()

        guard let stream = Self.openStream() else {
            // No sound server. Drop what was asked for and try again at the next sound.
            silence()
            return
        }
        defer { pa_simple_free(stream) }
        var quiet = 0
        while quiet < Self.idleChunks {
            let (mix, active) = nextChunk()
            quiet = active ? 0 : quiet + 1
            guard pa_simple_write(stream, mix, mix.count * MemoryLayout<Float>.size, nil) >= 0 else { return }
        }
    }

    private func nextChunk() -> (mix: [Float], active: Bool) {
        var mix = [Float](repeating: 0, count: Self.chunk)
        condition.lock()
        defer { condition.unlock() }
        let active = !voices.isEmpty
        for v in voices.indices {
            let voice = voices[v]
            for i in max(0, -voice.position)..<max(Self.chunk, -voice.position) where i < Self.chunk {
                let p = voice.position + i
                guard p < voice.samples.count else { break }
                mix[i] += voice.samples[p] * voice.volume * Self.masterVolume
            }
            voices[v].position += Self.chunk
        }
        voices.removeAll { $0.position >= $0.samples.count }
        for i in mix.indices { mix[i] = min(1, max(-1, mix[i])) }
        return (mix, active)
    }

    private static func openStream() -> OpaquePointer? {
        var spec = pa_sample_spec(format: PA_SAMPLE_FLOAT32LE, rate: UInt32(SoundSynth.sampleRate), channels: 1)
        let bytes = UInt32(chunk * MemoryLayout<Float>.size)
        // Keep about 40 ms queued: short enough that a card lands with its sound.
        var buffering = pa_buffer_attr(maxlength: .max, tlength: bytes * 4, prebuf: bytes,
                                       minreq: .max, fragsize: .max)
        return pa_simple_new(nil, "Klondike Noir", PA_STREAM_PLAYBACK, nil, "Game sounds",
                             &spec, nil, &buffering, nil)
    }
}
