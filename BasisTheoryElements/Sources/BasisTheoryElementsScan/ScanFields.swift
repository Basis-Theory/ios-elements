import Combine
import UIKit
@_spi(CardScan) import BasisTheoryElements

/// The three fields a scan writes into, and the watch for edits the customer makes.
final class ScanFields {
    private let number: CardNumberUITextField
    private let expiry: CardExpirationDateUITextField
    private let cvc: CardVerificationCodeUITextField
    private var writing = false
    private var edits: [Int] = []
    private var subscriptions = Set<AnyCancellable>()

    init(number: CardNumberUITextField, expiry: CardExpirationDateUITextField, cvc: CardVerificationCodeUITextField) {
        self.number = number
        self.expiry = expiry
        self.cvc = cvc
    }

    private var all: [TextElementUITextField] { [number, expiry, cvc] }

    // Co-badged support needs a network choice from a BIN lookup, which a scanned
    // number never gets, so such a field is not scanned at all (as on web).
    var accepting: Bool {
        all.allSatisfy(\.acceptsScanInput) && (number.coBadgedSupport?.isEmpty ?? true)
    }

    var complete: Bool { all.allSatisfy { $0.metadata.valid && $0.metadata.complete } }

    func clear() {
        write { all.forEach { if !$0.metadata.empty { $0.text = "" } } }
    }

    func write(_ value: String, to field: CardScanField) {
        write { element(for: field).setScannedValue(value) }
    }

    /// Calls `onEdit` when a value changes other than through this object. Metadata
    /// refreshes, such as a BIN lookup landing, send events without changing the value.
    func watchEdits(_ onEdit: @escaping () -> Void) {
        subscriptions.removeAll()
        remember()
        for (index, field) in all.enumerated() {
            field.subject.sink(receiveCompletion: { _ in }) { [weak self] event in
                guard let self = self, !self.writing, event.type == "textChange",
                      field.editCount != self.edits[index] else { return }
                onEdit()
            }.store(in: &subscriptions)
        }
    }

    func unwatch() {
        subscriptions.removeAll()
    }

    private func write(_ body: () -> Void) {
        writing = true
        body()
        writing = false
        remember()
    }

    private func remember() {
        edits = all.map(\.editCount)
    }

    private func element(for field: CardScanField) -> TextElementUITextField {
        switch field {
        case .number: return number
        case .expiry: return expiry
        case .cvc: return cvc
        }
    }
}
