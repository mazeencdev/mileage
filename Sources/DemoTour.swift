import SwiftUI
import Combine
import QuartzCore

/// A scripted walkthrough of the real app, used to record the demo video (see tools/make_demo_video.sh).
/// Only runs when launched with MILEAGE_DEMO_TOUR=1 — normal use never touches it.
///
/// The tour runs in slow motion (Motion.slowdown) while DemoCapture records the window, and every
/// timestamp it logs is in *video* time, so the compositor can line up captions, narration and sound effects.
final class DemoTour: ObservableObject {
    static let shared = DemoTour()
    static var isEnabled: Bool { ProcessInfo.processInfo.environment["MILEAGE_DEMO_TOUR"] == "1" }

    @Published var page: Tab?
    @Published var draftAmount = ""
    @Published var draftCategory = ""
    @Published var draftNote = ""
    let submitExpense = PassthroughSubject<Void, Never>()

    private var marks: [[String: Any]] = []
    private var cues: [[String: Any]] = []
    private var activity: NSObjectProtocol?
    private var captureStart: CFTimeInterval = 0
    private var segmentStart: CFTimeInterval = 0

    /// Seconds of narration per segment (video time), so each segment lasts long enough.
    private lazy var narration: [String: Double] = {
        guard let json = ProcessInfo.processInfo.environment["MILEAGE_DEMO_NARRATION"],
              let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Double] else { return [:] }
        return dict
    }()

    /// Current time in the finished video.
    private var videoTime: Double { (CACurrentMediaTime() - captureStart) / Motion.slowdown }

    @MainActor
    func run(store: Store) async {
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                         reason: "Recording demo")
        try? await Task.sleep(nanoseconds: 1_500_000_000)   // let the window settle (real time)
        guard DemoCapture.shared.start() else { NSApp.terminate(nil); return }
        captureStart = DemoCapture.shared.firstFrameTime
        await wait(0.6)

        segment("overview")
        await wait(2.0)
        await hold(min: 5.5)

        segment("expenses", page: .expenses)
        await wait(1.3)
        draftCategory = "Dining Out"
        cue("select")
        await wait(0.4)
        await type("18.40", into: \.draftAmount)
        await wait(0.3)
        await type("Tacos with Jordan", into: \.draftNote, speed: 0.055)
        await wait(0.45)
        cue("submit")
        submitExpense.send()
        await hold(min: 5.5)

        segment("weekly", page: .weekly)
        await wait(1.6)
        cue("sparkle")
        withAnimation(.soft) { store.suggestWeeklyLimits() }
        await hold(min: 4.5)

        segment("bank", page: .bank)
        await hold(min: 4.0)

        segment("income", page: .income)
        await hold(min: 3.5)

        segment("car", page: .car)
        await wait(2.2)
        let from = store.data.carPlan.price, to = 20000.0
        let steps = 28
        for i in 1...steps {
            let t = Double(i) / Double(steps)
            let eased = 1 - pow(1 - t, 3)
            let price = ((from + (to - from) * eased) / 250).rounded() * 250
            withAnimation(.soft) { store.data.carPlan.price = price }
            if i % 3 == 0 { cue("tick") }
            await wait(0.07)
        }
        cue("success")
        await wait(2.0)
        cue("select")
        withAnimation(.soft) { store.data.carPlan.termMonths = 48 }
        await wait(1.8)
        cue("coin")
        withAnimation(.soft) { store.data.carFund.saved += 400 }
        await hold(min: 9.5)

        segment("finale", page: .overview)
        await hold(min: 4.0)

        marks.append(["name": "end", "t": videoTime])
        let frames = await DemoCapture.shared.stop()
        marks.append(["name": "frames", "t": Double(frames)])
        marks.append(["name": "grabMs", "t": DemoCapture.shared.averageGrabMilliseconds])
        writeLog()
        NSApp.terminate(nil)
    }

    // MARK: Helpers (all durations are in video seconds)

    private func segment(_ name: String, page tab: Tab? = nil) {
        if let tab { page = tab; cue("nav") }
        segmentStart = CACurrentMediaTime()
        marks.append(["name": name, "t": videoTime])
    }

    /// Waits until the segment has lasted `min` seconds and its narration has finished.
    private func hold(min: Double) async {
        let current = marks.last?["name"] as? String ?? ""
        let needed = Swift.max(min, (narration[current] ?? 0) + 0.9)
        let elapsed = (CACurrentMediaTime() - segmentStart) / Motion.slowdown
        if needed > elapsed { await wait(needed - elapsed) }
    }

    private func cue(_ name: String) { cues.append(["name": name, "t": videoTime]) }

    @MainActor
    private func type(_ text: String, into field: ReferenceWritableKeyPath<DemoTour, String>, speed: Double = 0.11) async {
        self[keyPath: field] = ""
        for ch in text {
            self[keyPath: field].append(ch)
            cue("key")
            await wait(speed)
        }
    }

    private func wait(_ videoSeconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(videoSeconds * Motion.slowdown * 1_000_000_000))
    }

    private func writeLog() {
        guard let path = ProcessInfo.processInfo.environment["MILEAGE_DEMO_LOG"],
              let data = try? JSONSerialization.data(withJSONObject: ["marks": marks, "cues": cues],
                                                     options: .prettyPrinted) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
    }
}
