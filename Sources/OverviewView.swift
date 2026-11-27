import SwiftUI
import Charts

struct OverviewView: View {
    @EnvironmentObject var store: Store
    @Environment(\.wide) private var wide
    @Environment(\.uiScale) private var sc
    var go: (Tab) -> Void

    var body: some View {
        Page(title: greeting, subtitle: Date().formatted(.dateTime.weekday(.wide).month(.wide).day())) {
            if wide {
                // Fullscreen / big windows: use the width with extra columns instead of enlarging.
                HStack(alignment: .top, spacing: 14 * sc) {
                    hero
                    InsightsCard().frame(width: 400 * sc)
                }
                .fixedSize(horizontal: false, vertical: true)
                metrics
                HStack(alignment: .top, spacing: 14 * sc) {
                    chartCard
                    monthCard
                    CarFundCard(compactLayout: true).frame(width: 360 * sc)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                hero
                metrics
                InsightsCard()
                CarFundCard()
                AdaptiveStack {
                    chartCard
                    monthCard
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var metrics: some View {
        HStack(spacing: 14 * sc) {
            Card {
                Metric(label: "Take-home / month", value: store.monthlyIncome.money0,
                       note: store.monthlyGross.map { "\($0.money0) gross" })
            }
            Card { Metric(label: "Bills / month", value: store.monthlyBills.money0,
                          note: "\(store.monthlyCarBills.money0) is car") }
            Card { Metric(label: "Saving / month", value: store.data.savingsPerMonth.money0) }
            if wide {
                Card { Metric(label: "Spending money / month", value: store.monthlyFree.money0,
                              note: "\(store.weeklyAllowance.money0) a week", color: Theme.blue) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    var chartCard: some View {
        Card {
            Eyebrow("Last 8 weeks")
            weeksChart
        }
    }

    var monthCard: some View {
        Card {
            Eyebrow("This month")
            categories
        }
    }

    var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening")
    }

    var hero: some View {
        let spent = store.spent(in: store.thisWeek)
        let allowance = store.weeklyAllowance
        let left = allowance - spent
        let perDay = max(0, left) / Double(store.daysLeftInWeek)
        return Card(padding: 24) {
            HStack(alignment: .top) {
                Eyebrow("Left to spend this week")
                Spacer()
                Button("Add expense") { go(.expenses) }.buttonStyle(SubtleButtonStyle())
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                RollingMoney(value: left, color: left < 0 ? Theme.bad : Theme.text)
                Text("of \(allowance.money0)").appFont(15).foregroundStyle(Theme.gray)
            }
            ThinBar(value: spent, total: allowance, height: 6)
            Text(left >= 0
                 ? "About \(perDay.money0) a day for the next \(store.daysLeftInWeek) day\(store.daysLeftInWeek == 1 ? "" : "s")"
                 : "\((-left).money0) over — try to make it back next week")
                .appFont(12).foregroundStyle(Theme.gray)
        }
    }

    var weeksChart: some View {
        let weeks = store.weeklyTotals(count: 8)
        return Chart {
            ForEach(weeks, id: \.start) { w in
                BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Spent", w.total), width: 18)
                    .foregroundStyle(w.total > store.weeklyAllowance ? Theme.bad : Theme.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            if store.weeklyAllowance > 0 {
                RuleMark(y: .value("Allowance", store.weeklyAllowance))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .foregroundStyle(Theme.gray.opacity(0.6))
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day()).foregroundStyle(Theme.dim)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel().foregroundStyle(Theme.dim)
            }
        }
        .sFrame(height: wide ? 250 : 180)
    }

    var categories: some View {
        let rows = store.data.categories.map { ($0.name, store.spent(in: store.thisMonth, category: $0.name)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        let top = rows.first?.1 ?? 1
        return Group {
            if rows.isEmpty {
                Text("Nothing logged this month yet.")
                    .appFont(13).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, minHeight: (wide ? 250 : 180) * sc)
            } else {
                VStack(spacing: 12) {
                    ForEach(rows.prefix(6), id: \.0) { r in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(r.0).appFont(12).foregroundStyle(Theme.gray)
                                Spacer()
                                Text(r.1.money0).appFont(12, .medium, mono: true)
                            }
                            ThinBar(value: r.1, total: top, height: 4)
                        }
                    }
                }
                .frame(minHeight: (wide ? 250 : 180) * sc, alignment: .top)
            }
        }
    }
}
