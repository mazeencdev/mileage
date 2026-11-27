import SwiftUI
import AppKit

// MARK: - Shared compact pieces

/// "Left this week" summary used by the menu bar popover and the desktop widget.
struct WeekGlance: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let spent = store.spent(in: store.thisWeek)
        let allowance = store.weeklyAllowance
        let left = allowance - spent
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow("Left this week")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                RollingMoney(value: left, size: 32, color: left < 0 ? Theme.bad : Theme.text)
                Text("of \(allowance.money0)").appFont(12).foregroundStyle(Theme.gray)
            }
            ThinBar(value: spent, total: allowance, height: 5)
            Text(left >= 0 ? "≈ \((left / Double(store.daysLeftInWeek)).money0)/day · \(store.daysLeftInWeek) day\(store.daysLeftInWeek == 1 ? "" : "s") left"
                           : "\((-left).money0) over budget")
                .appFont(11).foregroundStyle(Theme.gray)
        }
    }
}

/// Top categories this week with thin bars.
struct CategoryGlance: View {
    @EnvironmentObject var store: Store
    var limit = 3
    var body: some View {
        let rows = store.data.categories
            .map { ($0.name, store.spent(in: store.thisWeek, category: $0.name), $0.weeklyLimit) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
        if !rows.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(rows), id: \.0) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(r.0).appFont(11).foregroundStyle(Theme.gray)
                            Spacer()
                            Text(r.2 > 0 ? "\(r.1.money0) / \(r.2.money0)" : r.1.money0)
                                .appFont(11, .medium, mono: true)
                        }
                        ThinBar(value: r.1, total: r.2 > 0 ? r.2 : max(r.1, 1), height: 3)
                    }
                }
            }
        }
    }
}

/// Amount + category + add, in one row.
struct QuickAdd: View {
    @EnvironmentObject var store: Store
    @State private var amount = ""
    @State private var category = ""
    @State private var flash = false

    var parsed: Double? {
        let v = Double(amount.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespaces))
        return (v ?? 0) > 0 ? v : nil
    }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Text("$").foregroundStyle(Theme.dim)
                TextField("Spent", text: $amount).textFieldStyle(.plain).onSubmit(add)
            }
            .appFont(13, mono: true)
            .sPadding(.horizontal, 9).sPadding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.blue.opacity(flash ? 0.8 : 0), lineWidth: 1.5))

            Menu {
                ForEach(store.data.categories) { c in Button(c.name) { category = c.name } }
            } label: {
                Text(category.isEmpty ? "Category" : category).appFont(12).lineLimit(1)
            }
            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
            .sPadding(.horizontal, 8).sPadding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))

            Button(action: add) {
                Image(systemName: flash ? "checkmark" : "plus")
                    .appFont(12, .bold)
                    .foregroundStyle(Theme.bg)
                    .sFrame(width: 28, height: 28)
                    .background(Circle().fill(Theme.blue.opacity(parsed == nil ? 0.4 : 1)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .disabled(parsed == nil)
        }
        .onAppear { if category.isEmpty { category = store.data.categories.first?.name ?? "" } }
    }

    func add() {
        guard let v = parsed, !category.isEmpty else { return }
        withAnimation(.soft) {
            store.addTransaction(Transaction(date: Date(), amount: v, category: category, note: ""))
        }
        amount = ""
        withAnimation(.easeOut(duration: 0.15).speed(Motion.speed)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { withAnimation(.easeOut(duration: 0.3).speed(Motion.speed)) { flash = false } }
    }
}

// MARK: - Menu bar

struct MenuBarLabel: View {
    @ObservedObject var store: Store
    var body: some View {
        let left = store.weeklyAllowance - store.spent(in: store.thisWeek)
        HStack(spacing: 4) {
            Image(systemName: "dollarsign.circle")
            Text(left.money0)
        }
    }
}

struct MenuBarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sync: BankSync
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WeekGlance()
            QuickAdd()
            CategoryGlance()
            Rectangle().fill(Theme.line).sFrame(height: 1)
            VStack(spacing: 2) {
                menuButton("Open \(Brand.name)", "macwindow") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                if store.bankIsLinked {
                    menuButton(sync.busy ? "Syncing…" : "Sync bank", "arrow.triangle.2.circlepath") {
                        Task { await sync.run(store) { try await store.syncBank() } }
                    }
                }
                menuButton(store.data.showDesktopWidget ? "Hide desktop widget" : "Show desktop widget", "rectangle.on.rectangle") {
                    store.setDesktopWidget(!store.data.showDesktopWidget)
                }
                menuButton("Quit", "power") { NSApp.terminate(nil) }
            }
        }
        .sPadding(18)
        .sFrame(width: 300)
        .background(Theme.bg)
        .foregroundStyle(Theme.text)
        .preferredColorScheme(.dark)
    }

    func menuButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        HoverRow(title: title, icon: icon, action: action)
    }
}

struct HoverRow: View {
    var title: String
    var icon: String
    var action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).appFont(12).sFrame(width: 16).foregroundStyle(Theme.gray)
                Text(title).appFont(13)
                Spacer()
            }
            .sPadding(.horizontal, 8).sPadding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(hover ? Theme.field : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Desktop widget

struct DesktopWidgetView: View {
    @EnvironmentObject var store: Store
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    LogoMark(size: 14)
                    Text(Brand.name).appFont(11, .semibold).foregroundStyle(Theme.gray)
                }
                Spacer()
                Button { store.setDesktopWidget(false) } label: {
                    Image(systemName: "xmark").appFont(9, .bold).foregroundStyle(Theme.dim)
                }
                .buttonStyle(.plain)
                .opacity(hover ? 1 : 0)
                .help("Hide widget (turn it back on from the menu bar)")
            }
            WeekGlance()
            CategoryGlance()
            QuickAdd()
            if store.data.carFund.target > 0 {
                HStack(spacing: 10) {
                    ProgressRing(progress: store.carFundProgress, lineWidth: 4).sFrame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Car 2 fund").appFont(11).foregroundStyle(Theme.gray)
                        Text("\(store.data.carFund.saved.money0) of \(store.data.carFund.target.money0)")
                            .appFont(12, .medium, mono: true)
                    }
                }
            }
        }
        .sPadding(18)
        .sFrame(width: 280)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.card.opacity(0.94))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(hover ? 0.12 : 0.07)))
        .foregroundStyle(Theme.text)
        .onHover { h in withAnimation(.easeOut(duration: 0.2).speed(Motion.speed)) { hover = h } }
        .preferredColorScheme(.dark)
    }
}

/// A panel that can take typing without bringing the whole app forward.
final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shows the widget on the desktop: behind normal windows, on every Space, draggable.
final class DesktopWidget {
    static let shared = DesktopWidget()
    private var panel: WidgetPanel?

    func setVisible(_ visible: Bool) { visible ? show() : hide() }

    func show() {
        if let panel { panel.orderFront(nil); return }
        let host = NSHostingView(rootView: DesktopWidgetView()
            .environmentObject(Store.shared)
            .environmentObject(BankSync.shared))
        host.sizingOptions = [.intrinsicContentSize]
        let p = WidgetPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.isMovableByWindowBackground = true
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        if !p.setFrameUsingName("BudgetDesktopWidget"), let screen = NSScreen.main?.visibleFrame {
            p.setFrameTopLeftPoint(NSPoint(x: screen.maxX - p.frame.width - 24, y: screen.maxY - 24))
        }
        p.setFrameAutosaveName("BudgetDesktopWidget")
        p.orderFront(nil)
        panel = p
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

extension Store {
    func setDesktopWidget(_ on: Bool) {
        data.showDesktopWidget = on
        DesktopWidget.shared.setVisible(on)
    }
}
