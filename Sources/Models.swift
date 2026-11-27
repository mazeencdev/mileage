import Foundation

let currencyCode = Locale.current.currency?.identifier ?? "USD"

extension Double {
    /// $1,250 for whole amounts, $35.30 otherwise (never "$35.3").
    var money: String {
        let whole = (self * 100).rounded() == (self.rounded() * 100)
        return formatted(.currency(code: currencyCode).precision(.fractionLength(whole ? 0 : 2)))
    }
    var money0: String { formatted(.currency(code: currencyCode).precision(.fractionLength(0))) }
    var pct: String { formatted(.percent.precision(.fractionLength(0...1))) }
}

/// Weeks per month on average (52 weeks / 12 months).
let weeksPerMonth = 52.0 / 12.0

enum PayFrequency: String, Codable, CaseIterable, Identifiable {
    case weekly, biweekly, semimonthly, monthly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .weekly: return "Every week"
        case .biweekly: return "Every 2 weeks"
        case .semimonthly: return "Twice a month"
        case .monthly: return "Once a month"
        }
    }
    var perMonth: Double {
        switch self {
        case .weekly: return 52.0 / 12.0
        case .biweekly: return 26.0 / 12.0
        case .semimonthly: return 2
        case .monthly: return 1
        }
    }
}

struct Transaction: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var amount: Double
    var category: String
    var note: String
    /// Set for transactions pulled from the bank: "accountId|transactionId".
    var bankKey: String? = nil
    /// Normalized merchant name, used to remember category choices.
    var merchant: String? = nil
    /// Bank transactions that shouldn't count as spending (bills, transfers, card payments).
    var excluded: Bool? = nil
    var excludedReason: String? = nil

    var isFromBank: Bool { bankKey != nil }
    var isExcluded: Bool { excluded ?? false }
}

/// Money coming into a linked account (paychecks, transfers in, refunds).
struct BankCredit: Identifiable, Codable, Hashable {
    var id: String          // "accountId|transactionId"
    var date: Date
    var amount: Double
    var description: String
    var accountName: String
}

struct BankAccount: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var institution: String
    var balance: Double
    var included: Bool = true
}

enum IncomeSource: String, Codable, CaseIterable, Identifiable {
    case auto, bank, stubs, manual
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Automatic"
        case .bank: return "Bank deposits"
        case .stubs: return "Pay stubs"
        case .manual: return "Typed in"
        }
    }
}

struct PayStub: Identifiable, Codable, Hashable {
    var id = UUID()
    var payDate: Date
    var gross: Double
    var net: Double
    var source: String = ""
}

struct Bill: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var amount: Double      // per month
    var isCarCost: Bool
}

struct Category: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var weeklyLimit: Double
}

enum SpendingSource: String, Codable, CaseIterable, Identifiable {
    case tracked, budgets
    var id: String { rawValue }
    var label: String { self == .tracked ? "My tracked average" : "My weekly budgets" }
}

struct CarPlan: Codable, Hashable {
    var price: Double = 25000
    var downPayment: Double = 2000
    var tradeIn: Double = 0
    var salesTaxPct: Double = 7
    var aprPct: Double = 7.5
    var termMonths: Int = 60
    var insurance: Double = 200
    var gas: Double = 150
    var maintenance: Double = 50
    var registrationYearly: Double = 150
    var minWeeklyBuffer: Double = 50
    var spendingSource: SpendingSource = .tracked

    var loanAmount: Double { max(0, price * (1 + salesTaxPct / 100) - downPayment - tradeIn) }
    var monthlyPayment: Double { CarPlan.payment(principal: loanAmount, aprPct: aprPct, months: termMonths) }
    var totalInterest: Double { monthlyPayment * Double(termMonths) - loanAmount }
    var runningCosts: Double { insurance + gas + maintenance + registrationYearly / 12 }
    var totalMonthly: Double { monthlyPayment + runningCosts }

    static func payment(principal: Double, aprPct: Double, months: Int) -> Double {
        guard principal > 0, months > 0 else { return 0 }
        let r = aprPct / 100 / 12
        if r == 0 { return principal / Double(months) }
        return principal * r / (1 - pow(1 + r, -Double(months)))
    }

    /// Largest loan principal a given monthly payment can support.
    static func principal(payment: Double, aprPct: Double, months: Int) -> Double {
        guard payment > 0, months > 0 else { return 0 }
        let r = aprPct / 100 / 12
        if r == 0 { return payment * Double(months) }
        return payment * (1 - pow(1 + r, -Double(months))) / r
    }

    /// Sticker price you could afford if `maxPayment` is all you can put toward the loan each month.
    func maxPrice(forPayment maxPayment: Double) -> Double {
        let p = CarPlan.principal(payment: maxPayment, aprPct: aprPct, months: termMonths)
        return max(0, (p + downPayment + tradeIn) / (1 + salesTaxPct / 100))
    }
}

struct CarFund: Codable, Hashable {
    var target: Double = 2000
    var saved: Double = 0
    var monthly: Double = 0
}

struct AppData: Codable {
    var payAmount: Double = 1500
    var grossPayAmount: Double = 0
    var payFrequency: PayFrequency = .biweekly
    var payStubs: [PayStub] = []
    var useStubsForIncome = true
    var incomeSource: IncomeSource = .auto
    var bankAccounts: [BankAccount] = []
    var bankCredits: [BankCredit] = []
    var bankLastSync: Date? = nil
    var bankConnected = false
    /// Extra word to spot paychecks, e.g. your employer's name as it appears on deposits.
    var paycheckKeyword = ""
    /// Learned merchant → category choices.
    var categoryRules: [String: String] = [:]
    var carFund = CarFund()
    var alertsEnabled = true
    var alertsSent: [String] = []
    var showMenuBarItem = true
    var showDesktopWidget = false
    var savingsPerMonth: Double = 200
    var bills: [Bill] = [
        Bill(name: "Rent", amount: 0, isCarCost: false),
        Bill(name: "Car payment", amount: 0, isCarCost: true),
        Bill(name: "Car insurance", amount: 0, isCarCost: true),
        Bill(name: "Phone", amount: 0, isCarCost: false),
    ]
    var categories: [Category] = [
        Category(name: "Groceries", weeklyLimit: 0),
        Category(name: "Gas", weeklyLimit: 0),
        Category(name: "Dining Out", weeklyLimit: 0),
        Category(name: "Shopping", weeklyLimit: 0),
        Category(name: "Entertainment", weeklyLimit: 0),
        Category(name: "Subscriptions", weeklyLimit: 0),
        Category(name: "Health", weeklyLimit: 0),
        Category(name: "Other", weeklyLimit: 0),
    ]
    var transactions: [Transaction] = []
    var carPlan = CarPlan()
    var setupDone = false

    init() {}

    // Tolerant decoding so new fields never wipe saved data.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppData()
        payAmount = try c.decodeIfPresent(Double.self, forKey: .payAmount) ?? d.payAmount
        payFrequency = try c.decodeIfPresent(PayFrequency.self, forKey: .payFrequency) ?? d.payFrequency
        grossPayAmount = try c.decodeIfPresent(Double.self, forKey: .grossPayAmount) ?? 0
        payStubs = try c.decodeIfPresent([PayStub].self, forKey: .payStubs) ?? []
        useStubsForIncome = try c.decodeIfPresent(Bool.self, forKey: .useStubsForIncome) ?? true
        incomeSource = (try? c.decodeIfPresent(IncomeSource.self, forKey: .incomeSource)) ?? .auto
        bankAccounts = try c.decodeIfPresent([BankAccount].self, forKey: .bankAccounts) ?? []
        bankCredits = try c.decodeIfPresent([BankCredit].self, forKey: .bankCredits) ?? []
        bankLastSync = try c.decodeIfPresent(Date.self, forKey: .bankLastSync)
        bankConnected = try c.decodeIfPresent(Bool.self, forKey: .bankConnected) ?? false
        paycheckKeyword = try c.decodeIfPresent(String.self, forKey: .paycheckKeyword) ?? ""
        categoryRules = try c.decodeIfPresent([String: String].self, forKey: .categoryRules) ?? [:]
        carFund = (try? c.decodeIfPresent(CarFund.self, forKey: .carFund)) ?? CarFund()
        alertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .alertsEnabled) ?? true
        alertsSent = try c.decodeIfPresent([String].self, forKey: .alertsSent) ?? []
        showMenuBarItem = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarItem) ?? true
        showDesktopWidget = try c.decodeIfPresent(Bool.self, forKey: .showDesktopWidget) ?? false
        savingsPerMonth = try c.decodeIfPresent(Double.self, forKey: .savingsPerMonth) ?? d.savingsPerMonth
        bills = try c.decodeIfPresent([Bill].self, forKey: .bills) ?? d.bills
        categories = try c.decodeIfPresent([Category].self, forKey: .categories) ?? d.categories
        transactions = try c.decodeIfPresent([Transaction].self, forKey: .transactions) ?? []
        carPlan = (try? c.decodeIfPresent(CarPlan.self, forKey: .carPlan)) ?? d.carPlan
        setupDone = try c.decodeIfPresent(Bool.self, forKey: .setupDone) ?? false
    }
}
