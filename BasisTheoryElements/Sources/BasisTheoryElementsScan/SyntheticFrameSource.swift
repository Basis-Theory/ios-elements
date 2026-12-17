#if targetEnvironment(simulator) && DEBUG
import UIKit
import Vision

/// The simulator has no camera. Frames of a drawn card stand in, so a scan runs end
/// to end; `-scanFixture <variant>`, `-denseScan` and `-holdScan` pick the card.
final class SyntheticFrameSource: FrameSource {
    var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)?
    let zoom: CGFloat = 1

    private let image = UIImageView()
    private let queue = DispatchQueue(label: "com.basistheory.cardscan.synthetic")
    private let frameCount = 9
    private var onLines: (([String], TimeInterval) -> Void)?
    private var onEvent: ((FrameSourceEvent) -> Void)?
    private var stopped = false

    func start(in preview: ScanPreviewView, onLines: @escaping ([String], TimeInterval) -> Void,
               onEvent: @escaping (FrameSourceEvent) -> Void) {
        image.frame = preview.bounds
        image.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        image.contentMode = .scaleAspectFit
        preview.addSubview(image)
        self.onLines = onLines
        self.onEvent = onEvent
        onEvent(.running)
        render(0)
    }

    func stop() {
        stopped = true
        image.removeFromSuperview()
        image.image = nil
        onLines = nil
        onEvent = nil
    }

    func setZoom(_ factor: CGFloat) {}

    func focus(at point: CGPoint) {}

    private func render(_ index: Int) {
        guard !stopped else { return }
        guard index < frameCount else {
            onEvent?(.exhausted)
            return
        }
        let card = SyntheticCard.image(offset: index)
        image.image = card
        guard !ProcessInfo.processInfo.arguments.contains("-holdScan"), let frame = card.cgImage else { return }
        queue.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            // Playback keeps a fixed timeline however slowly Vision runs on a shared runner.
            let lines = try? TextRecognizer.lines(in: VNImageRequestHandler(cgImage: frame), bandHeight: 1, cpuOnly: true)
            DispatchQueue.main.async {
                guard let self = self, !self.stopped else { return }
                self.onLines?(lines ?? [], Double(index) * 0.37)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.render(index + 1) }
            }
        }
    }
}

enum SyntheticCard {
    private static let size = CGSize(width: 960, height: 540)

    static func image(offset: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let arguments = ProcessInfo.processInfo.arguments
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            if arguments.contains("-denseScan") {
                drawDense(in: context, offset: offset)
            } else {
                drawSimple(in: context, offset: offset, variant: fixtureVariant(arguments))
            }
        }
    }

    private static func fixtureVariant(_ arguments: [String]) -> String {
        guard let index = arguments.firstIndex(of: "-scanFixture"), arguments.indices.contains(index + 1) else { return "full" }
        return arguments[index + 1]
    }

    // A dark card with a wrapped number, a stacked expiry label and a loyalty line.
    private static func drawDense(in context: UIGraphicsImageRendererContext, offset: Int) {
        UIColor(red: 0.16, green: 0.15, blue: 0.32, alpha: 1).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        let lines: [(String, Int, Int, CGFloat)] = [
            ("TEST CARD", 96, 64, 30), ("4000 0000", 96, 136, 52), ("0000 0002", 96, 204, 52),
            ("VALID", 96, 284, 18), ("THRU", 96, 306, 18), ("08/34", 156, 284, 36),
            ("123", 474, 284, 36), ("REWARDS  XY987654", 96, 350, 24)
        ]
        for (text, x, y, points) in lines {
            (text as NSString).draw(at: CGPoint(x: x + offset, y: y), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: points), .foregroundColor: UIColor.white])
        }
    }

    private static func drawSimple(in context: UIGraphicsImageRendererContext, offset: Int, variant: String) {
        UIColor.white.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        let omitted: [String: Set<String>] = [
            "no-cvv": ["123"], "no-expiry": ["12/32"], "number-only": ["12/32", "123"],
            "no-number": ["4242 4242 4242 4242"]
        ]
        let hidden = omitted[variant] ?? []
        for (text, y) in [("TEST CARD", 66), ("4242 4242 4242 4242", 216), ("12/32", 316), ("123", 416)]
        where !hidden.contains(text) {
            (text as NSString).draw(at: CGPoint(x: 60 + offset, y: y), withAttributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 60, weight: .regular), .foregroundColor: UIColor.black])
        }
    }
}
#endif
