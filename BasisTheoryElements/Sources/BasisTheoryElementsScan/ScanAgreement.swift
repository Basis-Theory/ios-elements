import Foundation

/// A field is captured once two readings agree within `window` seconds. The number is
/// captured first; details count only in frames that show the captured number.
struct ScanAgreement {
    private(set) var number: String?
    private(set) var expiry: String?
    private(set) var code: String?
    private let window: TimeInterval = 1.8
    private var previous: CardReading?
    private var lastTime: TimeInterval = 0
    private var dateTime: TimeInterval = 0, codeTime: TimeInterval = 0
    private var priorDate: String?, priorCode: String?

    var fields: [CardScanField] {
        CardScanField.allCases.filter { self[$0] != nil }
    }

    subscript(field: CardScanField) -> String? {
        switch field {
        case .number: return number
        case .expiry: return expiry
        case .cvc: return code
        }
    }

    /// Returns the captured details once the number is captured, otherwise nil.
    mutating func observe(_ reading: CardReading, at now: TimeInterval) -> CardReading? {
        if let number = number, number != reading.number { return nil }
        if number == nil && (previous?.number != reading.number || now - lastTime > window) {
            priorDate = nil
            priorCode = nil
        } else if reading.number == previous?.number {
            number = reading.number
        }
        previous = reading
        lastTime = now
        if let date = reading.expiry {
            if number != nil && priorDate == date && now - dateTime <= window { expiry = date }
            priorDate = date
            dateTime = now
        }
        if let candidate = reading.code {
            if number != nil && priorCode == candidate && now - codeTime <= window { code = candidate }
            priorCode = candidate
            codeTime = now
        }
        guard let number = number else { return nil }
        return CardReading(number: number, expiry: expiry, code: code)
    }
}
