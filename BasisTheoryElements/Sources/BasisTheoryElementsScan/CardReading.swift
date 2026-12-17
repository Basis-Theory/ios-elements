import Foundation
import BasisTheoryElements

/// One frame's worth of card details, read from the recognized lines of text.
struct CardReading {
    let number: String
    let expiry: String?
    let code: String?

    subscript(field: CardScanField) -> String? {
        switch field {
        case .number: return number
        case .expiry: return expiry
        case .cvc: return code
        }
    }

    static func validNumber(_ text: String) -> Bool {
        guard (12...19).contains(text.count), text.allSatisfy({ $0.isASCII && $0.isNumber }),
              CardBrand.getCardBrand(text: text).maskSatisfied else { return false }
        return luhnChecksum(text) == 0
    }

    private static func luhnChecksum(_ digits: String) -> Int {
        digits.reversed().enumerated().reduce(0) { sum, pair in
            let digit = (pair.element.wholeNumberValue ?? 0) * (pair.offset.isMultiple(of: 2) ? 1 : 2)
            return sum + (digit > 9 ? digit - 9 : digit)
        } % 10
    }

    /// A reading needs exactly one valid card number in the frame; the expiry and the
    /// code are taken only when exactly one candidate of each is present.
    static func parse(_ lines: [String]) -> CardReading? {
        let rows = lines.map { $0.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) }
        let digits = rows.map { $0.filter { !$0.isWhitespace && $0 != "-" } }
        var numbers = Set(digits.filter(validNumber))
        // Two adjacent rows of digit groups, each 4 to 12 digits, may be one
        // wrapped number. A short row under a bare label such as CID or VALID
        // THRU is that label's value and never joins. When two adjacent rows read as a
        // number together and one of them is a number on its own, the frame is
        // ambiguous and reads as no number at all: a 19-digit card never becomes
        // a 16-digit card with a stray code, and a 16-digit card never gains a
        // tail. A date such as 8-32 or 8 32 is not a digit group and never joins.
        let labelled = rows.indices.map { $0 > 0 && isLabel(rows[$0 - 1]) && digits[$0].count <= 4 }
        var ambiguous = false
        for (index, first) in digits.enumerated().dropLast() {
            let second = digits[index + 1]
            guard !labelled[index], !labelled[index + 1],
                  isDigitGroups(rows[index]), isDigitGroups(rows[index + 1]), validNumber(first + second) else { continue }
            if validNumber(first) || validNumber(second) {
                ambiguous = true
            } else if (4...12).contains(first.count) && (4...12).contains(second.count) {
                numbers.insert(first + second)
            }
        }
        guard !ambiguous, numbers.count == 1, let number = numbers.first,
              let brand = CardBrand.getCardBrand(text: number).bestMatchCardBrand else { return nil }
        var dates = Set<String>(), codes = Set<String>()
        func addCode(_ code: String, labeled: Bool = false) {
            if code.count == brand.cvcMaskInput.count && code.allSatisfy({ $0.isASCII && $0.isNumber }) &&
                (labeled || !number.contains(code)) { codes.insert(code) }
        }
        for raw in rows {
            let row = raw.replacingOccurrences(of: Pattern.expiryLabel, with: "", options: .regularExpression)
            let code = raw.replacingOccurrences(of: Pattern.codeLabel, with: "", options: .regularExpression)
            if row == raw { addCode(code, labeled: code != raw) }
            var date = row
            if row != raw && row.range(of: #"^[0-9]{2}(20)?[0-9]{2}$"#, options: .regularExpression) != nil {
                date = String(row.prefix(2)) + "/" + row.dropFirst(2)
            }
            if let suffix = date.range(of: #" +[0-9]{3,4}$"#, options: .regularExpression),
               date[..<suffix.lowerBound].contains("/") && !date[..<suffix.lowerBound].hasSuffix("/") {
                addCode(String(date[suffix]).trimmingCharacters(in: .whitespaces))
                date = String(date[..<suffix.lowerBound])
            }
            if let expiry = futureExpiry(date) { dates.insert(expiry) }
        }
        return CardReading(number: number, expiry: dates.count == 1 ? dates.first : nil,
                           code: codes.count == 1 ? codes.first : nil)
    }

    private static func isDigitGroups(_ row: String) -> Bool {
        row.range(of: Pattern.digitGroups, options: .regularExpression) != nil
    }

    private static func isLabel(_ row: String) -> Bool {
        row.range(of: Pattern.bareLabel, options: .regularExpression) != nil
    }

    private static func futureExpiry(_ date: String) -> String? {
        guard date.range(of: Pattern.date, options: .regularExpression) != nil else { return nil }
        var parts = date.split { !$0.isNumber }
        if parts[0].count == 4 { parts.reverse() }
        guard let month = Int(parts[0]), (1...12).contains(month), let year = Int(parts[1].suffix(2)),
              let end = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2000 + year, month: month + 1, day: 1)),
              end > Date() else { return nil }
        return String(format: "%02d/%02d", month, year)
    }

    private enum Pattern {
        static let expiryLabel = #"^(?:EXP(?:IRES|IRY|IRATION)?(?: *DATE)?|(?:VALID |GOOD )?(?:THRU|THROUGH|UNTIL)|MM */ *YY(?:YY)?)[:. ]*"#
        static let codeLabel = #"^(?:CV[VC]2?|CID|CSC|SECURITY *CODE|CARD *ID)[:. ]*"#
        static let date = #"^(?:[0-9]{1,2} *[/ .-] *(?:20)?[0-9]{2}|20[0-9]{2} *[/.-] *[0-9]{1,2})$"#
        static let digitGroups = #"^[0-9]{3,}(?:[ -]+[0-9]{3,})*$"#
        static let bareLabel = #"^(?:CV[VC]2?|CID|CSC|SECURITY *CODE|CARD *ID|EXP(?:IRES|IRY|IRATION)?(?: *DATE)?|(?:VALID |GOOD )?(?:THRU|THROUGH|UNTIL)|MM */ *YY(?:YY)?)[:. ]*$"#
    }
}
