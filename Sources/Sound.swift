import AVFoundation

/// Tiny synthesizer: every effect is rendered from a few oscillator "voices" — no audio files shipped.
@MainActor
final class Sound {
    static let shared = Sound()

    enum Sfx: Hashable {
        case hover(Tier), dive, up, click
        case slay(Tier)
        case levelUp, achievement, quest, scanDone, denied
        case step, discover
        case reveal, sense, teleport, fireball, recall, noMana
    }

    static var muted: Bool {
        get { UserDefaults.standard.bool(forKey: "muted") }
        set { UserDefaults.standard.set(newValue, forKey: "muted") }
    }

    /// 0…1, applied to the mixer.
    static var volume: Double {
        get { UserDefaults.standard.object(forKey: "volume") as? Double ?? 0.8 }
        set {
            UserDefaults.standard.set(newValue, forKey: "volume")
            shared.engine.mainMixerNode.outputVolume = Float(newValue)
        }
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private struct Key: Hashable { let sfx: Sfx; let theme: Theme }
    private var cache: [Key: AVAudioPCMBuffer] = [:]
    private var lastHover = Date.distantPast

    private init() {
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = Float(Self.volume)
    }

    func play(_ sfx: Sfx) {
        guard !Self.muted else { return }
        if case .step = sfx {} else if case .hover = sfx {
            guard Date().timeIntervalSince(lastHover) > 0.05 else { return }
            lastHover = Date()
        }
        if !engine.isRunning {
            engine.prepare()
            guard (try? engine.start()) != nil else { return }
        }
        let key = Key(sfx: sfx, theme: Theme.current)
        let buffer = cache[key] ?? render(Self.themed(sfx) ?? Self.recipe(sfx))
        cache[key] = buffer
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.stop()
        p.scheduleBuffer(buffer)
        p.play()
    }

    // MARK: Recipes

    private struct Voice {
        enum Wave { case sine, square, saw, triangle, noise }
        var wave: Wave
        var f0: Double, f1: Double          // frequency glides f0 → f1 (exponential)
        var at: Double, dur: Double
        var gain: Double
        var decay = 2.0                     // envelope curve: higher = punchier
        var vibrato = 0.0                   // depth as a fraction of frequency
        var vibRate = 7.0
    }

    private static func recipe(_ sfx: Sfx) -> [Voice] {
        switch sfx {
        case .hover(let t):
            let f = [1400.0, 1050, 760, 520, 360][t.rawValue]
            return [Voice(wave: .sine, f0: f, f1: f * 1.08, at: 0, dur: 0.05, gain: 0.10)]
        case .click:
            return [Voice(wave: .triangle, f0: 900, f1: 700, at: 0, dur: 0.04, gain: 0.12)]
        case .dive:
            return [Voice(wave: .noise, f0: 500, f1: 4000, at: 0, dur: 0.2, gain: 0.30, decay: 1.5),
                    Voice(wave: .sine, f0: 300, f1: 700, at: 0, dur: 0.15, gain: 0.10)]
        case .up:
            return [Voice(wave: .noise, f0: 3500, f1: 400, at: 0, dur: 0.2, gain: 0.30, decay: 1.5),
                    Voice(wave: .sine, f0: 650, f1: 300, at: 0, dur: 0.15, gain: 0.10)]
        case .slay(let t):
            return monsterDeath(t) + coin(at: [0.08, 0.16, 0.38, 0.6, 0.9][t.rawValue])
        case .levelUp:
            let notes = [523.25, 659.25, 783.99, 1046.5]
            return notes.enumerated().map { i, f in
                Voice(wave: .square, f0: f, f1: f, at: Double(i) * 0.09, dur: 0.14, gain: 0.09)
            } + [Voice(wave: .triangle, f0: 1046.5, f1: 1046.5, at: 0.36, dur: 0.6, gain: 0.25, decay: 1.2, vibrato: 0.006),
                 Voice(wave: .triangle, f0: 1318.5, f1: 1318.5, at: 0.36, dur: 0.6, gain: 0.18, decay: 1.2, vibrato: 0.006)]
        case .achievement:
            return [1046.5, 1318.5, 1568, 2093].enumerated().map { i, f in
                Voice(wave: .sine, f0: f, f1: f, at: Double(i) * 0.06, dur: 0.7, gain: 0.16, decay: 1.6)
            }
        case .quest:
            return [784, 988, 1175, 1568].enumerated().map { i, f in
                Voice(wave: .triangle, f0: f, f1: f, at: Double(i) * 0.12, dur: 0.3, gain: 0.2)
            }
        case .scanDone:
            return [Voice(wave: .sine, f0: 660, f1: 660, at: 0, dur: 0.15, gain: 0.2),
                    Voice(wave: .sine, f0: 990, f1: 990, at: 0.1, dur: 0.35, gain: 0.2, decay: 1.5)]
        case .step:
            return [Voice(wave: .noise, f0: 900, f1: 500, at: 0, dur: 0.035, gain: 0.07)]
        case .discover:
            return [Voice(wave: .sine, f0: 880, f1: 880, at: 0, dur: 0.12, gain: 0.12),
                    Voice(wave: .sine, f0: 1318.5, f1: 1318.5, at: 0.08, dur: 0.25, gain: 0.12, decay: 1.5)]
        case .reveal:   // rising shimmer
            return [Voice(wave: .sine, f0: 400, f1: 1600, at: 0, dur: 0.6, gain: 0.18, decay: 0.8, vibrato: 0.02, vibRate: 12)]
                + [1568.0, 2093, 2637, 3136].enumerated().map { i, f in
                    Voice(wave: .sine, f0: f, f1: f, at: 0.25 + Double(i) * 0.07, dur: 0.5, gain: 0.08, decay: 1.6)
                }
        case .sense:    // mysterious bell
            return [Voice(wave: .triangle, f0: 660, f1: 660, at: 0, dur: 1.0, gain: 0.2, decay: 1.4, vibrato: 0.01, vibRate: 5),
                    Voice(wave: .sine, f0: 990, f1: 990, at: 0.12, dur: 0.9, gain: 0.12, decay: 1.6),
                    Voice(wave: .sine, f0: 1485, f1: 1485, at: 0.24, dur: 0.8, gain: 0.08, decay: 1.8)]
        case .teleport: // whoop up, whoop down
            return [Voice(wave: .sine, f0: 300, f1: 2400, at: 0, dur: 0.25, gain: 0.2, decay: 0.6),
                    Voice(wave: .sine, f0: 2400, f1: 400, at: 0.28, dur: 0.25, gain: 0.2, decay: 0.8),
                    Voice(wave: .noise, f0: 3000, f1: 6000, at: 0, dur: 0.5, gain: 0.06, decay: 1)]
        case .fireball: // whoosh then boom
            return [Voice(wave: .noise, f0: 600, f1: 3500, at: 0, dur: 0.35, gain: 0.35, decay: 0.5),
                    Voice(wave: .noise, f0: 1800, f1: 120, at: 0.3, dur: 0.9, gain: 0.8, decay: 1.1),
                    Voice(wave: .sine, f0: 90, f1: 35, at: 0.3, dur: 0.8, gain: 0.7, decay: 1.2)]
        case .recall:   // descending chime home
            return [1568.0, 1318.5, 1046.5, 784].enumerated().map { i, f in
                Voice(wave: .triangle, f0: f, f1: f, at: Double(i) * 0.09, dur: 0.35, gain: 0.16, decay: 1.4)
            }
        case .noMana:
            return [Voice(wave: .sine, f0: 300, f1: 180, at: 0, dur: 0.25, gain: 0.15, decay: 1.2)]
        case .denied:
            return [Voice(wave: .square, f0: 160, f1: 120, at: 0, dur: 0.12, gain: 0.12),
                    Voice(wave: .square, f0: 140, f1: 100, at: 0.14, dur: 0.16, gain: 0.12)]
        }
    }

    /// Each tier dies differently: pop, squeak, grunt, roar, earthquake.
    private static func monsterDeath(_ t: Tier) -> [Voice] {
        switch t {
        case .microbe:
            return [Voice(wave: .sine, f0: 700, f1: 2000, at: 0, dur: 0.07, gain: 0.35),
                    Voice(wave: .noise, f0: 6000, f1: 3000, at: 0, dur: 0.03, gain: 0.2)]
        case .gremlin:
            return [Voice(wave: .square, f0: 800, f1: 1600, at: 0, dur: 0.08, gain: 0.12, vibrato: 0.04, vibRate: 30),
                    Voice(wave: .square, f0: 1600, f1: 500, at: 0.08, dur: 0.14, gain: 0.12, vibrato: 0.04, vibRate: 30)]
        case .ogre:
            return [Voice(wave: .saw, f0: 150, f1: 70, at: 0, dur: 0.38, gain: 0.30, decay: 1.2, vibrato: 0.03, vibRate: 11),
                    Voice(wave: .noise, f0: 700, f1: 200, at: 0, dur: 0.3, gain: 0.35, decay: 1.4)]
        case .dragon:
            return [Voice(wave: .noise, f0: 1400, f1: 250, at: 0, dur: 0.75, gain: 0.7, decay: 0.9),
                    Voice(wave: .saw, f0: 120, f1: 55, at: 0, dur: 0.75, gain: 0.25, decay: 0.9, vibrato: 0.06, vibRate: 9),
                    Voice(wave: .square, f0: 240, f1: 90, at: 0.05, dur: 0.5, gain: 0.07, decay: 1.2)]
        case .titan:
            return [Voice(wave: .sine, f0: 75, f1: 28, at: 0, dur: 1.3, gain: 0.95, decay: 1.1),
                    Voice(wave: .noise, f0: 350, f1: 60, at: 0, dur: 1.1, gain: 0.8, decay: 1.0),
                    Voice(wave: .saw, f0: 55, f1: 32, at: 0, dur: 1.0, gain: 0.2, decay: 1.3)]
                + [0.25, 0.4, 0.58, 0.75].map {
                    Voice(wave: .noise, f0: 2500, f1: 900, at: $0, dur: 0.07, gain: 0.18)   // crumbling rocks
                }
        }
    }

    /// The reward "ding-ding" after every kill.
    private static func coin(at: Double) -> [Voice] {
        [Voice(wave: .square, f0: 987.77, f1: 987.77, at: at, dur: 0.07, gain: 0.08, decay: 0.5),
         Voice(wave: .square, f0: 1318.5, f1: 1318.5, at: at + 0.07, dur: 0.3, gain: 0.08, decay: 1.5)]
    }

    /// Theme flavour for the jingles: brass-like horns for Kingdoms, bright pentatonic chimes for
    /// Anime, square-wave bleeps for Futuristic. Fantasy keeps the original recipes.
    private static func themed(_ sfx: Sfx) -> [Voice]? {
        func notes(_ wave: Voice.Wave, _ fs: [Double], step: Double, dur: Double, gain: Double, decay: Double = 1.4) -> [Voice] {
            fs.enumerated().map { i, f in Voice(wave: wave, f0: f, f1: f, at: Double(i) * step, dur: dur, gain: gain, decay: decay) }
        }
        switch (Theme.current, sfx) {
        case (.kingdoms, .levelUp):
            return notes(.saw, [196, 261.6, 329.6, 392], step: 0.16, dur: 0.3, gain: 0.08, decay: 0.9)
                + notes(.triangle, [196, 261.6, 329.6, 392], step: 0.16, dur: 0.32, gain: 0.18, decay: 0.9)
                + [Voice(wave: .triangle, f0: 523.3, f1: 523.3, at: 0.64, dur: 0.8, gain: 0.25, decay: 1.2, vibrato: 0.008, vibRate: 5)]
        case (.kingdoms, .achievement), (.kingdoms, .quest):
            return notes(.triangle, [392, 523.3, 659.3], step: 0.12, dur: 0.6, gain: 0.2, decay: 1.2)
                + notes(.saw, [196, 261.6], step: 0.12, dur: 0.5, gain: 0.05)
        case (.kingdoms, .discover):
            return notes(.triangle, [220, 329.6], step: 0.14, dur: 0.4, gain: 0.2)
        case (.kingdoms, .scanDone):
            return notes(.triangle, [261.6, 392, 523.3], step: 0.15, dur: 0.45, gain: 0.2)
        case (.anime, .levelUp):
            return notes(.sine, [1046.5, 1174.7, 1318.5, 1568, 1760, 2093], step: 0.07, dur: 0.3, gain: 0.16)
                + notes(.triangle, [2637, 3136], step: 0.05, dur: 0.6, gain: 0.07, decay: 1.8).map { var v = $0; v.at += 0.45; return v }
        case (.anime, .achievement), (.anime, .quest):
            return notes(.sine, [1568, 2093, 2637, 3136], step: 0.06, dur: 0.5, gain: 0.14, decay: 1.8)
        case (.anime, .discover):
            return notes(.sine, [1318.5, 1760], step: 0.07, dur: 0.25, gain: 0.14)
        case (.anime, .scanDone):
            return notes(.triangle, [1046.5, 1318.5, 1568, 2093], step: 0.08, dur: 0.3, gain: 0.16)
        case (.futuristic, .levelUp):
            return notes(.square, [440, 660, 880, 1320, 1760, 2640], step: 0.055, dur: 0.08, gain: 0.07, decay: 0.6)
                + [Voice(wave: .sine, f0: 400, f1: 1600, at: 0.33, dur: 0.5, gain: 0.15, decay: 1, vibrato: 0.02, vibRate: 18)]
        case (.futuristic, .achievement), (.futuristic, .quest):
            return notes(.square, [1760, 2640, 1760, 3520], step: 0.07, dur: 0.07, gain: 0.07, decay: 0.5)
                + [Voice(wave: .sine, f0: 880, f1: 880, at: 0.3, dur: 0.5, gain: 0.12, decay: 1.5)]
        case (.futuristic, .discover):
            return [Voice(wave: .sine, f0: 1200, f1: 2400, at: 0, dur: 0.12, gain: 0.12, decay: 0.8),
                    Voice(wave: .square, f0: 2400, f1: 2400, at: 0.12, dur: 0.05, gain: 0.05)]
        case (.futuristic, .scanDone):
            return notes(.square, [880, 1320, 1760], step: 0.09, dur: 0.09, gain: 0.07, decay: 0.6)
        default:
            return nil
        }
    }

    // MARK: Rendering

    private func render(_ voices: [Voice]) -> AVAudioPCMBuffer {
        let sr = format.sampleRate
        let length = (voices.map { $0.at + $0.dur }.max() ?? 0) + 0.02
        let frames = AVAudioFrameCount(length * sr)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buf.frameLength = frames
        let out = buf.floatChannelData![0]
        for i in 0..<Int(frames) { out[i] = 0 }

        var seed: UInt32 = 0x1234_5678
        for v in voices {
            let start = Int(v.at * sr), count = Int(v.dur * sr)
            var phase = 0.0, lowpass = 0.0
            for i in 0..<count where start + i < Int(frames) {
                let t = Double(i) / sr, k = t / v.dur
                var f = v.f0 * pow(v.f1 / v.f0, k)
                if v.vibrato > 0 { f *= 1 + v.vibrato * sin(2 * .pi * v.vibRate * t) }
                phase += f / sr
                phase -= phase.rounded(.down)
                let x: Double
                switch v.wave {
                case .sine: x = sin(2 * .pi * phase)
                case .square: x = phase < 0.5 ? 1 : -1
                case .saw: x = 2 * phase - 1
                case .triangle: x = 4 * abs(phase - 0.5) - 1
                case .noise:
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    let white = Double(seed) / Double(UInt32.max) * 2 - 1
                    lowpass += (1 - exp(-2 * .pi * f / sr)) * (white - lowpass)
                    x = lowpass * 1.8
                }
                let env = min(1, t / 0.004) * pow(1 - k, v.decay)
                out[start + i] += Float(x * env * v.gain)
            }
        }
        for i in 0..<Int(frames) { out[i] = tanhf(out[i]) }   // soft clip
        return buf
    }
}
