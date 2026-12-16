import AVFoundation
@_spi(CardScan) import BasisTheoryElements
import CoreImage
import Combine
import UIKit
import Vision

// The host receives lifecycle and field names only, never OCR text or pixels.
public enum CardScanStatus: String {
    case starting, scanning, progress, filled, partial, cancelled, denied, unavailable, failed, timedOut
}

struct CardReading {
    let number: String
    let expiry: String?
    let code: String?

    static func validNumber(_ text: String) -> Bool {
        guard (12...19).contains(text.count), text.allSatisfy({ $0.isASCII && $0.isNumber }),
              CardBrand.getCardBrand(text: text).maskSatisfied else { return false }
        return text.reversed().enumerated().reduce(0) { sum, pair in
            let n = (pair.element.wholeNumberValue ?? 0) * (pair.offset.isMultiple(of: 2) ? 1 : 2)
            return sum + (n > 9 ? n - 9 : n)
        }.isMultiple(of: 10)
    }

    static func parse(_ lines: [String]) -> CardReading? {
        let rows = lines.map { $0.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) }
        let digits = rows.map { $0.filter { !$0.isWhitespace && $0 != "-" } }
        var numbers = Set(digits.filter(validNumber))
        for (a,b) in zip(digits, digits.dropFirst()) where (4...12).contains(a.count) && (4...12).contains(b.count) {
            if validNumber(a + b) { numbers.insert(a + b) }
        }
        guard numbers.count == 1, let number = numbers.first,
              let brand = CardBrand.getCardBrand(text: number).bestMatchCardBrand else { return nil }
        var dates = Set<String>(), codes = Set<String>()
        func addCode(_ code: String, labeled: Bool = false) {
            if code.count == brand.cvcMaskInput.count && code.allSatisfy({ $0.isASCII && $0.isNumber }) &&
                (labeled || !number.contains(code)) { codes.insert(code) }
        }
        for raw in rows {
            let row = raw.replacingOccurrences(of: #"^(?:EXP(?:IRES|IRY|IRATION)?(?: *DATE)?|(?:VALID |GOOD )?(?:THRU|THROUGH|UNTIL)|MM */ *YY(?:YY)?)[:. ]*"#, with: "", options: .regularExpression)
            let code = raw.replacingOccurrences(of: #"^(?:CV[VC]2?|CID|CSC|SECURITY *CODE|CARD *ID)[:. ]*"#, with: "", options: .regularExpression)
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
            guard date.range(of: #"^(?:[0-9]{1,2} *[/ .-] *(?:20)?[0-9]{2}|20[0-9]{2} *[/.-] *[0-9]{1,2})$"#, options: .regularExpression) != nil else { continue }
            var parts = date.split { !$0.isNumber }
            if parts[0].count == 4 { parts.reverse() }
            guard let month = Int(parts[0]), (1...12).contains(month), let year = Int(parts[1].suffix(2)),
                  let end = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2000 + year, month: month + 1, day: 1)),
                  end > Date() else { continue }
            dates.insert(String(format: "%02d/%02d", month, year))
        }
        return CardReading(number: number, expiry: dates.count == 1 ? dates.first : nil,
                           code: codes.count == 1 ? codes.first : nil)
    }
}

struct ScanAgreement {
    var number: String?
    var expiry: String?
    var code: String?
    private var previous: CardReading?
    private var lastTime = 0.0
    private var dateTime = 0.0, codeTime = 0.0
    private var priorDate: String?, priorCode: String?
    var fields: [String] {
        (number == nil ? [] : ["number"]) + (expiry == nil ? [] : ["expiry"]) + (code == nil ? [] : ["cvc"])
    }
    mutating func observe(_ row: CardReading, at now: Double) -> CardReading? {
        if let number = number, number != row.number { return nil }
        if number == nil && (previous?.number != row.number || now - lastTime > 1.8) {
            priorDate = nil
            priorCode = nil
        } else if row.number == previous?.number { number = row.number }
        previous = row
        lastTime = now
        if let date = row.expiry {
            if number != nil && priorDate == date && now - dateTime <= 1.8 { expiry = date }
            priorDate = date
            dateTime = now
        }
        if let candidate = row.code {
            if number != nil && priorCode == candidate && now - codeTime <= 1.8 { code = candidate }
            priorCode = candidate
            codeTime = now
        }
        guard let pan = number else { return nil }
        return CardReading(number: pan, expiry: expiry, code: code)
    }
}

struct ScanDeadline {
    let numberTimeout: TimeInterval
    let detailTimeout: TimeInterval
    let settle: TimeInterval
    private var startedAt: TimeInterval?
    private var firstReadAt: TimeInterval?
    private var lastNewFieldAt: TimeInterval?
    private var fields: [String] = []

    init(numberTimeout: TimeInterval = 20, detailTimeout: TimeInterval = 10, settle: TimeInterval = 3) {
        self.numberTimeout = numberTimeout
        self.detailTimeout = detailTimeout
        self.settle = settle
    }

    mutating func start(now: TimeInterval) {
        startedAt = now
        firstReadAt = nil
        lastNewFieldAt = nil
        fields = []
    }

    mutating func read(fields: [String], complete: Bool, now: TimeInterval) -> CardScanStatus? {
        if fields.count == 3 && complete { return .filled }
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
        guard let first = firstReadAt else { return now - started >= numberTimeout ? .timedOut : nil }
        if let last = lastNewFieldAt, now - last >= settle { return .partial }
        return now - first >= detailTimeout ? .partial : nil
    }

    func nextCheck() -> TimeInterval? {
        guard let started = startedAt else { return nil }
        guard let first = firstReadAt else { return started + numberTimeout }
        return min(first + detailTimeout, (lastNewFieldAt ?? first) + settle)
    }
}

enum ScanZoom {
    static func initial(distanceMM: Int, limit: CGFloat) -> CGFloat {
        distanceMM >= 150 && limit >= 1.5 ? 1.5 : 1
    }

    static func factor(_ requested: CGFloat, base: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        min(maximum, max(minimum, base * min(2, max(1, requested))))
    }
}

private final class ScanView: UIView {
    var detached: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { detached?() }
    }
}

public final class CardScanner: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    #if targetEnvironment(macCatalyst)
    // Accessed only by the serial capture queue. Never retain a frame for retries.
    private let protectedPreview = AVSampleBufferDisplayLayer()
    private let renderer = CIContext(options: [.cacheIntermediates: false])
    private var turns: Int?
    private var manualRotation = false
    private var frameIndex = 0
    private var foundOrientation = false
    private var needsDetails = false

    @objc private func rotateCamera() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.manualRotation = true
            self.turns = ((self.turns ?? 0) + 1) % 4
        }
    }

    // Vision can decode upside-down text. Use the direction of the longest
    // numeric line to correct the preview, even when OCR already succeeded.
    private static func uprightTurns(_ observations: [VNRecognizedTextObservation]) -> Int? {
        var best = 3
        var result: Int?
        for observation in observations {
            guard let text = observation.topCandidates(1).first else { continue }
            let count = text.string.filter(\.isNumber).count
            guard count > best else { continue }
            best = count
            let dx = observation.topRight.x - observation.topLeft.x
            let dy = observation.topRight.y - observation.topLeft.y
            result = abs(dx) >= abs(dy) ? (dx >= 0 ? 0 : 2) : (dy > 0 ? 1 : 3)
        }
        return result
    }

    private func readMacFrame(_ buffer: CVPixelBuffer, sample: CMSampleBuffer) {
        let raw = CIImage(cvPixelBuffer: buffer)
        let displayed = turns ?? (raw.extent.height > raw.extent.width ? 1 : 0)
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        let visible = raw.oriented(orientations[displayed])
        guard let image = renderer.createCGImage(visible, from: visible.extent) else { return }
        if turns == nil { turns = displayed }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.active else { return }
            let layer = self.protectedPreview
            if layer.status == .failed { layer.flush() }
            guard layer.isReadyForMoreMediaData else { return }
            layer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(displayed) * .pi / 2))
            let size = self.preview.bounds.size
            let bounds = displayed.isMultiple(of: 2) ? size : CGSize(width: size.height, height: size.width)
            layer.bounds = CGRect(origin: .zero, size: bounds)
            layer.position = CGPoint(x: size.width / 2, y: size.height / 2)
            layer.enqueue(sample)
        }
        // Probe alternate rotations without flipping the preview on missed frames.
        let offsets = [0, 0, 2, 0, 1, 0, 3]
        let offset: Int
        if foundOrientation || manualRotation {
            offset = needsDetails && frameIndex % 2 == 1 ? 2 : 0
        } else {
            offset = offsets[frameIndex % offsets.count]
        }
        frameIndex += 1
        let candidate = (displayed + offset) % 4
        let handler = VNImageRequestHandler(cgImage: image, orientation: orientations[offset])
        recognize(handler, height: 1, rotation: candidate)
    }
    #endif

    /// Pass one instance per inline scan to render only the SDK camera in previewIn.
    /// The host owns the buttons. No frames or card values cross this interface.
    @MainActor public final class Controls {
        fileprivate weak var scanner: CardScanner?
        fileprivate let initialZoom: CGFloat
        public var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)?

        public init(initialZoom: CGFloat = 1) {
            self.initialZoom = initialZoom.isFinite ? initialZoom : 1
        }

        public func setZoom(_ value: CGFloat) {
            guard value.isFinite else { return }
            scanner?.setZoom(value)
        }

        public func cancel() { scanner?.close() }

        #if targetEnvironment(macCatalyst)
        public func rotate() { scanner?.rotateCamera() }
        #endif
    }

    private var controls: Controls?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.basistheory.cardscan")
    private let preview = UIImageView()
    private let message = UILabel()
    private let zoomControls = UISegmentedControl(items: ["1×", "1.5×", "2×"])
    private var zoomBase: CGFloat = 1
    private var pinchStart: CGFloat = 1
    private var camera: AVCaptureDevice?
    private var layer: AVCaptureVideoPreviewLayer?
    private var agreement = ScanAgreement()
    private var deadline = ScanDeadline()
    private var deadlineCheck: DispatchWorkItem?
    private var writing = false
    private var replaced = false
    private var started = false
    private var embedded = false
    private var active = true
    private var subscriptions = Set<AnyCancellable>()
    private var commit: ((CardReading) -> Void)?
    private var report: ((CardScanStatus, [String]) -> Void)?

    public static func present(from host: UIViewController, number: CardNumberUITextField,
                               expiry: CardExpirationDateUITextField, cvc: CardVerificationCodeUITextField,
                               previewIn container: UIView? = nil,
                               controls: Controls? = nil,
                               completion: @escaping (CardScanStatus, [String]) -> Void) {
        if controls != nil && container == nil {
            completion(.unavailable, [])
            return
        }
        if let target = container, target.window == nil || target.bounds.isEmpty {
            completion(.unavailable, [])
            return
        }
        let fields: [TextElementUITextField] = [number, expiry, cvc]
        func available() -> Bool {
            host.viewIfLoaded?.window != nil &&
            !host.children.contains { $0 is CardScanner } &&
            fields.allSatisfy { $0.acceptsScanInput } &&
            (container == nil || (container?.window === host.view.window && container?.bounds.isEmpty == false))
        }
        guard available(), host.presentedViewController == nil else { completion(.unavailable, []); return }
        let start = {
            guard available() else { completion(.unavailable, []); return }
            guard controls?.scanner == nil else { completion(.unavailable, []); return }
            let scanner = CardScanner()
            scanner.controls = controls
            controls?.scanner = scanner
            scanner.modalPresentationStyle = .fullScreen
            scanner.report = completion
            scanner.commit = { [weak scanner] reading in
                guard fields.allSatisfy({ $0.acceptsScanInput }),
                      number.acceptsScannedNumber(reading.number) else {
                    scanner?.finish(.failed)
                    return
                }
                guard let scanner = scanner else { return }
                scanner.writing = true
                defer { scanner.writing = false }
                // Field changes synchronously notify the host. Invalidate stale
                // details before exposing a replacement number to any subscriber.
                if !scanner.replaced {
                    scanner.replaced = true
                    fields.forEach { $0.protectScanInput() }
                    if !cvc.metadata.empty { cvc.text = "" }
                    guard scanner.active else { return }
                    if !expiry.metadata.empty { expiry.text = "" }
                    guard scanner.active else { return }
                    number.applyScannedNumber(reading.number)
                }
                guard scanner.active else { return }
                expiry.text = reading.expiry ?? ""
                guard scanner.active else { return }
                cvc.text = reading.code ?? ""
                guard scanner.active else { return }
                let names = scanner.agreement.fields
                let complete = fields.allSatisfy({ $0.metadata.valid && $0.metadata.complete })
                if scanner.deadline.read(fields: names, complete: complete, now: ProcessInfo.processInfo.systemUptime) == .filled {
                    scanner.finish(.filled, names)
                } else {
                    scanner.message.text = reading.expiry == nil ? "Show the number and expiry together." : "Show the number and security code together."
                    scanner.armDeadline()
                    scanner.report?(.progress, names)
                }
            }
            host.view.endEditing(true)
            for field in fields {
                field.subject.sink(receiveCompletion: { _ in }, receiveValue: { [weak scanner] event in
                    if event.type == "textChange" && scanner?.writing == false { scanner?.finish(.cancelled) }
                }).store(in: &scanner.subscriptions)
            }
            completion(.starting, [])
            guard scanner.active else { return }
            if let target = container {
                scanner.embedded = true
                host.addChild(scanner)
                scanner.view.frame = target.bounds
                scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                target.addSubview(scanner.view)
                scanner.didMove(toParent: host)
                scanner.startOnce()
            } else {
                host.present(scanner, animated: true)
            }
        }
        if fields.allSatisfy({ $0.metadata.empty }) { start(); return }
        let alert = UIAlertController(title: "Replace card?", message: "A successful scan clears the old expiry and security code.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completion(.cancelled, []) })
        alert.addAction(UIAlertAction(title: "Replace", style: .destructive) { _ in start() })
        host.present(alert, animated: true)
    }

    public override func loadView() {
        let root = ScanView()
        root.detached = { [weak self] in
            guard let self = self, self.embedded, self.active else { return }
            self.finish(.cancelled)
        }
        view = root
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.12, blue: 0.16, alpha: 1)
        let title = UILabel()
        title.font = .boldSystemFont(ofSize: 29)
        title.text = "Scan card"
        title.textColor = .white
        message.numberOfLines = 0
        message.textColor = .white
        message.text = "Show the card number, expiry and security code."
        let cancel = UIButton(type: .system)
        cancel.setTitle("Cancel and type", for: .normal)
        cancel.tintColor = .systemMint
        cancel.addTarget(self, action: #selector(close), for: .touchUpInside)
        zoomControls.isHidden = true
        zoomControls.accessibilityLabel = "Camera zoom"
        zoomControls.backgroundColor = .white.withAlphaComponent(0.18)
        zoomControls.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
        zoomControls.setTitleTextAttributes([.foregroundColor: UIColor.black], for: .selected)
        zoomControls.addTarget(self, action: #selector(chooseZoom), for: .valueChanged)
        preview.isUserInteractionEnabled = true
        preview.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        preview.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus(_:))))
        if controls != nil {
            preview.frame = view.bounds
            preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            preview.contentMode = .scaleAspectFit
            preview.clipsToBounds = true
            view.addSubview(preview)
            return
        }
        let stack = UIStackView(arrangedSubviews: [title, message, preview, zoomControls, cancel])
        #if targetEnvironment(macCatalyst)
        let rotate = UIButton(type: .system)
        rotate.setTitle("Rotate camera 90°", for: .normal)
        rotate.tintColor = .systemMint
        rotate.addTarget(self, action: #selector(rotateCamera), for: .touchUpInside)
        stack.insertArrangedSubview(rotate, at: 3)
        preview.contentMode = .scaleAspectFit
        #endif
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        preview.layer.cornerRadius = 16
        preview.clipsToBounds = true
        title.isHidden = embedded
        let width = stack.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40)
        width.priority = .defaultHigh
        width.isActive = true
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40),
            stack.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            preview.heightAnchor.constraint(equalTo: preview.widthAnchor, multiplier: 0.5625)
        ])
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layer?.frame = preview.bounds
        updateOrientation()
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if active { finish(.cancelled) }
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startOnce()
    }

    private func startOnce() {
        guard active, !started else { return }
        started = true
        #if targetEnvironment(simulator) && DEBUG
        // The replay clock and the simulator's CPU time advance independently.
        deadline = ScanDeadline(numberTimeout: 60, detailTimeout: 25)
        #endif
        deadline.start(now: ProcessInfo.processInfo.systemUptime)
        armDeadline()
        #if targetEnvironment(simulator) && DEBUG
        observeBackground()
        report?(.scanning, [])
        message.text = "Simulator • Synthetic frames\nReading with Apple Vision"
        fixture(0)
        #else
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self, self.active else { return }
                guard granted else { self.finish(.denied); return }
                guard UIApplication.shared.applicationState == .active else { self.finish(.cancelled); return }
                self.observeBackground()
                self.startCamera()
            }
        }
        #endif
    }

    private func armDeadline() {
        deadlineCheck?.cancel()
        guard active, let at = deadline.nextCheck() else { return }
        let check = DispatchWorkItem { [weak self] in
            guard let self = self, self.active else { return }
            if let status = self.deadline.due(now: ProcessInfo.processInfo.systemUptime) {
                self.finish(status, status == .partial ? self.agreement.fields : [])
            } else {
                self.armDeadline()
            }
        }
        deadlineCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - ProcessInfo.processInfo.systemUptime), execute: check)
    }

    private func observeBackground() {
        NotificationCenter.default.addObserver(self, selector: #selector(close),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    private func updateOrientation() {
        #if !targetEnvironment(macCatalyst)
        guard let ui = view.window?.windowScene?.interfaceOrientation,
              let orientation = AVCaptureVideoOrientation(rawValue: ui.rawValue) else { return }
        layer?.connection?.videoOrientation = orientation
        session.outputs.first?.connection(with: .video)?.videoOrientation = orientation
        #endif
    }

    private func configureCamera(_ device: AVCaptureDevice) {
        camera = device
        // A triple or dual-wide camera starts on ultra-wide. Its first switch
        // factor corresponds to the main lens (1× in the Camera app).
        let wide = device.constituentDevices.first { $0.deviceType == .builtInWideAngleCamera }
        if let factor = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            zoomBase = CGFloat(factor.doubleValue)
        }
        let limit = device.maxAvailableVideoZoomFactor / zoomBase
        zoomControls.isHidden = limit < 1.5
        zoomControls.setEnabled(limit >= 2, forSegmentAt: 2)
        // Give long-focus main lenses room to focus without shrinking the text.
        let distance = (wide ?? device).minimumFocusDistance
        setZoom(controls?.initialZoom ?? ScanZoom.initial(distanceMM: distance, limit: limit))
        focusCamera(at: CGPoint(x: 0.5, y: 0.5))
    }

    @objc private func chooseZoom() {
        setZoom(1 + CGFloat(zoomControls.selectedSegmentIndex) / 2)
    }

    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        guard let camera = camera else { return }
        if gesture.state == .began { pinchStart = camera.videoZoomFactor / zoomBase }
        if gesture.state == .changed { setZoom(pinchStart * gesture.scale) }
    }

    private func setZoom(_ requested: CGFloat) {
        guard let device = camera, (try? device.lockForConfiguration()) != nil else { return }
        let factor = ScanZoom.factor(requested, base: zoomBase, minimum: device.minAvailableVideoZoomFactor,
                                     maximum: device.maxAvailableVideoZoomFactor)
        device.videoZoomFactor = factor
        device.unlockForConfiguration()
        let minimum = max(1, device.minAvailableVideoZoomFactor / zoomBase)
        let maximum = max(minimum, min(2, device.maxAvailableVideoZoomFactor / zoomBase))
        controls?.onZoomChange?(factor / zoomBase, minimum...maximum)
        zoomControls.selectedSegmentIndex = [CGFloat(1), 1.5, 2].firstIndex {
            abs($0 - factor / zoomBase) < 0.01
        } ?? UISegmentedControl.noSegment
    }

    @objc private func focus(_ gesture: UITapGestureRecognizer) {
        guard let layer = layer else { return }
        focusCamera(at: layer.captureDevicePointConverted(fromLayerPoint: gesture.location(in: preview)))
    }

    private func focusCamera(at point: CGPoint) {
        guard let device = camera, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        if device.isFocusModeSupported(.continuousAutoFocus) {
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            device.focusMode = .continuousAutoFocus
        }
        if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposurePointOfInterest = point
            device.exposureMode = .continuousAutoExposure
        }
    }

    private func startCamera() {
        let output = AVCaptureVideoDataOutput()
        #if targetEnvironment(macCatalyst)
        let device = AVCaptureDevice.default(for: .video)
        #else
        let devices: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: devices, mediaType: .video, position: .back)
        let device = discovery.devices.first
        #endif
        guard let camera = device,
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            finish(.unavailable); return
        }
        session.addInput(input)
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        guard session.canAddOutput(output) else { finish(.unavailable); return }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        #if targetEnvironment(macCatalyst)
        protectedPreview.videoGravity = .resizeAspect
        protectedPreview.preventsCapture = true
        preview.layer.addSublayer(protectedPreview)
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        #else
        configureCamera(camera)
        output.connection(with: .video)?.videoOrientation = .portrait
        let live = AVCaptureVideoPreviewLayer(session: session)
        live.videoGravity = .resizeAspectFill
        live.connection?.videoOrientation = .portrait
        live.frame = preview.bounds
        preview.layer.addSublayer(live)
        layer = live
        updateOrientation()
        #endif
        guard active else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(cameraFailed),
                                               name: .AVCaptureSessionRuntimeError, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(cameraFailed),
                                               name: .AVCaptureSessionWasInterrupted, object: session)
        queue.async { [weak self, session] in
            session.startRunning()
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.active else { return }
                guard session.isRunning else { self.finish(.unavailable); return }
                self.report?(.scanning, [])
            }
        }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                              from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        #if targetEnvironment(macCatalyst)
        readMacFrame(buffer, sample: sampleBuffer)
        #else
        let height = min(1, CGFloat(CVPixelBufferGetWidth(buffer)) / CGFloat(CVPixelBufferGetHeight(buffer)) * 0.5625)
        recognize(VNImageRequestHandler(cvPixelBuffer: buffer), height: height)
        #endif
    }

    private func recognize(_ handler: VNImageRequestHandler, height: CGFloat, rotation: Int = 0,
                           frameTime: Double = ProcessInfo.processInfo.systemUptime) {
        let request = VNRecognizeTextRequest()
        #if targetEnvironment(simulator) && DEBUG
        // Shared runners may not have a usable Metal device.
        request.usesCPUOnly = true
        #endif
        request.minimumTextHeight = 0.012
        request.usesLanguageCorrection = false
        request.recognitionLevel = .accurate
        request.regionOfInterest = CGRect(x: 0, y: (1-height)/2, width: 1, height: height)
        do { try handler.perform([request]) } catch {
            DispatchQueue.main.async { [weak self] in self?.finish(.failed) }
            return
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
            .filter { $0.confidence >= 0.6 }.map(\.string)
        #if targetEnvironment(macCatalyst)
        let reading = CardReading.parse(lines)
        if !foundOrientation {
            guard reading != nil else { return }
            if !manualRotation, let adjustment = Self.uprightTurns(request.results ?? []) {
                turns = (rotation + adjustment) % 4
            }
            foundOrientation = true
        }
        needsDetails = reading?.expiry == nil || reading?.code == nil
        #endif
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.active,
                  let current = CardReading.parse(lines) else { return }
            if let number = self.agreement.number, current.number != number {
                self.finish(.cancelled)
                return
            }
            let before = self.agreement.fields
            guard let stable = self.agreement.observe(current, at: frameTime) else {
                self.message.text = "Checking the number…"
                return
            }
            if before != self.agreement.fields { self.commit?(stable) }
        }
    }

    #if targetEnvironment(simulator) && DEBUG
    private func fixture(_ index: Int) {
        guard active else { return }
        guard index < 9 else {
            if agreement.number == nil { finish(.timedOut) }
            return
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 960, height: 540), format: format).image { ctx in
            if ProcessInfo.processInfo.arguments.contains("-denseScan") {
                UIColor(red: 0.16, green: 0.15, blue: 0.32, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 960, height: 540))
                for (text, x, y, size) in [("TEST CARD", 96, 64, 30), ("4000 0000", 96, 136, 52),
                                           ("0000 0002", 96, 204, 52), ("VALID", 96, 284, 18),
                                           ("THRU", 96, 306, 18), ("08/34", 156, 284, 36),
                                           ("123", 474, 284, 36), ("REWARDS  XY987654", 96, 350, 24)] {
                    (text as NSString).draw(at: CGPoint(x: x + index, y: y), withAttributes: [
                        .font: UIFont.boldSystemFont(ofSize: CGFloat(size)), .foregroundColor: UIColor.white])
                }
                return
            }
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 960, height: 540))
            let arguments = ProcessInfo.processInfo.arguments
            let variant = arguments.firstIndex(of: "-scanFixture").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } ?? "full"
            let fixtures: [String: Set<String>] = ["no-cvv": ["123"], "no-expiry": ["12/32"], "number-only": ["12/32", "123"],
                                                   "no-number": ["4242 4242 4242 4242"]]
            let omitted = fixtures[variant] ?? []
            for (text, y) in [("TEST CARD", 66), ("4242 4242 4242 4242", 216), ("12/32", 316), ("123", 416)] where !omitted.contains(text) {
                (text as NSString).draw(at: CGPoint(x: 60 + index, y: y), withAttributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: 60, weight: .regular), .foregroundColor: UIColor.black])
            }
        }
        preview.image = image
        if ProcessInfo.processInfo.arguments.contains("-holdScan") { return }
        guard let cg = image.cgImage else { finish(.failed); return }
        queue.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            // Synthetic playback has a fixed timeline even when Vision runs
            // slower than real time on a shared simulator runner.
            self?.recognize(VNImageRequestHandler(cgImage: cg), height: 1, frameTime: Double(index) * 0.37)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self?.fixture(index + 1) }
        }
    }
    #endif

    @objc private nonisolated func cameraFailed() {
        DispatchQueue.main.async { [weak self] in self?.finish(.unavailable) }
    }

    @objc private func close() { finish(.cancelled) }

    private func finish(_ status: CardScanStatus, _ fields: [String] = [], after: (() -> Void)? = nil) {
        guard active else { return }
        active = false
        deadlineCheck?.cancel()
        deadlineCheck = nil
        NotificationCenter.default.removeObserver(self)
        controls?.scanner = nil
        controls = nil
        preview.isHidden = true
        preview.image = nil
        #if targetEnvironment(macCatalyst)
        protectedPreview.flushAndRemoveImage()
        protectedPreview.removeFromSuperlayer()
        #endif
        layer?.removeFromSuperlayer()
        queue.async { [session] in session.stopRunning() }
        commit = nil
        subscriptions.removeAll()
        let reported = fields.isEmpty ? agreement.fields : fields
        agreement = ScanAgreement()
        let callback = report
        report = nil
        if embedded {
            willMove(toParent: nil)
            view.removeFromSuperview()
            removeFromParent()
            callback?(status, reported)
        } else if presentingViewController != nil {
            dismiss(animated: true) { callback?(status, reported); after?() }
        } else {
            callback?(status, reported)
        }
    }
}
