import Foundation

/// When a scan ends on its own: `timeout` with no number, otherwise `filled` once the
/// details settle or the detail window closes.
struct ScanDeadline {
    let numberTimeout: TimeInterval
    let detailWindow: TimeInterval
    let settle: TimeInterval
    private var startedAt: TimeInterval?
    private var firstReadAt: TimeInterval?
    private var lastNewFieldAt: TimeInterval?
    private var fields: [CardScanField] = []

    init(numberTimeout: TimeInterval = 60, detailWindow: TimeInterval = 15, settle: TimeInterval = 3) {
        self.numberTimeout = numberTimeout
        self.detailWindow = detailWindow
        self.settle = settle
    }

    mutating func start(now: TimeInterval) {
        startedAt = now
        firstReadAt = nil
        lastNewFieldAt = nil
        fields = []
    }

    mutating func read(fields: [CardScanField], complete: Bool, now: TimeInterval) -> CardScanStatus? {
        if fields.count == CardScanField.allCases.count && complete { return .filled }
        guard !fields.isEmpty else { return nil }
        if firstReadAt == nil { firstReadAt = now }
        if fields != self.fields {
            self.fields = fields
            lastNewFieldAt = now
        }
        return nil
    }

    func due(now: TimeInterval) -> CardScanStatus? {
        guard let started = startedAt else { return nil }
        guard let first = firstReadAt else { return now - started >= numberTimeout ? .timeout : nil }
        if let last = lastNewFieldAt, now - last >= settle { return .filled }
        return now - first >= detailWindow ? .filled : nil
    }

    func nextCheck() -> TimeInterval? {
        guard let started = startedAt else { return nil }
        guard let first = firstReadAt else { return started + numberTimeout }
        return min(first + detailWindow, (lastNewFieldAt ?? first) + settle)
    }
}
