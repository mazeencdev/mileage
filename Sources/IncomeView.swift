import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct IncomeView: View {
    @EnvironmentObject var store: Store
    @Environment(\.compact) private var compact
    @Environment(\.uiScale) private var sc
    @State private var drafts: [StubDraft] = []
    @State private var reviewing = false
    @State private var hovered: PayStub.ID?

    var body: some View {
        Page(title: "Income", subtitle: "What you earn, what you keep, and what you save.") {
            AdaptiveStack {
                paycheck
                summary.frame(maxWidth: compact ? .infinity : 300 * sc)
            }
            stubs
            Card {
                Eyebrow("Savings")
                LineRow(label: "Save each month") { NumberField(value: $store.data.savingsPerMonth, prefix: "$") }
                LineRow(label: "Savings rate", value: (store.data.savingsPerMonth / max(store.monthlyIncome, 1)).pct,
                        divider: false, color: Theme.gray)
            }
            HStack(spacing: 6) {
                Text("Your data is stored on this Mac only.").foregroundStyle(Theme.dim)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Store.fileURL]) }
                    .buttonStyle(.plain).foregroundStyle(Theme.blue)
            }
            .appFont(11)
        }
        .sheet(isPresented: $reviewing) {
            ReviewStubsSheet(drafts: $drafts) { confirmed in
                store.data.payStubs.append(contentsOf: confirmed)
                reviewing = false
            } cancel: { reviewing = false }
        }
    }

    var paycheck: some View {
        Card {
            Eyebrow("Paycheck")
            LineRow(label: "Take-home based on", detail: store.data.incomeSource == .auto ? "Uses bank deposits, then pay stubs, then what you type" : nil) {
                Picker("", selection: $store.data.incomeSource) {
                    ForEach(IncomeSource.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            if store.effectiveIncomeSource == .manual {
                LineRow(label: "Take-home per paycheck", detail: "What lands in your account") {
                    NumberField(value: $store.data.payAmount, prefix: "$")
                }
            } else {
                LineRow(label: "Take-home per paycheck", value: store.netPerCheck.money, detail: store.incomeSourceNote)
            }
            if store.usingStubs || (!store.data.payStubs.isEmpty && store.data.incomeSource != .manual) {
                LineRow(label: "Gross per paycheck", value: (store.grossPerCheck ?? 0).money,
                        detail: "From your pay stubs", color: Theme.gray)
            } else {
                LineRow(label: "Gross per paycheck", detail: "Before taxes — optional") {
                    NumberField(value: $store.data.grossPayAmount, prefix: "$")
                }
            }
            if store.effectiveIncomeSource == .bank, let f = store.detectedPayFrequency {
                LineRow(label: "Paid", value: f.label, detail: "Worked out from your deposit dates", divider: false, color: Theme.gray)
            } else {
                LineRow(label: "Paid", divider: false) {
                    Picker("", selection: $store.data.payFrequency) {
                        ForEach(PayFrequency.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
        }
    }

    var summary: some View {
        Card {
            Eyebrow("Per month")
            Metric(label: "Take-home", value: store.monthlyIncome.money0, color: Theme.blue)
            if let g = store.monthlyGross {
                Metric(label: "Gross", value: g.money0,
                       note: store.deductionRate.map { "\($0.pct) goes to taxes & deductions" })
            }
            Rectangle().fill(Theme.line).sFrame(height: 1)
            Metric(label: "Spending money / week", value: store.weeklyAllowance.money0,
                   note: "after \(store.monthlyBills.money0) bills and \(store.data.savingsPerMonth.money0) savings",
                   color: store.weeklyAllowance < 0 ? Theme.bad : Theme.text)
        }
    }

    var stubs: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow("Pay stubs")
                    Text("Download pay stubs as PDFs from your payroll site (iSolved, ADP, Paychex…), then import them here.")
                        .appFont(12).foregroundStyle(Theme.gray)
                }
                Spacer()
                Button("Add manually") {
                    drafts = [StubDraft(source: "Manual entry", payDate: Date(), gross: 0, net: 0, foundGross: true, foundNet: true)]
                    reviewing = true
                }
                .buttonStyle(SubtleButtonStyle())
                Button("Import PDFs") { importPDFs() }.buttonStyle(PrimaryButtonStyle())
            }

            if !store.data.payStubs.isEmpty {
                VStack(spacing: 0) {
                    HStack {
                        Text("Pay date").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Gross").sFrame(width: 100, alignment: .trailing)
                        Text("Net").sFrame(width: 100, alignment: .trailing)
                        Text("Kept").sFrame(width: 60, alignment: .trailing)
                        Spacer().sFrame(width: 22)
                    }
                    .appFont(11).foregroundStyle(Theme.dim).sPadding(.horizontal, 10).sPadding(.bottom, 6)
                    ForEach(store.stubsNewestFirst) { s in
                        HStack {
                            Text(s.payDate.formatted(date: .abbreviated, time: .omitted))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(s.gross.money).foregroundStyle(Theme.gray).sFrame(width: 100, alignment: .trailing)
                            Text(s.net.money).sFrame(width: 100, alignment: .trailing)
                            Text(s.gross > 0 ? (s.net / s.gross).pct : "—").foregroundStyle(Theme.dim)
                                .sFrame(width: 60, alignment: .trailing)
                            IconButton(systemName: "xmark", help: "Remove") {
                                store.data.payStubs.removeAll { $0.id == s.id }
                            }
                            .opacity(hovered == s.id ? 1 : 0)
                        }
                        .appFont(13, mono: true)
                        .sPadding(.horizontal, 10).sPadding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(hovered == s.id ? Theme.field.opacity(0.4) : .clear))
                        .onHover { hovered = $0 ? s.id : (hovered == s.id ? nil : hovered) }
                    }
                }
            }
        }
    }

    func importPDFs() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.message = "Choose one or more pay stub PDFs"
        guard panel.runModal() == .OK else { return }
        drafts = panel.urls.map(PayStubParser.read)
        reviewing = !drafts.isEmpty
    }
}

struct ReviewStubsSheet: View {
    @Binding var drafts: [StubDraft]
    var save: ([PayStub]) -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Check your pay stubs").appFont(20, .semibold)
                Text("Fix anything that doesn't match your stub, then save.")
                    .appFont(12).foregroundStyle(Theme.gray)
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach($drafts) { $d in
                        Card(padding: 14) {
                            HStack {
                                Text(d.source).appFont(12, .medium).lineLimit(1)
                                Spacer()
                                IconButton(systemName: "xmark", help: "Skip this one") {
                                    drafts.removeAll { $0.id == d.id }
                                }
                            }
                            HStack(spacing: 14) {
                                labeled("Pay date") {
                                    DatePicker("", selection: $d.payDate, displayedComponents: .date)
                                        .labelsHidden().datePickerStyle(.field)
                                }
                                labeled("Gross") { NumberField(value: $d.gross, prefix: "$") }
                                labeled("Net (take-home)") { NumberField(value: $d.net, prefix: "$") }
                            }
                            if let warning = warning(d) {
                                Text(warning).appFont(11).foregroundStyle(Theme.warn)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 360)
            HStack {
                Spacer()
                Button("Cancel", action: cancel).buttonStyle(SubtleButtonStyle())
                Button("Save \(validCount) stub\(validCount == 1 ? "" : "s")") {
                    save(drafts.filter { $0.net > 0 }.map {
                        PayStub(payDate: $0.payDate, gross: $0.gross, net: $0.net, source: $0.source)
                    })
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(validCount == 0)
            }
        }
        .sPadding(24)
        .sFrame(width: 560)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
    }

    var validCount: Int { drafts.filter { $0.net > 0 }.count }

    func warning(_ d: StubDraft) -> String? {
        if !d.foundGross || !d.foundNet {
            return "Couldn't read \(!d.foundGross && !d.foundNet ? "gross or net" : (!d.foundGross ? "gross" : "net")) pay from this file — please type it in."
        }
        if d.gross > 0 && d.net > d.gross { return "Net is higher than gross — these may be swapped." }
        return nil
    }

    func labeled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(11).foregroundStyle(Theme.dim)
            content()
        }
    }
}
