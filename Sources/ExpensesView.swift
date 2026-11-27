import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExpensesView: View {
    @EnvironmentObject var store: Store

    enum Range: Hashable { case week, month, all }

    @State private var date = Date()
    @State private var amountText = ""
    @State private var category = ""
    @State private var note = ""
    @State private var range: Range = .month
    @State private var hovered: Transaction.ID?
    @FocusState private var amountFocused: Bool

    var rows: [Transaction] {
        let list: [Transaction]
        switch range {
        case .week: list = store.transactions(in: store.thisWeek, includeExcluded: true)
        case .month: list = store.transactions(in: store.thisMonth, includeExcluded: true)
        case .all: list = store.data.transactions
        }
        return list.sorted { $0.date > $1.date }
    }

    var grouped: [(day: Date, items: [Transaction])] {
        let cal = Calendar.current
        let dict = Dictionary(grouping: rows) { cal.startOfDay(for: $0.date) }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!) }
    }

    var parsedAmount: Double? {
        let cleaned = amountText.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
        guard let v = Double(cleaned.trimmingCharacters(in: .whitespaces)), v > 0 else { return nil }
        return v
    }

    var body: some View {
        Page(title: "Expenses", subtitle: "Everything that isn't a fixed bill — food, gas, shopping, nights out.") {
            Card(padding: 16) {
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        Text("$").foregroundStyle(Theme.dim)
                        TextField("0.00", text: $amountText)
                            .textFieldStyle(.plain)
                            .focused($amountFocused)
                            .onSubmit(add)
                    }
                    .appFont(15, .medium, mono: true)
                    .sPadding(.horizontal, 10).sPadding(.vertical, 6)
                    .sFrame(width: 120)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))

                    Picker("", selection: $category) {
                        ForEach(store.data.categories) { Text($0.name).tag($0.name) }
                    }
                    .labelsHidden().sFrame(width: 150)

                    PlainField(placeholder: "Note", text: $note).onSubmit(add)

                    DatePicker("", selection: $date, displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.field).sFrame(width: 110)

                    Button("Add", action: add)
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(parsedAmount == nil || category.isEmpty)
                        .opacity(parsedAmount == nil ? 0.5 : 1)
                }
            }

            HStack {
                Segmented(options: [(.week, "Week"), (.month, "Month"), (.all, "All")], selection: $range)
                Spacer()
                Text("\(rows.count) · \(rows.filter { !$0.isExcluded && !store.isHidden($0) }.reduce(0) { $0 + $1.amount }.money) counted")
                    .appFont(12, mono: true).foregroundStyle(Theme.gray)
                Button("Export") { exportCSV() }.buttonStyle(SubtleButtonStyle())
            }

            if rows.isEmpty {
                Card {
                    Text("No expenses here yet. Type an amount above and press Return.")
                        .appFont(13).foregroundStyle(Theme.dim)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            } else {
                Card(padding: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(grouped, id: \.day) { group in
                            HStack {
                                Text(dayLabel(group.day)).appFont(11, .semibold).foregroundStyle(Theme.dim)
                                Spacer()
                                Text(group.items.filter { !$0.isExcluded && !store.isHidden($0) }.reduce(0) { $0 + $1.amount }.money)
                                    .appFont(11, mono: true).foregroundStyle(Theme.dim)
                            }
                            .sPadding(.horizontal, 12).sPadding(.top, 12).sPadding(.bottom, 4)
                            ForEach(group.items) { t in
                                row(t).transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                              removal: .opacity))
                            }
                        }
                    }
                }
            }
        }
        .onReceive(DemoTour.shared.$draftAmount.dropFirst()) { amountText = $0 }
        .onReceive(DemoTour.shared.$draftNote.dropFirst()) { note = $0 }
        .onReceive(DemoTour.shared.$draftCategory.dropFirst()) { if !$0.isEmpty { category = $0 } }
        .onReceive(DemoTour.shared.submitExpense) { add() }
        .onAppear {
            if !DemoTour.shared.draftCategory.isEmpty { category = DemoTour.shared.draftCategory }
            if category.isEmpty { category = store.data.categories.first?.name ?? "" }
            amountFocused = true
        }
    }

    func row(_ t: Transaction) -> some View {
        let notCounted = t.isExcluded || store.isHidden(t)
        return HStack(spacing: 12) {
            Image(systemName: t.isFromBank ? "building.columns" : "pencil")
                .appFont(9).foregroundStyle(Theme.dim).sFrame(width: 12)
                .help(t.isFromBank ? "From your bank" : "Added by you")
            Menu {
                ForEach(store.data.categories) { c in
                    Button(c.name) { store.recategorize(t, to: c.name) }
                }
                Divider()
                if t.isExcluded {
                    Button("Count as spending") { store.setExcluded(t, false) }
                } else {
                    Button("Don't count (bill or transfer)") { store.setExcluded(t, true) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(t.category).appFont(13)
                    Image(systemName: "chevron.down").appFont(8).foregroundStyle(Theme.dim)
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .sFrame(width: 130, alignment: .leading)
            .help(t.isFromBank ? "Change category — applies to this merchant from now on" : "Change category")
            VStack(alignment: .leading, spacing: 1) {
                Text(t.note).appFont(13).foregroundStyle(Theme.gray).lineLimit(1)
                if notCounted {
                    Text(t.excludedReason ?? "Account switched off").appFont(10).foregroundStyle(Theme.dim)
                }
            }
            Spacer()
            Text(t.amount.money).appFont(13, .medium, mono: true)
                .strikethrough(notCounted, color: Theme.dim)
            IconButton(systemName: "xmark", help: "Delete") { withAnimation(.soft) { store.deleteTransactions([t.id]) } }
                .opacity(hovered == t.id ? 1 : 0)
        }
        .opacity(notCounted ? 0.5 : 1)
        .sPadding(.horizontal, 12).sPadding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovered == t.id ? Theme.field.opacity(0.5) : .clear))
        .onHover { hovered = $0 ? t.id : (hovered == t.id ? nil : hovered) }
    }

    func dayLabel(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "TODAY" }
        if cal.isDateInYesterday(d) { return "YESTERDAY" }
        return d.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased()
    }

    func add() {
        guard let amount = parsedAmount, !category.isEmpty else { return }
        withAnimation(.soft) {
            store.addTransaction(Transaction(date: date, amount: amount, category: category,
                                             note: note.trimmingCharacters(in: .whitespaces)))
        }
        amountText = ""
        note = ""
        amountFocused = true
    }

    func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "expenses.csv"
        if panel.runModal() == .OK, let url = panel.url {
            try? store.csvExport().write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
