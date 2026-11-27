// Soundtrack for the demo video: synthesized UI sound effects, an ambient music bed that ducks under
// the narration, and the narration clips themselves — mixed to a stereo AAC file.
// Everything here is generated in code; no audio assets are downloaded.
import Foundation
import AVFoundation

let SR = 48_000.0

struct Mix {
    var left: [Float]
    var right: [Float]
    init(duration: Double) {
        let n = Int(duration * SR)
        left = Array(repeating: 0, count: n)
        right = Array(repeating: 0, count: n)
    }
    var count: Int { left.count }

    mutating func add(_ s: [Float], at time: Double, gain: Float, pan: Float = 0) {
        let start = Int(time * SR)
        let gl = gain * (1 - max(0, pan)), gr = gain * (1 + min(0, pan))
        for i in 0..<s.count {
            let j = start + i
            guard j >= 0 && j < count else { continue }
            left[j] += s[i] * gl
            right[j] += s[i] * gr
        }
    }
}

// MARK: - Synthesis helpers

func env(_ i: Int, attack: Double, decay: Double) -> Float {
    let t = Double(i) / SR
    if t < attack { return Float(t / attack) }
    return Float(exp(-(t - attack) / decay))
}

func tone(_ freq: Double, _ dur: Double, attack: Double = 0.004, decay: Double = 0.12,
          harmonics: [(Double, Float)] = [(1, 1)], glideTo: Double? = nil) -> [Float] {
    let n = Int(dur * SR)
    var phase = [Double](repeating: 0, count: harmonics.count)
    return (0..<n).map { i in
        let p = Double(i) / Double(n)
        let f = glideTo.map { freq + ($0 - freq) * (1 - pow(1 - p, 3)) } ?? freq
        var v: Float = 0
        for (k, h) in harmonics.enumerated() {
            phase[k] += 2 * .pi * f * h.0 / SR
            v += Float(sin(phase[k])) * h.1
        }
        return v * env(i, attack: attack, decay: decay)
    }
}

var rng = SystemRandomNumberGenerator()
func noise(_ dur: Double, attack: Double, decay: Double, lowpass: Double = 1) -> [Float] {
    var lp: Float = 0
    return (0..<Int(dur * SR)).map { i in
        let w = Float.random(in: -1...1, using: &rng)
        lp += Float(lowpass) * (w - lp)
        return lp * env(i, attack: attack, decay: decay)
    }
}

/// Sums two sounds sample by sample.
func mixed(_ a: [Float], _ b: [Float]) -> [Float] {
    (0..<max(a.count, b.count)).map { (($0 < a.count) ? a[$0] : 0) + (($0 < b.count) ? b[$0] : 0) }
}
func delayed(_ s: [Float], _ t: Double) -> [Float] { Array(repeating: 0, count: Int(t * SR)) + s }

let bell: [(Double, Float)] = [(1, 1), (2, 0.35), (3, 0.12), (4.2, 0.05)]

/// One sound per cue name.
func sfx(_ name: String) -> (samples: [Float], gain: Float) {
    switch name {
    case "key":
        let click = noise(0.03, attack: 0.0005, decay: 0.006, lowpass: 0.55)
        return (mixed(click, tone(Double.random(in: 1900...2300), 0.03, attack: 0.0005, decay: 0.008)), 0.16)
    case "nav":
        return (tone(720, 0.22, attack: 0.002, decay: 0.07, harmonics: [(1, 1), (2, 0.2)], glideTo: 520), 0.16)
    case "select":
        return (tone(1180, 0.12, attack: 0.002, decay: 0.035, harmonics: [(1, 1), (2, 0.25)]), 0.11)
    case "submit":
        return (mixed(tone(659.25, 0.5, decay: 0.16, harmonics: bell), delayed(tone(987.77, 0.7, decay: 0.24, harmonics: bell), 0.09)), 0.13)
    case "sparkle":
        var s: [Float] = []
        for (k, f) in [1046.5, 1318.5, 1568.0, 2093.0, 2637.0].enumerated() {
            s = mixed(s, delayed(tone(f, 0.6, decay: 0.2, harmonics: bell), Double(k) * 0.055))
        }
        return (s, 0.07)
    case "tick":
        return (tone(2600, 0.04, attack: 0.0005, decay: 0.01), 0.05)
    case "success":
        var s: [Float] = []
        for (k, f) in [523.25, 659.25, 783.99, 1046.5].enumerated() {
            s = mixed(s, delayed(tone(f, 1.8, attack: 0.01, decay: 0.55, harmonics: bell), Double(k) * 0.04))
        }
        return (s, 0.08)
    case "coin":
        return (mixed(tone(987.77, 0.35, decay: 0.09, harmonics: bell), delayed(tone(1318.5, 0.9, decay: 0.3, harmonics: bell), 0.08)), 0.12)
    case "whoosh":
        let n = Int(0.9 * SR)
        var lp: Float = 0
        let s: [Float] = (0..<n).map { i in
            let p = Double(i) / Double(n)
            let cutoff = Float(0.015 + 0.25 * sin(.pi * p))      // filter sweeps open and closed
            lp += cutoff * (Float.random(in: -1...1, using: &rng) - lp)
            return lp * Float(sin(.pi * p))
        }
        return (s, 0.35)
    default:
        return ([], 0)
    }
}

/// A slow, warm pad (Cmaj7 → Am9 → Fmaj7 → G6sus) with gentle movement.
func musicBed(duration: Double) -> (l: [Float], r: [Float]) {
    let chords: [[Double]] = [
        [130.81, 196.00, 246.94, 329.63, 392.00],   // Cmaj7
        [110.00, 164.81, 246.94, 261.63, 392.00],   // Am9
        [87.31, 174.61, 220.00, 329.63, 349.23],    // Fmaj7
        [98.00, 146.83, 261.63, 293.66, 392.00],    // G6sus
    ]
    let chordLen = 6.0
    let n = Int(duration * SR)
    var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
    var phases = [Double](repeating: 0, count: 10)
    var lpL: Float = 0, lpR: Float = 0
    for i in 0..<n {
        let t = Double(i) / SR
        let idx = Int(t / chordLen)
        let local = t - Double(idx) * chordLen
        let cur = chords[idx % chords.count], prev = chords[(idx + chords.count - 1) % chords.count]
        let xf = min(1, local / 1.6)   // crossfade between chords
        var vl: Double = 0, vr: Double = 0
        for (k, f) in cur.enumerated() {
            let fPrev = prev[k]
            let freq = fPrev + (f - fPrev) * (xf * xf * (3 - 2 * xf))
            for (d, side) in [(0.997, 0), (1.003, 1)] {   // slight detune left/right for width
                let pi = k * 2 + side
                phases[pi] += 2 * .pi * freq * d / SR
                let wobble = 1 + 0.08 * sin(2 * .pi * 0.11 * t + Double(k))
                let v = sin(phases[pi]) * 0.6 + sin(phases[pi] * 2) * 0.12
                if side == 0 { vl += v * wobble } else { vr += v * wobble }
            }
        }
        lpL += 0.05 * (Float(vl) - lpL)
        lpR += 0.05 * (Float(vr) - lpR)
        l[i] = lpL * 0.11
        r[i] = lpR * 0.11
    }
    return (l, r)
}

func loadMono(_ url: URL) -> [Float] {
    guard let file = try? AVAudioFile(forReading: url),
          let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SR, channels: 1, interleaved: false),
          let converter = AVAudioConverter(from: file.processingFormat, to: target),
          let inBuf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return [] }
    try? file.read(into: inBuf)
    let outCap = AVAudioFrameCount(Double(file.length) * SR / file.processingFormat.sampleRate + 1024)
    guard let outBuf = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: outCap) else { return [] }
    var fed = false
    converter.convert(to: outBuf, error: nil) { _, status in
        if fed { status.pointee = .endOfStream; return nil }
        fed = true; status.pointee = .haveData; return inBuf
    }
    let samples = Array(UnsafeBufferPointer(start: outBuf.floatChannelData![0], count: Int(outBuf.frameLength)))
    let peak = samples.map { abs($0) }.max() ?? 1
    return samples.map { $0 / max(peak, 0.001) * 0.82 }   // normalize narration level
}

struct VoiceClip { let url: URL; let start: Double }
struct Cue { let name: String; let time: Double }

/// Builds the soundtrack and writes it as AAC.
func renderSoundtrack(duration: Double, voices: [VoiceClip], cues: [Cue], to url: URL) throws {
    var mix = Mix(duration: duration)

    // Narration, with the music ducked underneath.
    var duck = [Float](repeating: 1, count: mix.count)
    for v in voices {
        let s = loadMono(v.url)
        mix.add(s, at: v.start, gain: 1.0)
        let a = Int((v.start - 0.25) * SR), b = Int((v.start + Double(s.count) / SR + 0.35) * SR)
        for i in max(0, a)..<min(mix.count, b) { duck[i] = 0.42 }
    }
    // Smooth the ducking curve so the music glides down and back up.
    var smooth: Float = 1
    for i in 0..<duck.count { smooth += (duck[i] - smooth) * 0.00012; duck[i] = smooth }

    let bed = musicBed(duration: duration)
    for i in 0..<mix.count {
        let t = Double(i) / SR
        let fade = Float(min(1, t / 2.5, (duration - t) / 3.0))
        mix.left[i] += bed.l[i] * duck[i] * fade
        mix.right[i] += bed.r[i] * duck[i] * fade
    }

    for c in cues {
        let (s, g) = sfx(c.name)
        mix.add(s, at: c.time, gain: g, pan: c.name == "key" ? Float.random(in: -0.15...0.15) : 0)
    }

    // Gentle limiter.
    for i in 0..<mix.count {
        mix.left[i] = tanhf(mix.left[i] * 1.1) * 0.95
        mix.right[i] = tanhf(mix.right[i] * 1.1) * 0.95
    }

    try? FileManager.default.removeItem(at: url)
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: SR,
                                   AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000]
    let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SR, channels: 2, interleaved: false)!
    let chunk = 48_000
    var pos = 0
    while pos < mix.count {
        let n = min(chunk, mix.count - pos)
        let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n))!
        buf.frameLength = AVAudioFrameCount(n)
        for i in 0..<n {
            buf.floatChannelData![0][i] = mix.left[pos + i]
            buf.floatChannelData![1][i] = mix.right[pos + i]
        }
        try file.write(from: buf)
        pos += n
    }
}

/// Puts the silent video and the soundtrack together without re-encoding the video.
func mux(video: URL, audio: URL, to out: URL) async throws {
    let comp = AVMutableComposition()
    let v = AVURLAsset(url: video), a = AVURLAsset(url: audio)
    let vDur = try await v.load(.duration)
    let vTrack = try await v.loadTracks(withMediaType: .video)[0]
    let aTrack = try await a.loadTracks(withMediaType: .audio)[0]
    let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try cv.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)
    let aDur = try await a.load(.duration)
    let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try ca.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(vDur, aDur)), of: aTrack, at: .zero)
    try? FileManager.default.removeItem(at: out)
    let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough)!
    export.outputURL = out
    export.outputFileType = .mp4
    export.shouldOptimizeForNetworkUse = true
    await export.export()
    if let e = export.error { throw e }
}
