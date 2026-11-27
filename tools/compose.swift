// Turns the raw window recording into a polished 1080p demo video:
// dark backdrop, framed window with shadow, timed captions, title and end cards.
// Usage: compose <raw.mov> <tour-log.json> <out.mp4> <narration-dir> [footer text]
// Built by tools/make_demo_video.sh together with the app's Theme/Logo sources.
import SwiftUI
import AVFoundation
import VideoToolbox

let W = 1920, H = 1080, FPS = 60.0
let args = CommandLine.arguments
let rawURL = URL(fileURLWithPath: args[1])
let tourLog = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [String: Any]
let marks = tourLog["marks"] as! [[String: Any]]
let cueList = (tourLog["cues"] as? [[String: Any]] ?? []).map { Cue(name: $0["name"] as! String, time: $0["t"] as! Double) }
let outURL = URL(fileURLWithPath: args[3])
let voiceDir = URL(fileURLWithPath: args[4])
let footer = args.count > 5 ? args[5] : "Built with Swift, SwiftUI & Swift Charts"

func voice(_ name: String) -> URL { voiceDir.appendingPathComponent("\(name).aiff") }
func voiceDuration(_ name: String) -> Double {
    guard let f = try? AVAudioFile(forReading: voice(name)) else { return 0 }
    return Double(f.length) / f.processingFormat.sampleRate
}

func markTime(_ name: String) -> Double {
    marks.first { $0["name"] as? String == name }!["t"] as! Double
}

struct Segment { let mark: String; let number: String; let label: String; let title: String; let subtitle: String }
let segments = [
    Segment(mark: "overview", number: "01", label: "OVERVIEW", title: "Your week at a glance",
            subtitle: "See exactly what's left to spend, with insights that update as you go."),
    Segment(mark: "expenses", number: "02", label: "EXPENSES", title: "Log spending in seconds",
            subtitle: "Type it in — or let bank sync bring every purchase in automatically."),
    Segment(mark: "weekly", number: "03", label: "WEEKLY BUDGET", title: "A budget that splits itself",
            subtitle: "One click divides your weekly money based on how you actually spend."),
    Segment(mark: "bank", number: "04", label: "BANK SYNC", title: "Read-only bank connection",
            subtitle: "Balances, transactions and paychecks via SimpleFIN. The key stays in your Keychain."),
    Segment(mark: "income", number: "05", label: "INCOME", title: "Paychecks, understood",
            subtitle: "Take-home, gross and pay schedule worked out from deposits and pay stubs."),
    Segment(mark: "car", number: "06", label: "SECOND CAR", title: "Can I afford a second car?",
            subtitle: "Change the price and watch the real monthly cost and verdict update live."),
    Segment(mark: "finale", number: "07", label: "MILEAGE", title: "Everything in one place",
            subtitle: "A native macOS app, plus a menu bar item and desktop widget."),
]

// MARK: - Pre-rendered artwork (SwiftUI → CGImage)

@MainActor func render<V: View>(_ v: V, _ size: CGSize) -> CGImage {
    let r = ImageRenderer(content: v.frame(width: size.width, height: size.height))
    r.scale = 1
    return r.cgImage!
}

struct CaptionView: View {
    let s: Segment
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(s.number).foregroundStyle(Theme.blue)
                Rectangle().fill(Theme.blue.opacity(0.5)).frame(width: 18, height: 1.5)
                Text(s.label).foregroundStyle(Theme.gray)
            }
            .font(.system(size: 15, weight: .semibold)).tracking(2)
            Text(s.title).font(.system(size: 38, weight: .semibold)).foregroundStyle(Theme.text)
            Text(s.subtitle).font(.system(size: 20)).foregroundStyle(Theme.gray)
        }
        .frame(maxWidth: .infinity)
    }
}

struct TitleCard: View {
    var body: some View {
        VStack(spacing: 28) {
            LogoMark(size: 190, detailed: true)
                .shadow(color: Theme.blue.opacity(0.25), radius: 40)
            VStack(spacing: 12) {
                Text(Brand.name).font(.system(size: 84, weight: .semibold, design: .rounded)).foregroundStyle(Theme.text)
                Text(Brand.tagline).font(.system(size: 28)).foregroundStyle(Theme.blue)
            }
            Text("Personal finance & budgeting for macOS")
                .font(.system(size: 19, weight: .medium)).tracking(1).foregroundStyle(Theme.gray)
        }
    }
}

struct EndCard: View {
    let footer: String
    var body: some View {
        VStack(spacing: 26) {
            LogoMark(size: 130, detailed: true)
            VStack(spacing: 10) {
                Text(Brand.name).font(.system(size: 64, weight: .semibold, design: .rounded)).foregroundStyle(Theme.text)
                Text(Brand.tagline).font(.system(size: 24)).foregroundStyle(Theme.blue)
            }
            HStack(spacing: 14) {
                ForEach(["Expense tracking", "Weekly budgets", "Bank sync", "Car planner"], id: \.self) { t in
                    Text(t).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.gray)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().stroke(Color.white.opacity(0.08)))
                }
            }
            Text(footer).font(.system(size: 17)).foregroundStyle(Theme.dim)
        }
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x07090C), Color(hex: 0x0E131B)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.blue.opacity(0.13), .clear], center: UnitPoint(x: 0.5, y: 0.42),
                           startRadius: 0, endRadius: 900)
            RadialGradient(colors: [Color(hex: 0x6E7BFF).opacity(0.06), .clear], center: UnitPoint(x: 0.85, y: 0.95),
                           startRadius: 0, endRadius: 600)
        }
    }
}

// MARK: - Drawing helpers

func ease(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
/// 0→1 over [a, a+d], then 1→0 over [b-d, b].
func window(_ t: Double, _ a: Double, _ b: Double, _ d: Double = 0.45) -> Double {
    min(ease((t - a) / d), ease((b - t) / d))
}

func drawImage(_ ctx: CGContext, _ img: CGImage, center: CGPoint, scale: CGFloat = 1, alpha: Double, dy: CGFloat = 0) {
    guard alpha > 0.001 else { return }
    let w = CGFloat(img.width) * scale, h = CGFloat(img.height) * scale
    ctx.saveGState()
    ctx.setAlpha(alpha)
    // CG's origin is bottom-left; callers pass top-left-based coordinates.
    ctx.draw(img, in: CGRect(x: center.x - w / 2, y: CGFloat(H) - center.y - h / 2 - dy, width: w, height: h))
    ctx.restoreGState()
}

@MainActor func run() async throws {
    let backdrop = render(Backdrop(), CGSize(width: W, height: H))
    let titleCard = render(TitleCard(), CGSize(width: 1200, height: 640))
    let endCard = render(EndCard(footer: footer), CGSize(width: 1400, height: 600))
    let captions = segments.map { render(CaptionView(s: $0), CGSize(width: 1600, height: 140)) }

    // Timeline
    let overlap = 0.6
    let intro = max(3.2, 0.7 + voiceDuration("intro") + 0.9)
    let rawStart = markTime("overview") - 0.4
    let rawEnd = markTime("end")
    let appDuration = rawEnd - rawStart
    let outroStart = intro - overlap + appDuration - overlap
    let total = outroStart + max(4.2, 0.9 + voiceDuration("outro") + 2.6)
    let toOutput = { (raw: Double) in intro - overlap + (raw - rawStart) }
    let segStarts = segments.map { markTime($0.mark) }

    // Reader
    let asset = AVURLAsset(url: rawURL)
    let track = try await asset.loadTracks(withMediaType: .video)[0]
    let reader = try AVAssetReader(asset: asset)
    let readerOut = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(readerOut)
    reader.startReading()
    var current: CGImage?
    var pending: (Double, CGImage)?
    func nextFrame() -> (Double, CGImage)? {
        guard let sb = readerOut.copyNextSampleBuffer(), let pb = CMSampleBufferGetImageBuffer(sb) else { return nil }
        var img: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pb, options: nil, imageOut: &img)
        return img.map { (CMSampleBufferGetPresentationTimeStamp(sb).seconds, $0) }
    }
    func frame(at rawT: Double) -> CGImage? {
        if pending == nil { pending = nextFrame() }
        while let p = pending, p.0 <= rawT {
            current = p.1
            pending = nextFrame()
        }
        return current ?? pending?.1
    }

    // Writer
    try? FileManager.default.removeItem(at: outURL)
    let silentURL = outURL.deletingPathExtension().appendingPathExtension("silent.mp4")
    try? FileManager.default.removeItem(at: silentURL)
    let writer = try AVAssetWriter(outputURL: silentURL, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000, AVVideoMaxKeyFrameIntervalKey: 120,
                                          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    // Window placement (top-left coordinates)
    let winW: CGFloat = 1344, winH: CGFloat = 840
    let winTop: CGFloat = 54
    let radius: CGFloat = 13
    let frames = Int(total * FPS)

    for i in 0..<frames {
        let t = Double(i) / FPS
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
        var pbOut: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pbOut)
        let pb = pbOut!
        CVPixelBufferLockBaseAddress(pb, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: W, height: H, bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(backdrop, in: CGRect(x: 0, y: 0, width: W, height: H))

        // Title card
        let titleAlpha = min(ease(t / 0.8), ease((intro - t) / 0.6))
        drawImage(ctx, titleCard, center: CGPoint(x: 960, y: 520), scale: 0.96 + 0.04 * ease(t / 1.6),
                  alpha: titleAlpha)

        // App window
        let appT = t - (intro - overlap)
        let appAlpha = min(ease(appT / overlap), ease((outroStart + overlap - t) / overlap))
        if appAlpha > 0.001, let img = frame(at: rawStart + max(0, min(appDuration, appT))) {
            let progress = max(0, min(1, appT / appDuration))
            let zoom = CGFloat(0.975 + 0.025 * ease(min(1, appT / 1.2)) + 0.012 * progress)   // settle in, then a slow drift
            let w: CGFloat = winW * zoom, h: CGFloat = winH * zoom
            let top: CGFloat = winTop + (winH - h) / 2
            let rect = CGRect(x: (CGFloat(W) - w) / 2, y: CGFloat(H) - top - h, width: w, height: h)
            ctx.saveGState()
            ctx.setAlpha(appAlpha)
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 60, color: CGColor(gray: 0, alpha: 0.65))
            ctx.addPath(path); ctx.setFillColor(CGColor(gray: 0.05, alpha: 1)); ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.addPath(path); ctx.clip()
            ctx.draw(img, in: rect)
            ctx.resetClip()
            // Window buttons (they live outside the captured content view).
            let k = w / 1440
            for (j, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
                let c = CGPoint(x: rect.minX + (14 + 23 * CGFloat(j)) * k, y: rect.maxY - 14 * k)
                ctx.setFillColor(CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                                         blue: CGFloat(hex & 255) / 255, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: c.x - 6 * k, y: c.y - 6 * k, width: 12 * k, height: 12 * k))
            }
            ctx.addPath(path); ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.09)); ctx.setLineWidth(1); ctx.strokePath()
            ctx.restoreGState()

            // Captions
            let rawNow = rawStart + appT
            for (j, img) in captions.enumerated() {
                let a = segStarts[j] + 0.25
                let b = j + 1 < segStarts.count ? segStarts[j + 1] : rawEnd
                let alpha = window(rawNow, a, b) * appAlpha
                let rise = CGFloat(1 - ease((rawNow - a) / 0.5)) * 10
                drawImage(ctx, img, center: CGPoint(x: 960, y: 985), alpha: alpha, dy: -rise)
            }
        }

        // End card
        let endAlpha = ease((t - outroStart - overlap * 0.5) / 0.8)
        drawImage(ctx, endCard, center: CGPoint(x: 960, y: 540), scale: 0.97 + 0.03 * ease((t - outroStart) / 1.5),
                  alpha: endAlpha)

        // Fade from/to black at the very ends.
        let black = max(1 - ease(t / 0.5), ease((t - (total - 0.6)) / 0.6))
        if black > 0 {
            ctx.setFillColor(CGColor(gray: 0, alpha: black)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(FPS)))
        if i % 300 == 0 { print("frame \(i)/\(frames)") }
    }
    input.markAsFinished()
    await writer.finishWriting()

    // Soundtrack: narration per section, sound cues, whooshes on the card transitions.
    var voices = [VoiceClip(url: voice("intro"), start: 0.7)]
    for seg in segments { voices.append(VoiceClip(url: voice(seg.mark), start: toOutput(markTime(seg.mark)) + 0.35)) }
    voices.append(VoiceClip(url: voice("outro"), start: outroStart + 0.9))
    voices = voices.filter { FileManager.default.fileExists(atPath: $0.url.path) }   // narration is optional
    var cues = cueList.filter { $0.time >= rawStart && $0.time <= rawEnd }.map { Cue(name: $0.name, time: toOutput($0.time)) }
    cues.append(Cue(name: "whoosh", time: intro - overlap - 0.5))
    cues.append(Cue(name: "whoosh", time: outroStart - 0.2))
    cues.append(Cue(name: "success", time: outroStart + 0.5))
    let audioURL = outURL.deletingPathExtension().appendingPathExtension("m4a")
    try renderSoundtrack(duration: total, voices: voices, cues: cues, to: audioURL)
    try await mux(video: silentURL, audio: audioURL, to: outURL)
    try? FileManager.default.removeItem(at: silentURL)
    try? FileManager.default.removeItem(at: audioURL)
    print("wrote \(outURL.path) — \(String(format: "%.1f", total))s")
}

let done = DispatchSemaphore(value: 0)
Task { @MainActor in
    do { try await run() } catch { print("error: \(error)") }
    done.signal()
}
while done.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
