import Foundation
import UserNotifications

struct Insight: Identifiable {
    var id: String { text }
    var icon: String
    var text: String
}

extension Store {
    /// A few plain-English observations about this month's spending.
    var insights: [Insight] {
        let cal = Calendar.current
        let now = Date()
        let monthStart = thisMonth.start
        guard let lastMonthStart = cal.date(byAdding: .month, value: -1, to: monthStart) else { return [] }
        let elapsed = now.timeIntervalSince(monthStart)
        let soFar = DateInterval(start: monthStart, end: now)
        let lastSoFar = DateInterval(start: lastMonthStart, end: lastMonthStart.addingTimeInterval(elapsed))
        var out: [Insight] = []

        let a = spent(in: soFar), b = spent(in: lastSoFar)
        if b > 0 && a > 0 {
            let change = (a - b) / b
            if abs(change) >= 0.03 {
                out.append(change < 0
                    ? Insight(icon: "arrow.down.right", text: "You've spent \(abs(change).pct) less than this point last month.")
                    : Insight(icon: "arrow.up.right", text: "You've spent \(change.pct) more than this point last month."))
            }
        }

        let day = cal.component(.day, from: now)
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        if a > 0 && day >= 3 {
            let projected = a / Double(day) * Double(daysInMonth)
            let budget = monthlyFree
            out.append(projected <= budget
                ? Insight(icon: "gauge.with.dots.needle.33percent", text: "On pace for \(projected.money0) this month — \((budget - projected).money0) under your spending money.")
                : Insight(icon: "gauge.with.dots.needle.67percent", text: "On pace for \(projected.money0) this month — \((projected - budget).money0) over your spending money."))
        }

        let jumps = data.categories.map { c -> (String, Double) in
            (c.name, spent(in: soFar, category: c.name) - spent(in: lastSoFar, category: c.name))
        }
        if b > 0, let up = jumps.max(by: { $0.1 < $1.1 }), up.1 >= 25 {
            out.append(Insight(icon: "chart.line.uptrend.xyaxis", text: "\(up.0) is up \(up.1.money0) compared with this time last month."))
        }

        let byPlace = Dictionary(grouping: transactions(in: soFar)) { $0.note.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.key.isEmpty }
        if let top = byPlace.max(by: { $0.value.reduce(0) { $0 + $1.amount } < $1.value.reduce(0) { $0 + $1.amount } }),
           top.value.count >= 2 {
            let total = top.value.reduce(0) { $0 + $1.amount }
            out.append(Insight(icon: "storefront", text: "Most of your money went to \(top.value[0].note): \(total.money0) over \(top.value.count) visits."))
        }
        return Array(out.prefix(3))
    }

    // MARK: Car fund

    var carFundProgress: Double { data.carFund.target > 0 ? data.carFund.saved / data.carFund.target : 0 }

    var carFundETA: String {
        let f = data.carFund
        let remaining = f.target - f.saved
        if remaining <= 0 { return "Goal reached — nice work." }
        guard f.monthly > 0 else { return "\(remaining.money0) to go. Set a monthly amount to see when you'll get there." }
        let months = Int((remaining / f.monthly).rounded(.up))
        let date = Calendar.current.date(byAdding: .month, value: months, to: Date()) ?? Date()
        return "\(remaining.money0) to go — on track for \(date.formatted(.dateTime.month(.wide).year())) at \(f.monthly.money0)/month."
    }

    // MARK: Alerts

    /// Sends one notification per week when spending crosses 80% and again at 100%.
    func checkBudgetAlerts() {
        guard data.alertsEnabled, weeklyAllowance > 0 else { return }
        let spentNow = spent(in: thisWeek)
        let ratio = spentNow / weeklyAllowance
        let cal = Calendar.current
        let week = "\(cal.component(.yearForWeekOfYear, from: Date()))-W\(cal.component(.weekOfYear, from: Date()))"
        let key100 = week + "-100", key80 = week + "-80"
        var title: String?, body = ""
        if ratio >= 1, !data.alertsSent.contains(key100) {
            title = "This week's budget is used up"
            body = "You've spent \(spentNow.money0) of \(weeklyAllowance.money0). Anything more comes out of next week."
            data.alertsSent.append(contentsOf: [key100, key80])
        } else if ratio >= 0.8, ratio < 1, !data.alertsSent.contains(key80) {
            title = "80% of this week's budget used"
            body = "\((weeklyAllowance - spentNow).money0) left for the rest of the week."
            data.alertsSent.append(key80)
        }
        if data.alertsSent.count > 40 { data.alertsSent.removeFirst(data.alertsSent.count - 40) }
        guard let title else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
