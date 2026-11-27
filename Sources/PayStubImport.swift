import Foundation
import PDFKit

/// A pay stub read from a PDF, waiting for the user to confirm it.
struct StubDraft: Identifiable {
    var id = UUID()
    var source: String
    var payDate: Date
    var gross: Double
    var net: Double
    var foundGross: Bool
    var foundNet: Bool
}

/// Pulls gross pay, net pay and the pay date out of a pay stub PDF (works with most payroll systems — iSolved, ADP, Paychex, Gusto…).
/// Pay stub layouts vary, so results are always shown to the user to confirm before saving.
enum PayStubParser {
    static let grossLabels = ["Gross Pay", "Gross Earnings", "Total Gross", "Gross Wages", "Total Earnings", "Gross"]
    static let netLabels = ["Net Pay", "Net Check", "Net Amount", "Net Earnings", "Take Home", "Direct Deposit", "Net"]
    static let dateLabels = ["Check Date", "Pay Date", "Payment Date", "Advice Date", "Period End", "Pay Period End", "Period Ending"]

    static let money = try! NSRegularExpression(pattern: #"\$?\s?(\d{1,3}(?:,\d{3})+|\d+)\.\d{2}"#)
    static let date = try! NSRegularExpression(pattern: #"\b(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b"#)

    static func read(url: URL) -> StubDraft {
        let text = PDFDocument(url: url)?.string ?? ""
        let gross = firstValue(after: grossLabels, in: text, matcher: parseMoney)
        let net = firstValue(after: netLabels, in: text, matcher: parseMoney)
        let payDate = firstValue(after: dateLabels, in: text, matcher: parseDate) ?? firstMatch(in: text, matcher: parseDate)
        return StubDraft(source: url.lastPathComponent,
                         payDate: payDate ?? Date(),
                         gross: gross ?? 0, net: net ?? 0,
                         foundGross: gross != nil, foundNet: net != nil)
    }

    /// Finds each label, then the first matching value within the text right after it.
    static func firstValue<T>(after labels: [String], in text: String, matcher: (String) -> T?) -> T? {
        for label in labels {
            var start = text.startIndex
            while let r = text.range(of: label, options: .caseInsensitive, range: start..<text.endIndex) {
                let end = text.index(r.upperBound, offsetBy: 160, limitedBy: text.endIndex) ?? text.endIndex
                if let v = matcher(String(text[r.upperBound..<end])) { return v }
                start = r.upperBound
            }
        }
        return nil
    }

    static func firstMatch<T>(in text: String, matcher: (String) -> T?) -> T? { matcher(text) }

    static func parseMoney(_ s: String) -> Double? {
        let ns = s as NSString
        guard let m = money.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let raw = ns.substring(with: m.range)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespaces)
        return Double(raw)
    }

    static func parseDate(_ s: String) -> Date? {
        let ns = s as NSString
        guard let m = date.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
              let month = Int(ns.substring(with: m.range(at: 1))),
              let day = Int(ns.substring(with: m.range(at: 2))),
              var year = Int(ns.substring(with: m.range(at: 3))) else { return nil }
        if year < 100 { year += 2000 }
        return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
    }
}
