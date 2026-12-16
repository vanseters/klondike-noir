import AVFoundation
import KlondikeCore

/// Plays the synthesized sound effects. Buffers are built once from `SoundSynth`; a small pool of
/// player nodes lets sounds overlap (for example a place followed by a flip).
@MainActor
final class SoundPlayer {
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var nodes: [AVAudioPlayerNode] = []
    private var buffers: [SoundEffect: AVAudioPCMBuffer] = [:]
    private var nextNode = 0

    var isEnabled: Bool

    init(enabled: Bool) {
        isEnabled = enabled
        format = AVAudioFormat(standardFormatWithSampleRate: SoundSynth.sampleRate, channels: 1)!

        for effect in SoundEffect.allCases {
            let samples = SoundSynth.samples(for: effect)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
                  let channel = buffer.floatChannelData?[0] else { continue }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for (i, s) in samples.enumerated() { channel[i] = s }
            buffers[effect] = buffer
        }

        for _ in 0..<8 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            nodes.append(node)
        }
        engine.mainMixerNode.outputVolume = 0.6
    }

    func play(_ effect: SoundEffect, volume: Float = 1, after delay: TimeInterval = 0) {
        guard isEnabled else { return }
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.play(effect, volume: volume)
            }
            return
        }
        guard let buffer = buffers[effect] else { return }
        // Started lazily (and restarted after audio device changes), so a muted game never opens audio output.
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        let node = nodes[nextNode]
        nextNode = (nextNode + 1) % nodes.count
        node.stop()
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        node.play()
    }
}
