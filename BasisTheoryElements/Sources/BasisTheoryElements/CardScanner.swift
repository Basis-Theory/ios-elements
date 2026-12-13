import AVFoundation
import Combine
import UIKit
import Vision

// This experiment accepts synthetic fixtures only. Never pass recognized strings
// to the presenting application, including on failure.
public enum CardScanStatus: String {
    case filled, cancelled, denied, unavailable, failed, timedOut
}

struct CardReading {
    let number: String
    let expiry: String?

    static func parse(_ lines: [String]) -> CardReading? {
        let rows = lines.map { $0.filter { !$0.isWhitespace && $0 != "-" } }
        let numbers = rows.filter { $0.count >= 13 && $0.allSatisfy(\.isNumber) }
        guard numbers.count == 1, let number = numbers.first,
              ["4242424242424242", "5555555555554444", "378282246310005"].contains(number)
        else { return nil }
        let dates = rows.filter { $0.contains("/") }
        guard dates.count == 1, let date = dates.first,
              date.range(of: #"^(0[1-9]|1[0-2])/(20)?[0-9]{2}$"#, options: .regularExpression) != nil,
              let month = Int(date.prefix(2)), let year = Int(date.suffix(2)),
              let end = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2000 + year, month: month + 1, day: 1)),
              end > Date() else { return CardReading(number: number, expiry: nil) }
        return CardReading(number: number, expiry: String(date.prefix(3) + date.suffix(2)))
    }
}

public final class CardScanner: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.basistheory.cardscan")
    private let preview = UIImageView()
    private let message = UILabel()
    private var layer: AVCaptureVideoPreviewLayer?
    private var previous: CardReading?
    private var active = true
    private var subscriptions = Set<AnyCancellable>()
    private var commit: ((CardReading) -> Void)?
    private var report: ((CardScanStatus, [String]) -> Void)?

    public static func present(from host: UIViewController, number: CardNumberUITextField,
                               expiry: CardExpirationDateUITextField, cvc: CardVerificationCodeUITextField,
                               completion: @escaping (CardScanStatus, [String]) -> Void) {
        let fields: [TextElementUITextField] = [number, expiry, cvc]
        let start = {
            let scanner = CardScanner()
            scanner.modalPresentationStyle = .fullScreen
            scanner.report = completion
            scanner.commit = { [weak scanner] reading in
                guard fields.allSatisfy({ $0.isEnabled && !$0.readOnly }),
                      number.validation?(reading.number) == true else {
                    scanner?.finish(.failed)
                    return
                }
                scanner?.subscriptions.removeAll()
                cvc.text = ""
                expiry.text = reading.expiry ?? ""
                number.text = reading.number
                let dated = reading.expiry != nil && expiry.metadata.valid
                scanner?.finish(.filled, dated ? ["number", "expiry"] : ["number"]) {
                    (dated ? cvc as UITextField : expiry as UITextField).becomeFirstResponder()
                }
            }
            host.view.endEditing(true)
            for field in fields {
                field.subject.sink(receiveCompletion: { _ in }, receiveValue: { [weak scanner] event in
                    if event.type == "textChange" { scanner?.finish(.cancelled) }
                }).store(in: &scanner.subscriptions)
            }
            host.present(scanner, animated: true)
        }
        if fields.allSatisfy({ $0.metadata.empty }) { start(); return }
        let alert = UIAlertController(title: "Replace card?", message: "A successful scan clears the old expiry and security code.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completion(.cancelled, []) })
        alert.addAction(UIAlertAction(title: "Replace", style: .destructive) { _ in start() })
        host.present(alert, animated: true)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.12, blue: 0.16, alpha: 1)
        let title = UILabel()
        title.font = .boldSystemFont(ofSize: 29)
        title.text = "Scan test card"
        title.textColor = .white
        message.numberOfLines = 0
        message.textColor = .white
        message.text = "Keep the number and expiry in view. Cover the security code."
        let cancel = UIButton(type: .system)
        cancel.setTitle("Cancel and type", for: .normal)
        cancel.tintColor = .systemMint
        cancel.addTarget(self, action: #selector(close), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, message, preview, cancel])
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        preview.layer.cornerRadius = 16
        preview.clipsToBounds = true
        preview.layer.borderWidth = 2
        preview.layer.borderColor = UIColor.systemMint.cgColor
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

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.finish(.timedOut) }
        #if targetEnvironment(simulator) && DEBUG
        observeBackground()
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

    private func observeBackground() {
        NotificationCenter.default.addObserver(self, selector: #selector(close),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    private func updateOrientation() {
        guard let ui = view.window?.windowScene?.interfaceOrientation,
              let orientation = AVCaptureVideoOrientation(rawValue: ui.rawValue) else { return }
        layer?.connection?.videoOrientation = orientation
        session.outputs.first?.connection(with: .video)?.videoOrientation = orientation
    }

    private func startCamera() {
        let output = AVCaptureVideoDataOutput()
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            finish(.unavailable); return
        }
        session.addInput(input)
        guard session.canAddOutput(output) else { finish(.unavailable); return }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        output.connection(with: .video)?.videoOrientation = .portrait
        let live = AVCaptureVideoPreviewLayer(session: session)
        live.videoGravity = .resizeAspectFill
        live.connection?.videoOrientation = .portrait
        live.frame = preview.bounds
        preview.layer.addSublayer(live)
        layer = live
        updateOrientation()
        queue.async { [session] in session.startRunning() }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                              from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let height = min(1, CGFloat(CVPixelBufferGetWidth(buffer)) / CGFloat(CVPixelBufferGetHeight(buffer)) * 0.5625)
        recognize(VNImageRequestHandler(cvPixelBuffer: buffer), height: height)
    }

    private func recognize(_ handler: VNImageRequestHandler, height: CGFloat) {
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        request.recognitionLevel = .accurate
        request.regionOfInterest = CGRect(x: 0, y: (1-height)/2, width: 1, height: height)
        do { try handler.perform([request]) } catch {
            DispatchQueue.main.async { [weak self] in self?.finish(.failed) }
            return
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
            .filter { $0.confidence >= 0.6 }.map(\.string)
        let current = CardReading.parse(lines)
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.active else { return }
            if let current = current, current.number == self.previous?.number {
                self.commit?(CardReading(number: current.number, expiry: current.expiry == self.previous?.expiry ? current.expiry : nil))
            } else {
                self.previous = current
                self.message.text = current == nil ? "Move closer and reduce glare." : "Hold steady for a second reading."
            }
        }
    }

    #if targetEnvironment(simulator) && DEBUG
    private func fixture(_ index: Int) {
        guard active, index < 5 else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 960, height: 540), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 960, height: 540))
            for (text, y) in [("TEST CARD", 66), ("4242 4242 4242 4242", 216), ("12/32", 344)] {
                (text as NSString).draw(at: CGPoint(x: 60 + index, y: y), withAttributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: 60, weight: .regular), .foregroundColor: UIColor.black])
            }
        }
        preview.image = image
        guard let cg = image.cgImage else { finish(.failed); return }
        queue.asyncAfter(deadline: .now() + 0.85) { [weak self] in
            self?.recognize(VNImageRequestHandler(cgImage: cg), height: 1)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self?.fixture(index + 1) }
        }
    }
    #endif

    @objc private func close() { finish(.cancelled) }

    private func finish(_ status: CardScanStatus, _ fields: [String] = [], after: (() -> Void)? = nil) {
        guard active else { return }
        active = false
        preview.isHidden = true
        preview.image = nil
        layer?.removeFromSuperlayer()
        queue.async { [session] in session.stopRunning() }
        previous = nil
        commit = nil
        subscriptions.removeAll()
        let callback = report
        report = nil
        dismiss(animated: true) { callback?(status, fields); after?() }
    }
}
