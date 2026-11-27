import SwiftUI

struct CarPlannerView: View {
    @EnvironmentObject var store: Store
    @Environment(\.compact) private var compact
    @Environment(\.uiScale) private var sc
    @State private var showDetails = false

    var plan: CarPlan { store.data.carPlan }

    var body: some View {
        Page(title: "Second Car", subtitle: "What a second car would really cost you, using your actual budget.") {
            if compact {
                // Narrow window: show the answer first, inputs below.
                VStack(spacing: 14 * sc) { results; inputs }
            } else {
                HStack(alignment: .top, spacing: 14 * sc) {
                    inputs.frame(width: 340 * sc)
                    results
                }
            }
        }
    }

    // MARK: Inputs

    var inputs: some View {
        VStack(spacing: 14) {
            CarFundCard(compactLayout: true)
            Card {
                Eyebrow("The car")
                LineRow(label: "Price") { NumberField(value: $store.data.carPlan.price, prefix: "$") }
                LineRow(label: "Down payment") { NumberField(value: $store.data.carPlan.downPayment, prefix: "$") }
                LineRow(label: "Trade-in") { NumberField(value: $store.data.carPlan.tradeIn, prefix: "$") }
                LineRow(label: "Sales tax") { NumberField(value: $store.data.carPlan.salesTaxPct, suffix: "%") }
                LineRow(label: "Interest rate (APR)") { NumberField(value: $store.data.carPlan.aprPct, suffix: "%") }
                LineRow(label: "Loan length", divider: false) {
                    Picker("", selection: $store.data.carPlan.termMonths) {
                        ForEach([24, 36, 48, 60, 72, 84], id: \.self) { Text("\($0) months").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            Card {
                Eyebrow("Running costs / month")
                LineRow(label: "Insurance", detail: "Ask about a multi-car discount") {
                    NumberField(value: $store.data.carPlan.insurance, prefix: "$")
                }
                LineRow(label: "Gas") { NumberField(value: $store.data.carPlan.gas, prefix: "$") }
                LineRow(label: "Maintenance") { NumberField(value: $store.data.carPlan.maintenance, prefix: "$") }
                LineRow(label: "Registration / year", divider: false) {
                    NumberField(value: $store.data.carPlan.registrationYearly, prefix: "$")
                }
            }
            Card {
                Eyebrow("Assumptions")
                LineRow(label: "Everyday spending") {
                    Picker("", selection: $store.data.carPlan.spendingSource) {
                        ForEach(SpendingSource.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                LineRow(label: "Cushion to keep / week", divider: false) {
                    NumberField(value: $store.data.carPlan.minWeeklyBuffer, prefix: "$")
                }
            }
        }
    }

    // MARK: Results

    var results: some View {
        let income = store.monthlyIncome
        let spendingWeekly = store.plannedWeeklySpending
        let spendingMonthly = spendingWeekly.amount * weeksPerMonth
        let leftoverNow = income - store.monthlyBills - store.data.savingsPerMonth - spendingMonthly
        let leftoverAfter = leftoverNow - plan.totalMonthly
        let weeklyAfter = (store.monthlyFree - plan.totalMonthly) / weeksPerMonth
        let carShareNow = store.monthlyCarBills / max(income, 1)
        let carShareAfter = (store.monthlyCarBills + plan.totalMonthly) / max(income, 1)
        let buffer = plan.minWeeklyBuffer * weeksPerMonth

        let maxPayment = leftoverNow - plan.runningCosts - buffer
        let maxPrice = maxPayment > 0 ? plan.maxPrice(forPayment: maxPayment) : 0
        let comfyPayment = 0.20 * income - store.monthlyCarBills - plan.runningCosts
        let comfyPrice = comfyPayment > 0 ? plan.maxPrice(forPayment: comfyPayment) : 0
        let v = verdict(leftoverAfter: leftoverAfter, buffer: buffer, carShareAfter: carShareAfter)

        return VStack(spacing: 14) {
            Card(padding: 24) {
                Eyebrow("Car 2 would cost")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    RollingMoney(value: plan.totalMonthly)
                    Text("a month").appFont(15).foregroundStyle(Theme.gray)
                }
                Text("\(plan.monthlyPayment.money0) loan + \(plan.runningCosts.money0) insurance, gas & upkeep")
                    .appFont(12).foregroundStyle(Theme.gray)
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(v.color).sFrame(width: 8, height: 8).sPadding(.top, 5)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(v.title).appFont(14, .semibold).foregroundStyle(v.color)
                        Text(v.detail).appFont(12).foregroundStyle(Theme.gray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .sPadding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(v.color.opacity(0.08)))
                .animation(.easeOut(duration: 0.3).speed(Motion.speed), value: v.title)
                if spendingWeekly.amount <= 0 {
                    Text("Heads up: you haven't logged spending or set weekly budgets yet, so this assumes $0 for food, gas and everything else. Real numbers will be lower.")
                        .appFont(11).foregroundStyle(Theme.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Card {
                HStack {
                    Eyebrow("Now vs. with car 2")
                    Spacer()
                }
                compare("Spending money / week", store.weeklyAllowance.money0, weeklyAfter.money0,
                        bad: weeklyAfter < spendingWeekly.amount)
                compare("Cars as % of take-home", carShareNow.pct, carShareAfter.pct, bad: carShareAfter > 0.25)
                compare("Left over / month", leftoverNow.money0, leftoverAfter.money0, bad: leftoverAfter < 0, divider: false)
            }

            Card {
                Eyebrow("You could afford up to")
                HStack(spacing: 0) {
                    Metric(label: "Comfortable", value: comfyPrice > 0 ? comfyPrice.money0 : "—",
                           note: "all car costs ≤ 20% of pay", color: Theme.blue)
                    Metric(label: "Maximum", value: maxPrice > 0 ? maxPrice.money0 : "—",
                           note: "keeps your \(plan.minWeeklyBuffer.money0)/wk cushion")
                }
                Text("At your current down payment, rate, loan length and running costs.")
                    .appFont(11).foregroundStyle(Theme.dim)
            }

            Card {
                Button { withAnimation(.easeOut(duration: 0.15).speed(Motion.speed)) { showDetails.toggle() } } label: {
                    HStack {
                        Eyebrow("Loan details")
                        Spacer()
                        Image(systemName: "chevron.down").appFont(11).foregroundStyle(Theme.dim)
                            .rotationEffect(.degrees(showDetails ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showDetails {
                    LineRow(label: "Amount borrowed", value: plan.loanAmount.money0, detail: "price + tax − down − trade-in")
                    LineRow(label: "Total interest", value: plan.totalInterest.money0)
                    Text(spendingWeekly.note).appFont(11).foregroundStyle(Theme.dim)
                    VStack(spacing: 0) {
                        HStack {
                            Text("Length").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Payment").sFrame(width: 90, alignment: .trailing)
                            Text("Interest").sFrame(width: 90, alignment: .trailing)
                        }
                        .appFont(11).foregroundStyle(Theme.dim).sPadding(.bottom, 6)
                        ForEach([36, 48, 60, 72], id: \.self) { m in
                            let pay = CarPlan.payment(principal: plan.loanAmount, aprPct: plan.aprPct, months: m)
                            HStack {
                                Text("\(m) months").frame(maxWidth: .infinity, alignment: .leading)
                                Text(pay.money0).sFrame(width: 90, alignment: .trailing)
                                Text((pay * Double(m) - plan.loanAmount).money0).sFrame(width: 90, alignment: .trailing)
                                    .foregroundStyle(Theme.gray)
                            }
                            .appFont(13, m == plan.termMonths ? .semibold : .regular, mono: true)
                            .foregroundStyle(m == plan.termMonths ? Theme.blue : Theme.text)
                            .sPadding(.vertical, 5)
                        }
                    }
                }
            }
        }
    }

    func verdict(leftoverAfter: Double, buffer: Double, carShareAfter: Double) -> (color: Color, title: String, detail: String) {
        if leftoverAfter < 0 {
            return (Theme.bad, "Doesn't fit yet",
                    "You'd be short about \((-leftoverAfter).money0) a month. Try a cheaper car, a bigger down payment, or trim spending first.")
        } else if leftoverAfter < buffer {
            return (Theme.warn, "Very tight",
                    "Only \(leftoverAfter.money0) a month to spare — less than your cushion. One surprise bill could hurt.")
        } else if carShareAfter > 0.25 {
            return (Theme.warn, "Fits, but it's a lot",
                    "You'd have \(leftoverAfter.money0) a month spare, but \(carShareAfter.pct) of your pay would go to cars. Most advice says under 20%.")
        } else {
            return (Theme.blue, "Fits your budget",
                    "You'd still have about \(leftoverAfter.money0) a month spare after everything.")
        }
    }

    func compare(_ label: String, _ now: String, _ after: String, bad: Bool, divider: Bool = true) -> some View {
        LineRow(label: label, divider: divider) {
            HStack(spacing: 10) {
                Text(now).foregroundStyle(Theme.dim)
                Image(systemName: "arrow.right").appFont(10).foregroundStyle(Theme.dim)
                Text(after).fontWeight(.semibold).foregroundStyle(bad ? Theme.bad : Theme.text)
                    .frame(minWidth: 60, alignment: .trailing)
            }
            .appFont(13, mono: true)
        }
    }
}
