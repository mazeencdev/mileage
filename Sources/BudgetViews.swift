import SwiftUI
import AppKit

struct WeeklyBudgetView: View {
    @EnvironmentObject var store: Store
    @State private var newCategory = ""
    @State private var hovered: Category.ID?

    var body: some View {
        let allowance = store.weeklyAllowance
        let unassigned = allowance - store.weeklyBudgeted
        Page(title: "Weekly Budget", subtitle: "Give every dollar of your weekly spending money a job.") {
            Card {
                HStack(spacing: 0) {
                    Metric(label: "Spending money / week", value: allowance.money0)
                    Metric(label: "Assigned", value: store.weeklyBudgeted.money0)
                    Metric(label: unassigned >= 0 ? "Unassigned" : "Over-assigned",
                           value: abs(unassigned).money0,
                           color: unassigned < 0 ? Theme.bad : Theme.blue)
                }
                ThinBar(value: store.weeklyBudgeted, total: max(allowance, 0.01), height: 4)
            }

            Card {
                Eyebrow("Stay on track")
                LineRow(label: "Notify me at 80% and 100%", detail: "A Mac notification when this week's money is running low") {
                    Toggle("", isOn: $store.data.alertsEnabled).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                }
                LineRow(label: "Show in menu bar", detail: "See what's left and add expenses from the top of your screen") {
                    Toggle("", isOn: $store.data.showMenuBarItem).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                }
                LineRow(label: "Desktop widget", detail: "Sits on your wallpaper behind your windows — drag it anywhere", divider: false) {
                    Toggle("", isOn: Binding(get: { store.data.showDesktopWidget },
                                             set: { store.setDesktopWidget($0) }))
                        .toggleStyle(.switch).controlSize(.mini).labelsHidden()
                }
            }

            HStack {
                Eyebrow("Categories")
                Spacer()
                Button {
                    store.suggestWeeklyLimits()
                } label: { Label("Suggest a split", systemImage: "sparkles") }
                    .buttonStyle(SubtleButtonStyle())
                    .help(store.averageWeeklySpending == nil
                          ? "Splits evenly until you've tracked a full week"
                          : "Follows how you actually spend, scaled to fit")
            }

            Card(padding: 8) {
                VStack(spacing: 0) {
                    ForEach($store.data.categories) { $cat in row($cat) }
                    HStack(spacing: 8) {
                        PlainField(placeholder: "Add a category", text: $newCategory)
                            .onSubmit(addCategory).sFrame(width: 220)
                        Button("Add", action: addCategory).buttonStyle(SubtleButtonStyle())
                        Spacer()
                    }
                    .sPadding(12)
                }
            }
        }
    }

    func row(_ cat: Binding<Category>) -> some View {
        let c = cat.wrappedValue
        let spent = store.spent(in: store.thisWeek, category: c.name)
        let usual = store.averageWeeklySpending(category: c.name)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).appFont(13)
                if let usual { Text("usually \(usual.money0)/wk").appFont(11).foregroundStyle(Theme.dim) }
            }
            .sFrame(width: 160, alignment: .leading)
            ThinBar(value: spent, total: c.weeklyLimit, height: 5)
            Text(c.weeklyLimit > 0 ? "\(spent.money0) of" : spent.money0)
                .appFont(12, mono: true).foregroundStyle(Theme.gray)
                .sFrame(width: 70, alignment: .trailing)
            NumberField(value: cat.weeklyLimit, prefix: "$", width: 90)
            IconButton(systemName: "xmark", help: "Remove category") {
                store.data.categories.removeAll { $0.id == c.id }
            }
            .opacity(hovered == c.id ? 1 : 0)
        }
        .sPadding(.horizontal, 12).sPadding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovered == c.id ? Theme.field.opacity(0.4) : .clear))
        .onHover { hovered = $0 ? c.id : (hovered == c.id ? nil : hovered) }
    }

    func addCategory() {
        let n = newCategory.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !store.data.categories.contains(where: { $0.name.lowercased() == n.lowercased() }) else { return }
        store.data.categories.append(Category(name: n, weeklyLimit: 0))
        newCategory = ""
    }
}

struct BillsView: View {
    @EnvironmentObject var store: Store
    @State private var hovered: Bill.ID?

    var body: some View {
        Page(title: "Bills", subtitle: "Fixed monthly costs — rent, phone, car payment, insurance.") {
            Card {
                HStack(spacing: 0) {
                    Metric(label: "Total / month", value: store.monthlyBills.money0)
                    Metric(label: "Car costs", value: store.monthlyCarBills.money0, color: Theme.blue)
                    Metric(label: "Share of take-home", value: (store.monthlyBills / max(store.monthlyIncome, 1)).pct)
                }
            }

            Card(padding: 8) {
                VStack(spacing: 0) {
                    ForEach($store.data.bills) { $bill in
                        HStack(spacing: 12) {
                            TextField("Name", text: $bill.name)
                                .textFieldStyle(.plain).appFont(13)
                            Button { bill.isCarCost.toggle() } label: {
                                Text("Car")
                                    .appFont(11, .medium)
                                    .foregroundStyle(bill.isCarCost ? Theme.blue : Theme.dim)
                                    .sPadding(.horizontal, 8).sPadding(.vertical, 3)
                                    .background(Capsule().fill(bill.isCarCost ? Theme.blueDim : Theme.field))
                            }
                            .buttonStyle(.plain)
                            .help("Mark as a car cost (used by the Second Car planner)")
                            NumberField(value: $bill.amount, prefix: "$", width: 110)
                            IconButton(systemName: "xmark", help: "Remove bill") {
                                store.data.bills.removeAll { $0.id == bill.id }
                            }
                            .opacity(hovered == bill.id ? 1 : 0)
                        }
                        .sPadding(.horizontal, 12).sPadding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(hovered == bill.id ? Theme.field.opacity(0.4) : .clear))
                        .onHover { hovered = $0 ? bill.id : (hovered == bill.id ? nil : hovered) }
                    }
                    HStack {
                        Button {
                            store.data.bills.append(Bill(name: "New bill", amount: 0, isCarCost: false))
                        } label: { Label("Add bill", systemImage: "plus") }
                            .buttonStyle(SubtleButtonStyle())
                        Spacer()
                        Text("Yearly bill? Divide by 12.").appFont(11).foregroundStyle(Theme.dim)
                    }
                    .sPadding(12)
                }
            }
        }
    }
}
