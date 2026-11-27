import SwiftUI
import AppKit

/// Shared sync state so the sidebar, launch auto-sync and the Bank page agree.
final class BankSync: ObservableObject {
    static let shared = BankSync()
    @Published var busy = false
    @Published var error: String?
    @Published var warnings: [String] = []

    @MainActor
    func run(_ store: Store, _ work: @escaping () async throws -> [String]) async {
        guard !busy else { return }
        busy = true; error = nil
        do { warnings = try await work() }
        catch { self.error = error.localizedDescription }
        busy = false
    }
}

struct BankView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sync: BankSync
    @State private var token = ""

    var body: some View {
        Page(title: "Bank", subtitle: "Pull your spending and paychecks in automatically — read-only, through SimpleFIN.") {
            if store.bankIsLinked { connected } else { setup }
            if let e = sync.error {
                Text(e).appFont(12).foregroundStyle(Theme.bad)
            }
            ForEach(sync.warnings, id: \.self) { w in
                Text(w).appFont(12).foregroundStyle(Theme.warn)
            }
        }
    }

    // MARK: Not connected

    var setup: some View {
        VStack(spacing: 14) {
            Card(padding: 24) {
                Eyebrow("Connect your bank")
                step(1, "Create a SimpleFIN Bridge account", "About $15/year. Check your bank is supported first.") {
                    Button("Open SimpleFIN Bridge") {
                        NSWorkspace.shared.open(URL(string: "https://bridge.simplefin.org")!)
                    }
                    .buttonStyle(SubtleButtonStyle())
                }
                step(2, "Link your bank there", "You sign in to your bank on SimpleFIN's site — never in this app.") { EmptyView() }
                step(3, "Make a setup token and paste it below", "In SimpleFIN Bridge: Apps → New connection. The token works once.") { EmptyView() }

                HStack(spacing: 10) {
                    PlainField(placeholder: "Paste setup token", text: $token)
                        .onSubmit(connect)
                    Button(sync.busy ? "Connecting…" : "Connect", action: connect)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty || sync.busy)
                }
                .sPadding(.top, 6)
            }
            Card {
                Eyebrow("Good to know")
                bullet("Read-only. Nothing in this app can move money.")
                bullet("The connection key is kept in your Mac's Keychain, not in the app's data file.")
                bullet("Banks only see take-home pay. For gross pay, import pay stubs on the Income page or type it in.")
                bullet("Pulls the last ~45 days on first sync, then keeps up from there.")
            }
        }
    }

    func step<Trailing: View>(_ n: Int, _ title: String, _ detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .appFont(12, .semibold)
                .foregroundStyle(Theme.blue)
                .sFrame(width: 22, height: 22)
                .background(Circle().fill(Theme.blueDim))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(13, .medium)
                Text(detail).appFont(12).foregroundStyle(Theme.gray)
            }
            Spacer()
            trailing()
        }
        .sPadding(.vertical, 4)
    }

    func bullet(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Theme.dim).sFrame(width: 4, height: 4).sPadding(.top, 6)
            Text(s).appFont(12).foregroundStyle(Theme.gray)
        }
    }

    func connect() {
        let t = token
        Task {
            await sync.run(store) {
                try await store.connectBank(setupToken: t)
                return []
            }
            if sync.error == nil { token = "" }
        }
    }

    // MARK: Connected

    var connected: some View {
        VStack(spacing: 14) {
            Card {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle().fill(Theme.blue).sFrame(width: 7, height: 7)
                            Text("Connected").appFont(13, .semibold)
                        }
                        Text(store.data.bankLastSync.map { "Last synced \($0.formatted(.relative(presentation: .named)))" } ?? "Not synced yet")
                            .appFont(12).foregroundStyle(Theme.gray)
                    }
                    Spacer()
                    Button(sync.busy ? "Syncing…" : "Sync now") {
                        Task { await sync.run(store) { try await store.syncBank() } }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(sync.busy)
                }
            }

            Card(padding: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("Accounts").sPadding(12)
                    ForEach($store.data.bankAccounts) { $a in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.name).appFont(13)
                                Text(a.institution).appFont(11).foregroundStyle(Theme.dim)
                            }
                            Spacer()
                            Text(a.balance.money).appFont(13, .medium, mono: true)
                            Toggle("", isOn: $a.included).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                                .help("Count spending from this account")
                        }
                        .sPadding(.horizontal, 12).sPadding(.vertical, 8)
                    }
                    Text("Switch off accounts you don't spend from (like savings) so transfers aren't counted.")
                        .appFont(11).foregroundStyle(Theme.dim).sPadding(12)
                }
            }

            Card {
                Eyebrow("Paychecks")
                LineRow(label: "Deposit contains", detail: "Your employer's name as it shows on the deposit — optional") {
                    PlainField(placeholder: "e.g. ACME", text: $store.data.paycheckKeyword).sFrame(width: 160)
                }
                let pays = Array(store.paychecks.prefix(6))
                if pays.isEmpty {
                    Text("No paychecks spotted yet. If your deposits don't say \"payroll\" or \"direct dep\", add your employer's name above.")
                        .appFont(12).foregroundStyle(Theme.gray)
                } else {
                    ForEach(Array(pays.enumerated()), id: \.offset) { i, p in
                        LineRow(label: p.date.formatted(date: .abbreviated, time: .omitted), value: p.amount.money,
                                divider: i < pays.count - 1)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Disconnect bank") { store.disconnectBank() }
                    .buttonStyle(.plain).appFont(12).foregroundStyle(Theme.dim)
                    .help("Removes the connection key. Transactions already imported stay.")
            }
        }
    }
}
