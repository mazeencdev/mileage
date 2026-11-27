import Foundation
import Security

// MARK: - SimpleFIN protocol client
// Spec: https://www.simplefin.org/protocol.html
// 1. User makes a "setup token" at SimpleFIN Bridge (base64 of a one-time claim URL).
// 2. We POST to the claim URL once and get back a permanent, read-only "access URL".
// 3. We GET {access URL}/accounts to read balances and transactions.

enum SimpleFINError: LocalizedError {
    case badToken, tokenUsed, badAccessURL, http(Int), network(String)
    var errorDescription: String? {
        switch self {
        case .badToken: return "That doesn't look like a SimpleFIN setup token. Copy the whole token from SimpleFIN Bridge."
        case .tokenUsed: return "That setup token was already used or has expired. Make a new one in SimpleFIN Bridge."
        case .badAccessURL: return "The saved bank connection is invalid. Disconnect and connect again."
        case .http(let code):
            return code == 403 ? "SimpleFIN refused access. The connection may have been revoked — disconnect and reconnect."
                               : "SimpleFIN returned an error (HTTP \(code)). Try again later."
        case .network(let m): return "Couldn't reach SimpleFIN: \(m)"
        }
    }
}

enum SimpleFIN {
    struct AccountSet: Decodable {
        let errors: [String]?
        let accounts: [Account]
    }
    struct Account: Decodable {
        let id: String
        let name: String
        let org: Org?
        let balance: String
        let transactions: [Txn]?
    }
    struct Org: Decodable { let name: String?; let domain: String? }
    struct Txn: Decodable {
        let id: String
        let posted: Int
        let amount: String
        let description: String
        let payee: String?
        let memo: String?
        let pending: Bool?
        let mcc: String?
    }

    static func claim(setupToken: String) async throws -> String {
        var token = setupToken.trimmingCharacters(in: .whitespacesAndNewlines)
        while token.count % 4 != 0 { token += "=" }
        guard let data = Data(base64Encoded: token),
              let claimString = String(data: data, encoding: .utf8),
              let claimURL = URL(string: claimString.trimmingCharacters(in: .whitespacesAndNewlines)),
              claimURL.scheme == "https" else { throw SimpleFINError.badToken }
        var req = URLRequest(url: claimURL)
        req.httpMethod = "POST"
        req.setValue("0", forHTTPHeaderField: "Content-Length")
        let (body, resp) = try await send(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403 { throw SimpleFINError.tokenUsed }
        guard code == 200, let access = String(data: body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              access.hasPrefix("https://") else { throw SimpleFINError.http(code) }
        return access
    }

    static func fetch(accessURL: String, since: Date) async throws -> AccountSet {
        guard var comps = URLComponents(string: accessURL),
              let user = comps.user, let pass = comps.password else { throw SimpleFINError.badAccessURL }
        comps.user = nil
        comps.password = nil
        comps.path = comps.path.hasSuffix("/") ? comps.path + "accounts" : comps.path + "/accounts"
        comps.queryItems = [URLQueryItem(name: "start-date", value: String(Int(since.timeIntervalSince1970)))]
        guard let url = comps.url else { throw SimpleFINError.badAccessURL }
        var req = URLRequest(url: url)
        let auth = Data("\(user.removingPercentEncoding ?? user):\(pass.removingPercentEncoding ?? pass)".utf8).base64EncodedString()
        req.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        let (body, resp) = try await send(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SimpleFINError.http(code) }
        return try JSONDecoder().decode(AccountSet.self, from: body)
    }

    private static func send(_ req: URLRequest) async throws -> (Data, URLResponse) {
        var r = req
        r.timeoutInterval = 60
        do { return try await URLSession.shared.data(for: r) }
        catch { throw SimpleFINError.network(error.localizedDescription) }
    }
}

// MARK: - Keychain (the access URL is a credential, so it never goes in data.json)

enum Keychain {
    private static let service = "local.budgetplanner.simplefin" + (ProcessInfo.processInfo.environment["BUDGETPLANNER_DATA_DIR"] == nil ? "" : ".test")
    private static let account = "access-url"

    static func save(_ value: String) {
        delete()
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecValueData as String: Data(value.utf8)]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func load() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Sorting bank transactions

enum Categorizer {
    /// "SHELL OIL 57444 HOUSTON TX" → "shell oil houston"
    static func merchantKey(_ s: String) -> String {
        let cleaned = String(s.lowercased().map { ($0.isLetter || $0 == " ") ? $0 : Character(" ") })
        let words: [String] = cleaned.split(separator: " ").map(String.init).filter { $0.count > 1 }
        return Array(words.prefix(3)).joined(separator: " ")
    }

    static let keywords: [(String, [String])] = [
        ("Groceries", ["grocer", "kroger", "aldi", "publix", "safeway", "trader joe", "whole foods", "heb", "h-e-b",
                       "food lion", "wegmans", "meijer", "sprouts", "winco", "giant eagle", "stop shop", "market basket", "costco", "sam's club", "sams club"]),
        ("Gas", ["shell", "exxon", "chevron", "bp ", "speedway", "circle k", "wawa", "sunoco", "marathon", "valero",
                 "quiktrip", "racetrac", "citgo", "mobil", "sheetz", "phillips 66", "conoco", "murphy usa", "love's", "pilot travel", "fuel"]),
        ("Dining Out", ["mcdonald", "starbucks", "chick-fil", "chick fil", "taco bell", "wendy", "burger king", "chipotle",
                        "doordash", "uber eats", "ubereats", "grubhub", "restaurant", "pizza", "cafe", "coffee", "dunkin",
                        "subway", "sonic", "panera", "popeyes", "kfc", "domino", "wingstop", "raising cane", "five guys", "grill", "bar &"]),
        ("Subscriptions", ["netflix", "spotify", "hulu", "disney", "apple.com", "youtube", "prime video", "hbo", "max.com",
                           "paramount", "peacock", "icloud", "patreon", "chatgpt", "openai", "xbox game pass", "playstation plus"]),
        ("Entertainment", ["steam", "playstation", "xbox", "nintendo", "ticketmaster", "amc", "cinema", "theater", "theatre",
                           "regal", "bowling", "topgolf", "eventbrite", "stubhub"]),
        ("Health", ["cvs", "walgreens", "pharmacy", "rite aid", "planet fitness", "gym", "fitness", "dental", "medical", "clinic", "hospital"]),
        ("Shopping", ["amazon", "amzn", "target", "walmart", "best buy", "ebay", "etsy", "home depot", "lowe", "ikea",
                      "tj maxx", "marshalls", "ross stores", "nike", "apple store", "old navy", "kohl", "shein", "temu"]),
    ]

    static let mccMap: [String: String] = {
        var m: [String: String] = [:]
        for c in ["5411", "5422", "5441", "5451", "5462", "5499"] { m[c] = "Groceries" }
        for c in ["5541", "5542", "5983"] { m[c] = "Gas" }
        for c in ["5811", "5812", "5813", "5814"] { m[c] = "Dining Out" }
        for c in ["4899", "5815", "5817", "5818", "5968"] { m[c] = "Subscriptions" }
        for c in ["7832", "7841", "7922", "7929", "7932", "7933", "7941", "7991", "7993", "7996", "7999", "5816"] { m[c] = "Entertainment" }
        for c in ["5912", "8011", "8021", "8031", "8041", "8042", "8043", "8049", "8050", "8062", "8071", "8099", "7997"] { m[c] = "Health" }
        for c in ["5310", "5311", "5331", "5399", "5651", "5661", "5691", "5699", "5732", "5734", "5942", "5945", "5999", "5200", "5712"] { m[c] = "Shopping" }
        return m
    }()

    /// Transactions that move money around rather than spend it.
    static let transferWords = ["transfer", "xfer", "payment thank you", "autopay", "auto pay", "card payment",
                                "credit card", "crd pmt", "epay", "online pmt", "online payment", "to savings", "from savings",
                                "venmo cashout", "atm withdrawal"]

    static func guess(text: String, mcc: String?, rules: [String: String], categories: [String]) -> String {
        let lower = text.lowercased()
        let key = merchantKey(text)
        let fallback = categories.contains("Other") ? "Other" : (categories.first ?? "Other")
        if let learned = rules[key], categories.contains(learned) { return learned }
        for (cat, words) in keywords where categories.contains(cat) {
            if words.contains(where: { lower.contains($0) }) { return cat }
        }
        if let mcc, let cat = mccMap[mcc], categories.contains(cat) { return cat }
        return fallback
    }

    static func isTransfer(_ text: String) -> Bool {
        let lower = text.lowercased()
        return transferWords.contains { lower.contains($0) }
    }

    static func isPaycheck(_ text: String, keyword: String) -> Bool {
        let lower = text.lowercased()
        let k = keyword.trimmingCharacters(in: .whitespaces).lowercased()
        if !k.isEmpty && lower.contains(k) { return true }
        return ["payroll", "direct dep", "dir dep", "directdep", "salary", "paycheck", "pay day", "payday", "isolved", "adp", "paychex", "gusto"]
            .contains { lower.contains($0) }
    }
}

// MARK: - Sync

extension Store {
    var bankIsLinked: Bool { data.bankConnected }

    @MainActor
    func connectBank(setupToken: String) async throws {
        let access = try await SimpleFIN.claim(setupToken: setupToken)
        Keychain.save(access)
        data.bankConnected = true
        data.bankLastSync = nil
        try await syncBank()
    }

    @MainActor
    func disconnectBank() {
        Keychain.delete()
        data.bankConnected = false
        data.bankAccounts = []
        data.bankLastSync = nil
    }

    /// Pulls recent activity and merges it in. Returns any warnings SimpleFIN sent back.
    @MainActor
    @discardableResult
    func syncBank() async throws -> [String] {
        guard let access = Keychain.load() else {
            data.bankConnected = false
            throw SimpleFINError.badAccessURL
        }
        // SimpleFIN recommends windows of 45 days or less.
        let maxBack = Date().addingTimeInterval(-44 * 86400)
        let since = max(maxBack, (data.bankLastSync ?? maxBack).addingTimeInterval(-7 * 86400))
        let set = try await SimpleFIN.fetch(accessURL: access, since: since)
        merge(set)
        data.bankLastSync = Date()
        checkBudgetAlerts()
        return (set.errors ?? []).filter { !$0.contains("recommended range") }
    }

    @MainActor
    private func merge(_ set: SimpleFIN.AccountSet) {
        var d = data
        // Accounts: keep the user's include/exclude choice.
        for a in set.accounts {
            let bal = Double(a.balance) ?? 0
            let inst = a.org?.name ?? a.org?.domain ?? ""
            if let i = d.bankAccounts.firstIndex(where: { $0.id == a.id }) {
                d.bankAccounts[i].name = a.name
                d.bankAccounts[i].balance = bal
                d.bankAccounts[i].institution = inst
            } else {
                // Savings accounts are off by default so transfers there aren't counted as spending.
                let isSavings = a.name.lowercased().contains("saving")
                d.bankAccounts.append(BankAccount(id: a.id, name: a.name, institution: inst, balance: bal, included: !isSavings))
            }
        }

        let included = Set(d.bankAccounts.filter(\.included).map(\.id))
        let knownTxns = Set(d.transactions.compactMap(\.bankKey))
        let knownCredits = Set(d.bankCredits.map(\.id))
        let categories = d.categories.map(\.name)

        for a in set.accounts where included.contains(a.id) {
            for t in a.transactions ?? [] where t.pending != true {
                guard let amount = Double(t.amount), amount != 0 else { continue }
                let key = "\(a.id)|\(t.id)"
                let date = Date(timeIntervalSince1970: TimeInterval(t.posted))
                let label = [t.payee, t.description].compactMap { $0 }.first { !$0.isEmpty } ?? t.description
                let fullText = [t.payee, t.description, t.memo].compactMap { $0 }.joined(separator: " ")

                if amount > 0 {
                    if !knownCredits.contains(key) {
                        d.bankCredits.append(BankCredit(id: key, date: date, amount: amount,
                                                        description: fullText, accountName: a.name))
                    }
                    continue
                }
                if knownTxns.contains(key) { continue }

                var tx = Transaction(date: date, amount: -amount,
                                     category: Categorizer.guess(text: fullText, mcc: t.mcc, rules: d.categoryRules, categories: categories),
                                     note: label, bankKey: key, merchant: Categorizer.merchantKey(label))
                if Categorizer.isTransfer(fullText) {
                    tx.excluded = true
                    tx.excludedReason = "Transfer or card payment"
                } else if let bill = d.bills.first(where: { $0.amount > 0 && abs($0.amount - tx.amount) <= 1 }) {
                    tx.excluded = true
                    tx.excludedReason = "Matches bill: \(bill.name)"
                }
                d.transactions.append(tx)
            }
        }
        data = d
    }

    /// Change a transaction's category, remember it, and apply it to other transactions from the same merchant.
    func recategorize(_ t: Transaction, to category: String) {
        if let m = t.merchant, !m.isEmpty {
            data.categoryRules[m] = category
            for i in data.transactions.indices where data.transactions[i].merchant == m {
                data.transactions[i].category = category
            }
        } else if let i = data.transactions.firstIndex(where: { $0.id == t.id }) {
            data.transactions[i].category = category
        }
    }

    func setExcluded(_ t: Transaction, _ excluded: Bool) {
        guard let i = data.transactions.firstIndex(where: { $0.id == t.id }) else { return }
        data.transactions[i].excluded = excluded
        data.transactions[i].excludedReason = excluded ? "Marked by you" : nil
    }

    /// Paycheck deposits, combined per day (split direct deposits add up), newest first.
    var paychecks: [(date: Date, amount: Double)] {
        let cal = Calendar.current
        let pay = data.bankCredits.filter { Categorizer.isPaycheck($0.description, keyword: data.paycheckKeyword) }
        let byDay = Dictionary(grouping: pay) { cal.startOfDay(for: $0.date) }
        return byDay.map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }.sorted { $0.0 > $1.0 }
    }
}
