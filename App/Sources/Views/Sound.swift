import AVFoundation

/// 効果音（端末の中で作る。録音したファイルは持たない）。
/// 晴れのベランダ：押す木のカチ、洗濯ばさみのパチン、乾いたぽわん、雨のザッ、ふんのべちゃ、鳥のカァ、
/// 突風のヒュー、置けないときの低いブー、9 時と 5 時のチャイム、全部乾いたときのファンファーレ。
/// 消音スイッチに従い、ほかのアプリの音と混ぜる（.ambient）
@MainActor
final class SoundBox {
    static let shared = SoundBox()

    enum Cue: Hashable {
        case tap, clip, dried, rain, splat, caw, gust, nope, chime, fanfare
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var nextPlayer = 0
    private var prepared = false
    private let rate = 44_100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)

    /// 音量の段階：押す 0.3・置く 0.5・知らせ 0.6〜0.7・お祝い 0.8
    private func volume(_ cue: Cue) -> Float {
        switch cue {
        case .tap: 0.3
        case .clip, .rain: 0.5
        case .caw, .nope: 0.6
        case .splat, .gust, .chime: 0.7
        case .dried, .fanfare: 0.8
        }
    }

    private func prepare() -> Bool {
        if prepared { return engine.isRunning || ((try? engine.start()) != nil) }
        guard let format else { return false }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        prepared = true
        return (try? engine.start()) != nil
    }

    func play(_ cue: Cue, on: Bool) {
        guard on, prepare(), engine.isRunning else { return }
        let buffer: AVAudioPCMBuffer
        if let b = buffers[cue] {
            buffer = b
        } else {
            guard let b = make(cue) else { return }
            buffers[cue] = b
            buffer = b
        }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.volume = volume(cue)
        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    private struct Tone {
        var freq: Double
        var amp: Double
        var decay: Double
        var delay: Double = 0
        var glide: Double? = nil
    }

    private func make(_ cue: Cue) -> AVAudioPCMBuffer? {
        switch cue {
        case .tap:
            // 木のカチ
            return render(0.07, noise: 0.06, noiseDecay: 140, tones: [Tone(freq: 1250, amp: 0.18, decay: 70)])
        case .clip:
            // 洗濯ばさみのパチン
            return render(0.12, noise: 0.22, noiseDecay: 90, tones: [Tone(freq: 1800, amp: 0.15, decay: 60), Tone(freq: 900, amp: 0.12, decay: 40)])
        case .dried:
            // ぽわん（上がる 2 音）
            return render(0.45, noise: 0, tones: [Tone(freq: 660, amp: 0.2, decay: 7, glide: 760), Tone(freq: 990, amp: 0.18, decay: 6, delay: 0.09, glide: 1100)])
        case .rain:
            // ザッ
            return render(0.5, noise: 0.18, noiseDecay: 6, tones: [])
        case .splat:
            return render(0.3, noise: 0.2, noiseDecay: 25, tones: [Tone(freq: 160, amp: 0.3, decay: 12, glide: 90)])
        case .caw:
            // 鳥のカァ
            return render(0.35, noise: 0.05, noiseDecay: 10, tones: [Tone(freq: 520, amp: 0.2, decay: 8, glide: 430), Tone(freq: 780, amp: 0.08, decay: 8, glide: 640)])
        case .gust:
            // ヒュー
            return render(0.9, noise: 0.22, noiseDecay: 2.5, tones: [Tone(freq: 380, amp: 0.06, decay: 2, glide: 820)])
        case .nope:
            return render(0.25, noise: 0.03, noiseDecay: 30, tones: [Tone(freq: 196, amp: 0.25, decay: 10), Tone(freq: 185, amp: 0.15, decay: 10)])
        case .chime:
            // 9 時と 5 時のチャイム（ド・ミ・ソ）
            let notes = [523.0, 659.0, 784.0]
            return render(1.4, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.18, decay: 2.8, delay: Double(i) * 0.18) })
        case .fanfare:
            let notes = [784.0, 988.0, 1175.0, 1568.0, 1319.0, 1568.0]
            return render(1.6, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.18, decay: 3.5, delay: Double(i) * 0.1) })
        }
    }

    private func render(_ seconds: Double, noise: Double, noiseDecay: Double = 60, tones: [Tone]) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let frames = AVAudioFrameCount(seconds * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var rng = SeededRandom(seed: 27)
        var phases = Array(repeating: 0.0, count: tones.count)
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            var v = 0.0
            for (k, p) in tones.enumerated() where t >= p.delay {
                let local = t - p.delay
                var f = p.freq
                if let to = p.glide {
                    let x = min(1, local / max(0.01, seconds - p.delay))
                    f = p.freq + (to - p.freq) * x
                }
                phases[k] += 2 * .pi * f / rate
                let attack = min(1, local / 0.003)
                v += sin(phases[k]) * p.amp * exp(-local * p.decay) * attack
            }
            if noise > 0 {
                v += ((Double(rng.next() >> 11) / Double(1 << 53)) * 2 - 1) * noise * exp(-t * noiseDecay)
            }
            let tail = min(1, (seconds - t) / 0.01)
            data[i] = Float(max(-1, min(1, v * tail)))
        }
        return buffer
    }
}
