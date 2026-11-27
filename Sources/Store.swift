import Foundation
import SwiftUI

final class Store: ObservableObject {
    /// One store shared by the main window, menu bar item and desktop widget.
    static let shared = Store()
    @Published var data: AppData { didSet { scheduleSave() } }

    static let folder: URL = {
        let dir: URL
        if let override = ProcessInfo.processInfo.environment["BUDGETPLANNER_DATA_DIR"] {
            dir = URL(fileURLWithPath: override, isDirectory: true)   // used for testing only
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            dir = base.appendingPathComponent("BudgetPlanner", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    static let fileURL = folder.appendingPathComponent("data.json")

    private var saveWork: DispatchWorkItem?

    init() {
        if let raw = try? Data(contentsOf: Store.fileURL),
           let decoded = try? Store.decoder.decode(AppData.self, from: raw) {
            data = decoded
        } else {
            data = AppData()
        }
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = data
        let work = DispatchWorkItem {
            if let raw = try? Store.encoder.encode(snapshot) {
                // Keep one backup of the previous save, just in case.
                let backup = Store.folder.appendingPathComponent("data.backup.json")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.copyItem(at: Store.fileURL, to: backup)
                try? raw.write(to: Store.fileURL, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    // MARK: - Money in / out

    var stubsNewestFirst: [PayStub] { data.payStubs.sorted { $0.payDate > $1.payDate } }
    private var recentStubs: [PayStub] { Array(stubsNewestFirst.prefix(3)) }
    private var recentPaychecks: [(date: Date, amount: Double)] { Array(paychecks.prefix(3)) }

    /// Where take-home pay is actually coming from right now.
    var effectiveIncomeSource: IncomeSource {
        switch data.incomeSource {
        case .bank: return recentPaychecks.isEmpty ? .manual : .bank
        case .stubs: return data.payStubs.isEmpty ? .manual : .stubs
        case .manual: return .manual
        case .auto:
            if !recentPaychecks.isEmpty { return .bank }
            if !data.payStubs.isEmpty { return .stubs }
            return .manual
        }
    }
    var usingStubs: Bool { effectiveIncomeSource == .stubs }

    /// Take-home per paycheck: average of the last 3 bank paychecks or pay stubs, or what you typed.
    var netPerCheck: Double {
        switch effectiveIncomeSource {
        case .bank: return recentPaychecks.reduce(0) { $0 + $1.amount } / Double(recentPaychecks.count)
        case .stubs: return recentStubs.reduce(0) { $0 + $1.net } / Double(recentStubs.count)
        default: return data.payAmount
        }
    }
    var incomeSourceNote: String {
        switch effectiveIncomeSource {
        case .bank: return "Average of your last \(recentPaychecks.count) paycheck deposit\(recentPaychecks.count == 1 ? "" : "s")"
        case .stubs: return "Average of your latest \(recentStubs.count) pay stub\(recentStubs.count == 1 ? "" : "s")"
        default: return "What lands in your account"
        }
    }
    /// Gross per paycheck, if known (banks only see net, so this comes from stubs or what you typed).
    var grossPerCheck: Double? {
        if !data.payStubs.isEmpty && data.incomeSource != .manual {
            return recentStubs.reduce(0) { $0 + $1.gross } / Double(recentStubs.count)
        }
        return data.grossPayAmount > 0 ? data.grossPayAmount : nil
    }
    /// Pay schedule worked out from the gaps between paycheck deposits (needs 3+ paychecks).
    var detectedPayFrequency: PayFrequency? {
        let dates = paychecks.prefix(6).map(\.date)
        guard dates.count >= 3 else { return nil }
        let gaps = zip(dates, dates.dropFirst()).map { Int(($0.timeIntervalSince($1) / 86400).rounded()) }.sorted()
        let median = gaps[gaps.count / 2]
        switch median {
        case ...10: return .weekly
        case 11...19: return gaps.allSatisfy { $0 == 14 } ? .biweekly : .semimonthly
        default: return .monthly
        }
    }
    /// The schedule actually used for math: detected from the bank when that's the income source.
    var payFrequency: PayFrequency {
        if effectiveIncomeSource == .bank, let f = detectedPayFrequency { return f }
        return data.payFrequency
    }
    var monthlyIncome: Double { netPerCheck * payFrequency.perMonth }
    var monthlyGross: Double? { grossPerCheck.map { $0 * payFrequency.perMonth } }
    /// Share of gross that goes to taxes and deductions.
    var deductionRate: Double? {
        guard let g = grossPerCheck, g > 0 else { return nil }
        return max(0, 1 - netPerCheck / g)
    }
    var monthlyBills: Double { data.bills.reduce(0) { $0 + $1.amount } }
    var monthlyCarBills: Double { data.bills.filter(\.isCarCost).reduce(0) { $0 + $1.amount } }
    /// What's left each month after bills and savings — the money for everyday spending.
    var monthlyFree: Double { monthlyIncome - monthlyBills - data.savingsPerMonth }
    var weeklyAllowance: Double { monthlyFree / weeksPerMonth }
    var weeklyBudgeted: Double { data.categories.reduce(0) { $0 + $1.weeklyLimit } }

    // MARK: - Dates

    var calendar: Calendar { Calendar.current }

    func week(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86400)
    }
    func month(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 30 * 86400)
    }
    var thisWeek: DateInterval { week(containing: Date()) }
    var thisMonth: DateInterval { month(containing: Date()) }

    /// Account ids the user switched off on the Bank page.
    var hiddenAccountIDs: Set<String> { Set(data.bankAccounts.filter { !$0.included }.map(\.id)) }

    func isHidden(_ t: Transaction) -> Bool {
        guard let key = t.bankKey, let acct = key.split(separator: "|").first else { return false }
        return hiddenAccountIDs.contains(String(acct))
    }

    /// Spending in a date range. Bills, transfers and hidden accounts are left out unless `includeExcluded`.
    func transactions(in interval: DateInterval, category: String? = nil, includeExcluded: Bool = false) -> [Transaction] {
        let hidden = hiddenAccountIDs
        return data.transactions.filter { t in
            guard t.date >= interval.start, t.date < interval.end, category == nil || t.category == category else { return false }
            if includeExcluded { return true }
            if t.isExcluded { return false }
            if !hidden.isEmpty, let key = t.bankKey, let acct = key.split(separator: "|").first, hidden.contains(String(acct)) { return false }
            return true
        }
    }
    func spent(in interval: DateInterval, category: String? = nil) -> Double {
        transactions(in: interval, category: category).reduce(0) { $0 + $1.amount }
    }

    var daysLeftInWeek: Int {
        let start = calendar.startOfDay(for: Date())
        let days = calendar.dateComponents([.day], from: start, to: thisWeek.end).day ?? 1
        return max(1, days)
    }

    /// Totals for the last `count` weeks, oldest first (includes the current week).
    func weeklyTotals(count: Int) -> [(start: Date, total: Double)] {
        (0..<count).reversed().compactMap { back in
            guard let d = calendar.date(byAdding: .weekOfYear, value: -back, to: Date()) else { return nil }
            let w = week(containing: d)
            return (w.start, spent(in: w))
        }
    }

    /// Complete weeks (not this one) since the first logged expense, capped at `max`.
    func completedWeeks(max: Int = 4) -> [DateInterval] {
        guard let first = data.transactions.map(\.date).min() else { return [] }
        // Skip the first week if tracking started part-way through it (it would understate spending).
        let firstDay = calendar.startOfDay(for: first)
        var result: [DateInterval] = []
        for back in 1...max {
            guard let d = calendar.date(byAdding: .weekOfYear, value: -back, to: Date()) else { break }
            let w = week(containing: d)
            if w.start < firstDay { break }
            result.append(w)
        }
        return result
    }

    /// Average weekly everyday spending across recent full weeks. nil if there isn't a full week yet.
    var averageWeeklySpending: Double? {
        let weeks = completedWeeks()
        guard !weeks.isEmpty else { return nil }
        return weeks.reduce(0) { $0 + spent(in: $1) } / Double(weeks.count)
    }
    func averageWeeklySpending(category: String) -> Double? {
        let weeks = completedWeeks()
        guard !weeks.isEmpty else { return nil }
        return weeks.reduce(0) { $0 + spent(in: $1, category: category) } / Double(weeks.count)
    }

    /// Weekly everyday spending the car planner should assume.
    var plannedWeeklySpending: (amount: Double, note: String) {
        switch data.carPlan.spendingSource {
        case .tracked:
            if let avg = averageWeeklySpending {
                let n = completedWeeks().count
                return (avg, "Average of your last \(n) full week\(n == 1 ? "" : "s") of tracked spending")
            }
            return (weeklyBudgeted, "No full week tracked yet — using your weekly budgets instead")
        case .budgets:
            return (weeklyBudgeted, "Sum of your weekly category budgets")
        }
    }

    // MARK: - Actions

    func addTransaction(_ t: Transaction) {
        data.transactions.append(t)
        checkBudgetAlerts()
    }
    func deleteTransactions(_ ids: Set<Transaction.ID>) { data.transactions.removeAll { ids.contains($0.id) } }

    /// Split the weekly allowance across categories, weighted by what you actually spend.
    func suggestWeeklyLimits() {
        let allowance = max(0, weeklyAllowance)
        let cats = data.categories
        guard !cats.isEmpty else { return }
        let avgs = cats.map { averageWeeklySpending(category: $0.name) ?? 0 }
        let totalAvg = avgs.reduce(0, +)
        for i in data.categories.indices {
            let share = totalAvg > 0 ? avgs[i] / totalAvg : 1 / Double(cats.count)
            // Round down to whole dollars so the total never exceeds the allowance.
            data.categories[i].weeklyLimit = (allowance * share).rounded(.down)
        }
    }

    func csvExport() -> String {
        let df = ISO8601DateFormatter(); df.formatOptions = [.withFullDate]
        var lines = ["date,amount,category,note"]
        for t in data.transactions.sorted(by: { $0.date < $1.date }) {
            let note = "\"" + t.note.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            lines.append("\(df.string(from: t.date)),\(t.amount),\(t.category),\(note)")
        }
        return lines.joined(separator: "\n")
    }
}
