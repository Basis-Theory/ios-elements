import UIKit

enum ScanHint {
    static let initial = "Show the card number, expiry and security code."
    static let checking = "Checking the number…"

    static func next(after captured: [CardScanField]) -> String {
        captured.contains(.expiry) ? "Show the number and security code together."
                                   : "Show the number and expiry together."
    }
}

/// The full-screen scanner: title, hint, camera, zoom and a way back to typing.
final class ScanViewController: UIViewController {
    var onCancel: (() -> Void)?
    var onZoom: ((CGFloat) -> Void)?
    var onDismissed: (() -> Void)?
    var hint = ScanHint.initial {
        didSet { message.text = hint }
    }

    private let preview: ScanPreviewView
    private let message = UILabel()
    private let zoomControl = UISegmentedControl(items: ["1×", "1.5×", "2×"])
    private let levels: [CGFloat] = [1, 1.5, 2]

    init(preview: ScanPreviewView) {
        self.preview = preview
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.12, blue: 0.16, alpha: 1)
        let title = UILabel()
        title.font = .boldSystemFont(ofSize: 29)
        title.text = "Scan card"
        title.textColor = .white
        message.numberOfLines = 0
        message.textColor = .white
        message.text = hint
        zoomControl.isHidden = true
        zoomControl.accessibilityLabel = "Camera zoom"
        zoomControl.backgroundColor = .white.withAlphaComponent(0.18)
        zoomControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
        zoomControl.setTitleTextAttributes([.foregroundColor: UIColor.black], for: .selected)
        zoomControl.addTarget(self, action: #selector(chooseZoom), for: .valueChanged)
        let cancel = UIButton(type: .system)
        cancel.setTitle("Cancel and type", for: .normal)
        cancel.tintColor = .systemMint
        cancel.addTarget(self, action: #selector(cancelScan), for: .touchUpInside)
        preview.layer.cornerRadius = 16
        let stack = UIStackView(arrangedSubviews: [title, message, preview, zoomControl, cancel])
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        let width = stack.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            width,
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40),
            stack.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor),
            preview.heightAnchor.constraint(equalTo: preview.widthAnchor, multiplier: 9.0 / 16)
        ])
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onDismissed?()
    }

    func showZoom(_ zoom: CGFloat, range: ClosedRange<CGFloat>) {
        zoomControl.isHidden = range.upperBound < 1.5
        for (index, level) in levels.enumerated() {
            zoomControl.setEnabled(range.contains(level), forSegmentAt: index)
        }
        zoomControl.selectedSegmentIndex = levels.firstIndex { abs($0 - zoom) < 0.01 } ?? UISegmentedControl.noSegment
    }

    @objc private func chooseZoom() {
        guard levels.indices.contains(zoomControl.selectedSegmentIndex) else { return }
        onZoom?(levels[zoomControl.selectedSegmentIndex])
    }

    @objc private func cancelScan() {
        onCancel?()
    }
}
