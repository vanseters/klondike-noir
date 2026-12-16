import Foundation

/// The game's sound effects, synthesized from noise and tones at launch (no audio files).
public enum SoundEffect: String, CaseIterable, Sendable {
    case shuffle      // riffle shuffle and bridge, when a deal starts
    case draw         // card slid off the stock
    case place        // card set down on a tableau column
    case flip         // a face-down card turned over
    case foundation   // card played to a foundation
    case undo         // soft reverse slide
    case invalid      // a click with nowhere to go
    case win          // short chime
}

/// Pure-Swift synthesis of every `SoundEffect` as mono Float samples in -1...1.
/// Deterministic (seeded), so the sounds are the same every launch and can be tested and previewed anywhere.
public enum SoundSynth {
    public static let sampleRate: Double = 44_100

    public static func samples(for effect: SoundEffect) -> [Float] {
        var rng = SeededGenerator(seed: UInt64(effect.rawValue.hashValueStable))
        let raw: [Float]
        switch effect {
        case .shuffle: raw = shuffle(&rng)
        case .draw: raw = slide(&rng, duration: 0.11, brightness: 0.55, gain: 0.5)
        case .place: raw = place(&rng, body: 150, gain: 0.8)
        case .flip: raw = flip(&rng)
        case .foundation: raw = foundation(&rng)
        case .undo: raw = slide(&rng, duration: 0.14, brightness: 0.35, gain: 0.35).reversed()
        case .invalid: raw = invalid()
        case .win: raw = win()
        }
        return normalized(raw, peak: peak(for: effect))
    }

    private static func peak(for effect: SoundEffect) -> Float {
        switch effect {
        // Kept well below full scale: the sounds should sit in the background.
        case .shuffle: return 0.42
        case .win: return 0.3
        case .invalid: return 0.18
        case .undo: return 0.24
        case .flip: return 0.26
        default: return 0.34
        }
    }

    // MARK: - Building blocks

    private static func count(_ seconds: Double) -> Int { Int(seconds * sampleRate) }

    private static func noise(_ rng: inout SeededGenerator) -> Float {
        Float(Double(rng.next() >> 11) / Double(1 << 53)) * 2 - 1
    }

    /// One-pole low-pass; `amount` 0...1 is how much of the new sample passes (higher = brighter).
    private struct LowPass {
        var amount: Float
        var state: Float = 0
        mutating func callAsFunction(_ x: Float) -> Float {
            state += amount * (x - state)
            return state
        }
    }

    /// Biquad band-pass (constant skirt gain), for papery textures.
    private struct BandPass {
        var b0, b1, b2, a1, a2: Float
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

        init(frequency: Double, q: Double) {
            let w = 2 * Double.pi * frequency / SoundSynth.sampleRate
            let alpha = sin(w) / (2 * q)
            let a0 = 1 + alpha
            b0 = Float(alpha / a0)
            b1 = 0
            b2 = Float(-alpha / a0)
            a1 = Float(-2 * cos(w) / a0)
            a2 = Float((1 - alpha) / a0)
        }

        mutating func callAsFunction(_ x: Float) -> Float {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }

    private static func mix(_ source: [Float], into target: inout [Float], at offset: Int, gain: Float = 1) {
        guard offset < target.count else { return }
        for i in source.indices where offset + i < target.count && offset + i >= 0 {
            target[offset + i] += source[i] * gain
        }
    }

    private static func normalized(_ samples: [Float], peak: Float) -> [Float] {
        let maxValue = samples.map(abs).max() ?? 0
        guard maxValue > 0 else { return samples }
        let scale = peak / maxValue
        // Short fade-out so nothing clicks at the end.
        let fade = min(samples.count, count(0.004))
        return samples.enumerated().map { i, s in
            let tail = samples.count - i
            let f: Float = tail < fade ? Float(tail) / Float(fade) : 1
            return s * scale * f
        }
    }

    /// A single card edge flicking past the thumb: a few milliseconds of band-passed noise.
    private static func flick(_ rng: inout SeededGenerator, brightness: Double, length: Double) -> [Float] {
        let n = count(length)
        var bp = BandPass(frequency: 1_300 + 1_500 * brightness, q: 0.8)
        var lp = LowPass(amount: 0.35)
        var lp2 = LowPass(amount: 0.5)
        return (0..<n).map { i in
            let t = Float(i) / Float(n)
            let env = t < 0.2 ? t / 0.2 : exp(-5 * (t - 0.2))
            return lp2(lp(bp(noise(&rng)))) * env
        }
    }

    // MARK: - Effects

    /// Riffle: ~52 card flicks that speed up then slow down, a short pause, then the bridge (a soft
    /// cascading purr) and a final square-up tap.
    private static func shuffle(_ rng: inout SeededGenerator) -> [Float] {
        var out = [Float](repeating: 0, count: count(1.25))
        let riffleLength = 0.62
        let cards = 52
        for k in 0..<cards {
            // Ease-in-out timing: denser in the middle of the riffle.
            let u = Double(k) / Double(cards - 1)
            let eased = 0.5 - 0.5 * cos(Double.pi * u)
            let jitter = (Double(noise(&rng)) * 0.004)
            let time = 0.02 + eased * riffleLength + jitter
            let side = k % 2 == 0 // alternating halves sound slightly different
            let brightness = (side ? 0.55 : 0.4) + Double(noise(&rng)) * 0.12
            let gain = Float(0.55 + 0.45 * sin(Double.pi * u)) * (0.85 + 0.15 * noise(&rng))
            mix(flick(&rng, brightness: brightness, length: 0.007 + 0.003 * Double(abs(noise(&rng)))),
                into: &out, at: count(time), gain: gain)
        }
        // Bridge: cards cascading back together.
        let bridgeStart = count(0.74)
        let bridgeLength = count(0.3)
        var lp = LowPass(amount: 0.12)
        var bp = BandPass(frequency: 900, q: 0.7)
        for i in 0..<bridgeLength {
            let t = Double(i) / Double(bridgeLength)
            let env = Float(sin(Double.pi * t) * (1 - 0.5 * t))
            let flutter = Float(0.7 + 0.3 * sin(2 * Double.pi * 38 * t))
            let s = bp(lp(noise(&rng))) * env * flutter * 0.9
            if bridgeStart + i < out.count { out[bridgeStart + i] += s }
        }
        // Square-up: two soft taps of the deck on the table.
        mix(place(&rng, body: 120, gain: 0.7), into: &out, at: count(1.06))
        mix(place(&rng, body: 135, gain: 0.45), into: &out, at: count(1.13))
        return out
    }

    /// Fades the last few milliseconds to zero so a piece can end anywhere without clicking.
    private static func tapered(_ samples: [Float], fade: Double = 0.01) -> [Float] {
        let f = min(samples.count, count(fade))
        return samples.enumerated().map { i, s in
            let tail = samples.count - i
            return tail < f ? s * Float(tail) / Float(f) : s
        }
    }

    /// A card set down: a short papery slap with a little low "body".
    private static func place(_ rng: inout SeededGenerator, body: Double, gain: Float) -> [Float] {
        let n = count(0.1)
        var lp = LowPass(amount: 0.1)
        var lp2 = LowPass(amount: 0.25)
        return tapered((0..<n).map { i in
            let t = Double(i) / sampleRate
            let attack = Float(min(1, t / 0.003))
            let slap = lp2(lp(noise(&rng))) * Float(exp(-t * 110)) * attack
            let thump = Float(sin(2 * Double.pi * body * t) * exp(-t * 55)) * 0.35 * attack
            return (slap + thump) * gain
        })
    }

    /// Card slid across the felt: filtered noise that swells and fades.
    private static func slide(_ rng: inout SeededGenerator, duration: Double, brightness: Double,
                              gain: Float) -> [Float] {
        let n = count(duration)
        var bp = BandPass(frequency: 700 + 1_400 * brightness, q: 0.6)
        var lp = LowPass(amount: Float(0.15 + 0.25 * brightness))
        var out: [Float] = (0..<n).map { i in
            let t = Double(i) / Double(n)
            let env = Float(pow(sin(Double.pi * min(1, t * 1.15)), 1.5))
            return lp(bp(noise(&rng))) * env * gain
        }
        // A light tap where the card lands.
        mix(place(&rng, body: 170, gain: 0.25), into: &out, at: Int(Double(n) * 0.72))
        return out
    }

    /// A card turned over: a quick airy swish ending in a soft snap.
    private static func flip(_ rng: inout SeededGenerator) -> [Float] {
        let n = count(0.075)
        var bp = BandPass(frequency: 1_900, q: 1.0)
        var soften = LowPass(amount: 0.3)
        var out: [Float] = (0..<n).map { i in
            let t = Double(i) / Double(n)
            let env = Float(t < 0.7 ? pow(t / 0.7, 2) : exp(-(t - 0.7) * 18))
            return soften(bp(noise(&rng))) * env * 0.8
        }
        mix(flick(&rng, brightness: 0.5, length: 0.008), into: &out, at: Int(Double(n) * 0.68), gain: 0.5)
        return out
    }

    /// A foundation play: the place sound with a soft, high bell on top.
    private static func foundation(_ rng: inout SeededGenerator) -> [Float] {
        var out = place(&rng, body: 190, gain: 0.8)
        out += [Float](repeating: 0, count: count(0.6))
        mix(bell(frequency: 1_046.5, duration: 0.65, gain: 0.1), into: &out, at: count(0.01))
        return out
    }

    private static func bell(frequency: Double, duration: Double, gain: Float) -> [Float] {
        let n = count(duration)
        return tapered((0..<n).map { i in
            let t = Double(i) / sampleRate
            let attack = min(1, t / 0.012)
            let s = sin(2 * Double.pi * frequency * t)
                + 0.18 * sin(2 * Double.pi * frequency * 2.01 * t) * exp(-t * 14)
                + 0.05 * sin(2 * Double.pi * frequency * 3.0 * t) * exp(-t * 24)
            return Float(s * attack * exp(-t * 7)) * gain
        }, fade: 0.05)
    }

    /// A gentle wooden "tock".
    private static func invalid() -> [Float] {
        let n = count(0.09)
        return (0..<n).map { i in
            let t = Double(i) / sampleRate
            let s = sin(2 * Double.pi * 300 * t) + 0.25 * sin(2 * Double.pi * 520 * t)
            return Float(s * min(1, t / 0.004) * exp(-t * 50))
        }
    }

    /// A short rising arpeggio of soft bells (C major, with a final octave).
    private static func win() -> [Float] {
        var out = [Float](repeating: 0, count: count(1.75))
        let notes: [Double] = [261.63, 329.63, 392.0, 523.25]
        for (i, f) in notes.enumerated() {
            let gain: Float = i == notes.count - 1 ? 0.5 : 0.38
            mix(bell(frequency: f, duration: 1.4, gain: gain), into: &out, at: count(0.13 * Double(i)))
        }
        return out
    }
}

private extension String {
    /// FNV-1a: stable across launches, unlike `hashValue`.
    var hashValueStable: UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in utf8 {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }
}
