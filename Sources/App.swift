import SwiftUI
import AppKit

@main
struct MileageApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var sync = BankSync.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window(Brand.name, id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(sync)
                .frame(minWidth: 640, idealWidth: 1100, minHeight: 520, idealHeight: 760)
                .preferredColorScheme(.dark)
                .tint(Theme.blue)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 760)

        MenuBarExtra(isInserted: Binding(
            get: { store.data.showMenuBarItem },
            // Only write real changes: the menu bar sets this on every update, which would loop forever.
            set: { if store.data.showMenuBarItem != $0 { store.data.showMenuBarItem = $0 } }
        )) {
            MenuBarView()
                .environmentObject(store)
                .environmentObject(sync)
                .tint(Theme.blue)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if Store.shared.data.showDesktopWidget { DesktopWidget.shared.show() }
        if let snap = ProcessInfo.processInfo.environment["MILEAGE_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { DemoCapture.snapshot(to: snap) }
        }
        // Testing only: MILEAGE_WINDOW=1400x900 opens the main window at that size.
        if let spec = ProcessInfo.processInfo.environment["MILEAGE_WINDOW"] {
            let parts = spec.split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if let w = NSApp.windows.first(where: { $0.title == Brand.name }) {
                        w.setFrame(NSRect(x: 40, y: 40, width: parts[0], height: parts[1]), display: true)
                    }
                }
            }
        }
    }
    /// Keep running for the menu bar item / desktop widget when the main window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let d = Store.shared.data
        return !(d.showMenuBarItem || d.showDesktopWidget)
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case expenses = "Expenses"
    case weekly = "Weekly Budget"
    case bills = "Bills"
    case income = "Income"
    case bank = "Bank"
    case car = "Second Car"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .expenses: return "list.bullet"
        case .weekly: return "calendar"
        case .bills: return "doc.plaintext"
        case .income: return "banknote"
        case .bank: return "building.columns"
        case .car: return "car"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sync: BankSync
    @State private var page: Tab = .overview

    var body: some View {
        GeometryReader { geo in
            let scale = Layout.scale(for: geo.size)
            let collapsed = geo.size.width < Layout.collapseSidebarBelow
            let sidebarWidth = (collapsed ? Sidebar.collapsedWidth : Sidebar.fullWidth) * scale
            let contentWidth = (geo.size.width - sidebarWidth) / scale
            let compact = contentWidth < Layout.compactBelow
            let wide = contentWidth >= Layout.wideFrom

            HStack(spacing: 0) {
                Sidebar(page: $page, collapsed: collapsed)
                Rectangle().fill(Theme.line).frame(width: 1)
                ZStack {
                    Group {
                        switch page {
                        case .overview: OverviewView(go: { page = $0 })
                        case .expenses: ExpensesView()
                        case .weekly: WeeklyBudgetView()
                        case .bills: BillsView()
                        case .income: IncomeView()
                        case .bank: BankView()
                        case .car: CarPlannerView()
                        }
                    }
                    .id(page)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
                }
                .animation(.easeOut(duration: 0.22).speed(Motion.speed), value: page)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.bg)
            }
            .environment(\.uiScale, scale)
            .environment(\.compact, compact)
            .environment(\.wide, wide)
            .animation(.easeOut(duration: 0.2).speed(Motion.speed), value: collapsed)
        }
        .background(Theme.bg)
        .ignoresSafeArea()
        .foregroundStyle(Theme.text)
        .onReceive(DemoTour.shared.$page) { p in
            if let p { withAnimation(.spring(response: 0.35, dampingFraction: 0.82).speed(Motion.speed)) { page = p } }
        }
        .task {
            if DemoTour.isEnabled { await DemoTour.shared.run(store: store); return }
            // Sync on launch if it's been a few hours (SimpleFIN allows a limited number of syncs per day).
            if store.bankIsLinked, (store.data.bankLastSync ?? .distantPast) < Date().addingTimeInterval(-4 * 3600) {
                await sync.run(store) { try await store.syncBank() }
            }
        }
        .sheet(isPresented: Binding(get: { !store.data.setupDone }, set: { _ in })) {
            SetupSheet()
        }
    }
}

struct Sidebar: View {
    static let fullWidth: CGFloat = 210
    static let collapsedWidth: CGFloat = 64

    @EnvironmentObject var store: Store
    @Binding var page: Tab
    var collapsed: Bool
    @State private var hovered: Tab?
    @Namespace private var selection
    @Environment(\.uiScale) private var sc

    var body: some View {
        let spent = store.spent(in: store.thisWeek)
        let left = store.weeklyAllowance - spent
        VStack(alignment: collapsed ? .center : .leading, spacing: 2 * sc) {
            Spacer().frame(height: 50) // room for the window buttons
            Group {
                if collapsed {
                    LogoMark(size: 26 * sc)
                } else {
                    Wordmark(markSize: 24 * sc, textSize: 16 * sc)
                }
            }
            .sPadding(.horizontal, collapsed ? 0 : 10)
            .sPadding(.bottom, 24)

            ForEach(Tab.allCases) { p in
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.82).speed(Motion.speed)) { page = p } } label: {
                    HStack(spacing: 10 * sc) {
                        Image(systemName: p.icon).appFont(collapsed ? 15 : 13).sFrame(width: 18)
                        if !collapsed {
                            Text(p.rawValue).appFont(13, page == p ? .semibold : .regular)
                            Spacer()
                        }
                    }
                    .foregroundStyle(page == p ? Theme.blue : (hovered == p ? Theme.text : Theme.gray))
                    .sPadding(.horizontal, collapsed ? 10 : 12).sPadding(.vertical, collapsed ? 10 : 8)
                    .background {
                        if page == p {
                            RoundedRectangle(cornerRadius: 8 * sc).fill(Theme.blueDim)
                                .matchedGeometryEffect(id: "selection", in: selection)
                        } else if hovered == p {
                            RoundedRectangle(cornerRadius: 8 * sc).fill(Theme.field.opacity(0.6))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(p.rawValue)
                .accessibilityLabel(p.rawValue)
                .onHover { hovered = $0 ? p : (hovered == p ? nil : hovered) }
            }

            Spacer()

            if collapsed {
                ProgressRing(progress: store.weeklyAllowance > 0 ? spent / store.weeklyAllowance : 0,
                             lineWidth: 3, showLabel: false)
                    .sFrame(width: 26, height: 26)
                    .help("\(left.money0) left this week")
                    .sPadding(.bottom, 18)
            } else {
                VStack(alignment: .leading, spacing: 4 * sc) {
                    Text("This week").appFont(11).foregroundStyle(Theme.dim)
                    Text(left.money0 + " left")
                        .appFont(13, .semibold, mono: true)
                        .foregroundStyle(left < 0 ? Theme.bad : Theme.text)
                        .contentTransition(.numericText(value: left))
                        .animation(.soft, value: left)
                    ThinBar(value: spent, total: store.weeklyAllowance, height: 4)
                }
                .sPadding(12)
                .background(RoundedRectangle(cornerRadius: 10 * sc).fill(Theme.card))
                .sPadding(.bottom, 16)
            }
        }
        .sPadding(.horizontal, collapsed ? 8 : 12)
        .frame(width: (collapsed ? Sidebar.collapsedWidth : Sidebar.fullWidth) * sc)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
    }
}

// MARK: - First run

struct SetupSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                LogoMark(size: 52, detailed: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to \(Brand.name)").appFont(24, .semibold)
                    Text(Brand.tagline).appFont(13).foregroundStyle(Theme.blue)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("A few numbers to get started. You can change them any time, or import pay stubs under Income.")
                    .appFont(13).foregroundStyle(Theme.gray)
            }
            Card {
                LineRow(label: "Take-home per paycheck") { NumberField(value: $store.data.payAmount, prefix: "$") }
                LineRow(label: "Gross per paycheck", detail: "Before taxes — optional") { NumberField(value: $store.data.grossPayAmount, prefix: "$") }
                LineRow(label: "Paid") {
                    Picker("", selection: $store.data.payFrequency) {
                        ForEach(PayFrequency.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                LineRow(label: "Save each month", divider: false) { NumberField(value: $store.data.savingsPerMonth, prefix: "$") }
            }
            HStack {
                Text("Next: add rent, car payment and other fixed costs under Bills.").appFont(12).foregroundStyle(Theme.dim)
                Spacer()
                Button("Get started") { store.data.setupDone = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .sPadding(28)
        .sFrame(width: 500)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
    }
}
