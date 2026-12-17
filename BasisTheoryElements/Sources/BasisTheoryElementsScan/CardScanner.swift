import UIKit
@_spi(CardScan) import BasisTheoryElements

/// The host receives statuses and field names only, never camera frames or card data.
public enum CardScanStatus: String {
    case starting, scanning, progress, filled, cancelled, timeout, denied, unavailable, failed
}

public enum CardScanField: String, CaseIterable {
    case number, expiry, cvc
}

/// Fills the three split card fields from the device camera. One instance serves a form
/// for any number of scans; one scan runs at a time.
@MainActor
public final class CardScanner {
    /// Seconds allowed to capture the card number, between 1 and 600.
    public var timeout: TimeInterval = 60 {
        didSet { timeout = min(600, max(1, timeout)) }
    }
    public var onStatus: ((CardScanStatus, [CardScanField]) -> Void)?
    /// The current zoom and the supported range, relative to the main lens.
    public var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)?
    public var isScanning: Bool { session != nil }

    private let fields: ScanFields
    private var session: ScanSession?

    public init(number: CardNumberUITextField, expiry: CardExpirationDateUITextField,
                cvc: CardVerificationCodeUITextField) {
        fields = ScanFields(number: number, expiry: expiry, cvc: cvc)
    }

    /// Clears the fields and opens the camera: full screen over `host`, or only the
    /// camera inside `preview`, a view in the host's window. Reports `unavailable`
    /// when a field is disabled or read-only, when the number field has co-badged
    /// support (a scanned number gets no BIN lookup, so no network choice), when
    /// the host is off screen, or while another scan runs.
    public func start(from host: UIViewController, preview: UIView? = nil) {
        guard session == nil, fields.accepting, let window = host.viewIfLoaded?.window,
              preview.map({ $0.window === window && !$0.bounds.isEmpty }) ?? true else {
            onStatus?(.unavailable, [])
            return
        }
        fields.clear()
        let session = ScanSession(fields: fields, frames: makeFrameSource(), timeout: timeout) { [weak self] status, captured in
            guard let self = self else { return }
            if status.isTerminal { self.session = nil }
            BasisTheoryElements.logScan(status: status.rawValue, fields: captured.map(\.rawValue))
            self.onStatus?(status, captured)
        }
        session.onZoomChange = { [weak self] zoom, range in self?.onZoomChange?(zoom, range) }
        self.session = session
        session.start(from: host, in: preview)
    }

    public func cancel() {
        session?.end(.cancelled)
    }

    /// Zoom relative to the main lens, between 1 and 2 where the camera allows it.
    public func setZoom(_ factor: CGFloat) {
        guard factor.isFinite else { return }
        session?.setZoom(factor)
    }

    private func makeFrameSource() -> FrameSource {
        #if targetEnvironment(simulator) && DEBUG
        return SyntheticFrameSource()
        #else
        return CameraFrameSource()
        #endif
    }
}

extension CardScanStatus {
    var isTerminal: Bool {
        switch self {
        case .starting, .scanning, .progress: return false
        case .filled, .cancelled, .timeout, .denied, .unavailable, .failed: return true
        }
    }
}
