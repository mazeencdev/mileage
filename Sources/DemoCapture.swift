import AppKit
import AVFoundation

/// Records the app's own main window to a video, frame by frame, from inside the app.
/// Used only for the demo video (MILEAGE_DEMO_CAPTURE=<out.mov>) — no screen-recording permission needed,
/// because the app only ever draws its own window.
final class DemoCapture {
    static let shared = DemoCapture()
    static var outputPath: String? { ProcessInfo.processInfo.environment["MILEAGE_DEMO_CAPTURE"] }

    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var timer: Timer?
    private var start: CFTimeInterval = 0
    private(set) var firstFrameTime: CFTimeInterval = 0
    private var frames = 0
    private var captureSize = CGSize.zero
    private(set) var grabTime: Double = 0

    private var window: NSWindow? { NSApp.windows.first(where: { $0.title == Brand.name }) }

    /// Starts recording the main window at `fps`. Returns false if there's no output path or window.
    @MainActor
    func start(videoFPS: Double = 60) -> Bool {
        guard let path = DemoCapture.outputPath, let view = window?.contentView else { return false }
        let scale = Double(ProcessInfo.processInfo.environment["MILEAGE_DEMO_CAPTURE_SCALE"] ?? "1") ?? 1
        let w = Int(view.bounds.width * scale), h = Int(view.bounds.height * scale)
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 50_000_000],
        ])
        input.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        self.writer = writer; self.input = input; self.adaptor = adaptor
        captureSize = CGSize(width: w, height: h)
        start = CACurrentMediaTime()
        firstFrameTime = start
        // In slow motion, grabbing every slowdown/60 s of real time yields 60 frames per video second.
        let t = Timer(timeInterval: Motion.slowdown / videoFPS, repeats: true) { [weak self] _ in self?.grab() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        return true
    }

    private func grab() {
        guard let view = window?.contentView, let input, let adaptor, input.isReadyForMoreMediaData,
              let pool = adaptor.pixelBufferPool,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(captureSize.width),
                                         pixelsHigh: Int(captureSize.height), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return }
        let t0 = CACurrentMediaTime()
        rep.size = view.bounds.size   // draw the view at captureSize pixels
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let cg = rep.cgImage else { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return }
        CVPixelBufferLockBaseAddress(pb, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb),
                            width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb),
                            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb)))
        CVPixelBufferUnlockBaseAddress(pb, [])
        let t = CMTime(seconds: (CACurrentMediaTime() - start) / Motion.slowdown, preferredTimescale: 6000)
        if adaptor.append(pb, withPresentationTime: t) { frames += 1 }
        grabTime += CACurrentMediaTime() - t0
    }

    @MainActor
    var averageGrabMilliseconds: Double { frames > 0 ? grabTime / Double(frames) * 1000 : 0 }

    func stop() async -> Int {
        timer?.invalidate(); timer = nil
        input?.markAsFinished()
        await writer?.finishWriting()
        return frames
    }

    /// Saves one PNG of the window — used to check rendering.
    static func snapshot(to path: String) {
        guard let view = NSApp.windows.first(where: { $0.title == Brand.name })?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
