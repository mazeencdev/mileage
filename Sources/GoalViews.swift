import SwiftUI

struct CarFundCard: View {
    var compactLayout = false
    @Environment(\.compact) private var windowCompact
    @Environment(\.uiScale) private var sc
    var compact: Bool { compactLayout || windowCompact }
    @EnvironmentObject var store: Store
    @State private var addText = ""
    @State private var editing = false
    @State private var bump = false

    var body: some View {
        Card {
            HStack {
                Eyebrow("Car 2 fund")
                Spacer()
                Button(editing ? "Done" : "Edit") { withAnimation(.soft) { editing.toggle() } }
                    .buttonStyle(.plain).appFont(12).foregroundStyle(Theme.blue)
            }
            HStack(spacing: 18) {
                ProgressRing(progress: store.carFundProgress)
                    .sFrame(width: 58, height: 58)
                    .scaleEffect(bump ? 1.08 : 1)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        RollingMoney(value: store.data.carFund.saved, size: 24)
                        Text("of \(store.data.carFund.target.money0)").appFont(13).foregroundStyle(Theme.gray)
                    }
                    Text(store.carFundETA).appFont(12).foregroundStyle(Theme.gray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !compact {
                    Spacer(minLength: 12)
                    addField
                }
            }
            if compact { addField }
            if editing {
                VStack(spacing: 0) {
                    LineRow(label: "Goal", detail: "Usually your down payment") {
                        HStack(spacing: 8) {
                            Button("Use planner's \(store.data.carPlan.downPayment.money0)") {
                                store.data.carFund.target = store.data.carPlan.downPayment
                            }
                            .buttonStyle(.plain).appFont(11).foregroundStyle(Theme.blue)
                            NumberField(value: $store.data.carFund.target, prefix: "$")
                        }
                    }
                    LineRow(label: "Saved so far") { NumberField(value: $store.data.carFund.saved, prefix: "$") }
                    LineRow(label: "Put aside each month", divider: false) {
                        NumberField(value: $store.data.carFund.monthly, prefix: "$")
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    var addField: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Text("$").foregroundStyle(Theme.dim)
                TextField("0", text: $addText).textFieldStyle(.plain).onSubmit(add)
            }
            .appFont(13, mono: true)
            .sPadding(.horizontal, 10).sPadding(.vertical, 6)
            .frame(width: compact ? nil : 80 * sc)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
            Button("Add to fund", action: add).buttonStyle(SubtleButtonStyle())
        }
    }

    func add() {
        let v = Double(addText.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "$", with: "")) ?? 0
        guard v != 0 else { return }
        withAnimation(.soft) { store.data.carFund.saved = max(0, store.data.carFund.saved + v) }
        addText = ""
        withAnimation(.spring(response: 0.25, dampingFraction: 0.5).speed(Motion.speed)) { bump = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation(.soft) { bump = false } }
    }
}

struct InsightsCard: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let items = store.insights
        if !items.isEmpty {
            Card {
                Eyebrow("Insights")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(items) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: i.icon).appFont(12).foregroundStyle(Theme.blue).sFrame(width: 16)
                            Text(i.text).appFont(13).foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
    }
}
