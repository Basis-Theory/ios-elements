import UIKit

/// One scan: frames in, confirmed fields written, one terminal status out.
final class ScanSession {
    var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)?
    private(set) var active = true

    private let fields: ScanFields
    private let frames: FrameSource
    private let report: (CardScanStatus, [CardScanField]) -> Void
    private let preview = ScanPreviewView()
    private var screen: ScanViewController?
    private var agreement = ScanAgreement()
    private var deadline: ScanDeadline
    private var deadlineCheck: DispatchWorkItem?
    // A scan outlives a host that drops its CardScanner: the screen stays
    // dismissible and the deadline keeps running until the scan ends.
    private var keepAlive: ScanSession?

    init(fields: ScanFields, frames: FrameSource, timeout: TimeInterval,
         report: @escaping (CardScanStatus, [CardScanField]) -> Void) {
        self.fields = fields
        self.frames = frames
        self.report = report
        deadline = ScanDeadline(numberTimeout: timeout)
    }

    func start(from host: UIViewController, in container: UIView?) {
        keepAlive = self
        fields.watchEdits { [weak self] in self?.end(.cancelled) }
        preview.zoom = { [weak self] in self?.frames.zoom ?? 1 }
        preview.onZoomRequest = { [weak self] in self?.setZoom($0) }
        preview.onTap = { [weak self] in self?.frames.focus(at: $0) }
        frames.onZoomChange = { [weak self] zoom, range in
            self?.screen?.showZoom(zoom, range: range)
            self?.onZoomChange?(zoom, range)
        }
        report(.starting, [])
        guard active else { return }
        if let container = container {
            preview.frame = container.bounds
            preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.addSubview(preview)
            preview.onDetach = { [weak self] in self?.end(.cancelled) }
        } else {
            let screen = ScanViewController(preview: preview)
            screen.onCancel = { [weak self] in self?.end(.cancelled) }
            screen.onZoom = { [weak self] in self?.setZoom($0) }
            screen.onDismissed = { [weak self] in self?.end(.cancelled) }
            self.screen = screen
            host.present(screen, animated: true)
        }
        deadline.start(now: now)
        armDeadline()
        frames.start(in: preview, onLines: { [weak self] lines, time in self?.observe(lines, at: time) },
                     onEvent: { [weak self] event in self?.handle(event) })
    }

    func setZoom(_ factor: CGFloat) {
        frames.setZoom(factor)
    }

    func end(_ status: CardScanStatus) {
        guard active else { return }
        active = false
        deadlineCheck?.cancel()
        NotificationCenter.default.removeObserver(self)
        frames.stop()
        fields.unwatch()
        preview.onDetach = nil
        preview.removeFromSuperview()
        let captured = agreement.fields
        let callback = report
        if let screen = screen, screen.presentingViewController != nil {
            screen.onDismissed = nil
            screen.dismiss(animated: true) { callback(status, captured) }
        } else {
            callback(status, captured)
        }
        keepAlive = nil
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func observe(_ lines: [String], at time: TimeInterval) {
        guard active, let reading = CardReading.parse(lines) else { return }
        let before = agreement.fields
        guard let confirmed = agreement.observe(reading, at: time) else {
            if before.isEmpty { screen?.hint = ScanHint.checking }
            return
        }
        let captured = agreement.fields
        guard captured != before else { return }
        for field in captured where !before.contains(field) {
            guard let value = confirmed[field] else { continue }
            fields.write(value, to: field)
            // Field events reach the host synchronously, and it may cancel from there.
            guard active else { return }
        }
        if deadline.read(fields: captured, complete: fields.complete, now: now) == .filled {
            end(.filled)
            return
        }
        screen?.hint = ScanHint.next(after: captured)
        armDeadline()
        report(.progress, captured)
    }

    private func handle(_ event: FrameSourceEvent) {
        switch event {
        case .running:
            // Registered only once the camera runs: the permission prompt itself
            // resigns the app, and must not cancel the scan it is asking for.
            NotificationCenter.default.addObserver(self, selector: #selector(resignActive),
                                                   name: UIApplication.willResignActiveNotification, object: nil)
            report(.scanning, [])
        case .denied: end(.denied)
        case .unavailable: end(.unavailable)
        case .failed: end(.failed)
        case .exhausted: if agreement.fields.isEmpty { end(.timeout) }
        }
    }

    private func armDeadline() {
        deadlineCheck?.cancel()
        guard active, let at = deadline.nextCheck() else { return }
        let check = DispatchWorkItem { [weak self] in
            guard let self = self, self.active else { return }
            if let status = self.deadline.due(now: self.now) {
                self.end(status)
            } else {
                self.armDeadline()
            }
        }
        deadlineCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - now), execute: check)
    }

    @objc private func resignActive() {
        end(.cancelled)
    }
}
