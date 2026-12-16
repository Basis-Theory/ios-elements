//
//  CardScanViewController.swift
//  IntegrationTester
//

import BasisTheoryElements
import BasisTheoryElementsScan
import UIKit

class CardScanViewController: UIViewController {
    private let cardNumber = CardNumberUITextField()
    private let expiry = CardExpirationDateUITextField()
    private let cvc = CardVerificationCodeUITextField()
    private lazy var scanner = CardScanner(number: cardNumber, expiry: expiry, cvc: cvc)
    private let status = UILabel()
    private let previewSlot = UIView()
    private let actions = UIStackView()
    private let toolbar = UIStackView()
    private let zoom = UISegmentedControl(items: ["1×", "1.5×", "2×"])
    private let zoomLevels: [CGFloat] = [1, 1.5, 2]
    private let clearButton = UIButton(configuration: .plain())

    override func viewDidLoad() {
        super.viewDidLoad()
        cvc.setConfig(options: CardVerificationCodeOptions(cardNumberUITextField: cardNumber))
        buildLayout()
        scanner.onStatus = { [weak self] status, fields in self?.show(status, fields) }
        scanner.onZoomChange = { [weak self] value, range in self?.showZoom(value, range) }
    }

    private func buildLayout() {
        let title = UILabel()
        title.text = "Card details"
        title.font = .boldSystemFont(ofSize: 30)
        clearButton.setTitle("Clear", for: .normal)
        clearButton.addAction(UIAction { [weak self] _ in self?.clear() }, for: .touchUpInside)
        let heading = UIStackView(arrangedSubviews: [title, clearButton])
        heading.alignment = .center

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .onDrag
        view.addSubview(scroll)
        let stack = UIStackView(arrangedSubviews: [heading])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        let width = stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.centerXAnchor.constraint(equalTo: scroll.contentLayoutGuide.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 540), width
        ])

        let details = UIStackView()
        details.distribution = .fillEqually
        details.spacing = 12
        for (field, placeholder) in zip([cardNumber, expiry, cvc], ["Card number", "MM/YY", "CVC"]) {
            field.placeholder = placeholder
            field.borderStyle = .roundedRect
            field.font = .monospacedDigitSystemFont(ofSize: 19, weight: .regular)
            field.heightAnchor.constraint(equalToConstant: 50).isActive = true
            (field === cardNumber ? stack : details).addArrangedSubview(field)
        }
        stack.addArrangedSubview(details)

        actions.axis = .vertical
        actions.spacing = 12
        for inline in [false, true] {
            var config: UIButton.Configuration = inline ? .tinted() : .filled()
            config.title = inline ? "Scan inline" : "Scan card"
            config.image = UIImage(systemName: inline ? "rectangle.on.rectangle" : "viewfinder")
            config.imagePadding = 10
            config.cornerStyle = .large
            let button = UIButton(configuration: config)
            button.addAction(UIAction { [weak self] _ in self?.scan(inline: inline) }, for: .touchUpInside)
            button.heightAnchor.constraint(equalToConstant: 52).isActive = true
            actions.addArrangedSubview(button)
        }
        stack.addArrangedSubview(actions)

        previewSlot.layer.cornerRadius = 16
        previewSlot.clipsToBounds = true
        previewSlot.backgroundColor = .black
        let ratio = previewSlot.heightAnchor.constraint(equalTo: previewSlot.widthAnchor, multiplier: 9.0 / 16)
        ratio.priority = .defaultHigh
        ratio.isActive = true
        previewSlot.isHidden = true
        stack.addArrangedSubview(previewSlot)

        toolbar.spacing = 10
        toolbar.alignment = .center
        zoom.accessibilityLabel = "Camera zoom"
        zoom.addAction(UIAction { [weak self] _ in
            guard let self = self, self.zoomLevels.indices.contains(self.zoom.selectedSegmentIndex) else { return }
            self.scanner.setZoom(self.zoomLevels[self.zoom.selectedSegmentIndex])
        }, for: .valueChanged)
        toolbar.addArrangedSubview(zoom)
        let cancel = UIButton(configuration: .plain())
        cancel.setTitle("Cancel", for: .normal)
        cancel.addAction(UIAction { [weak self] _ in self?.scanner.cancel() }, for: .touchUpInside)
        toolbar.addArrangedSubview(cancel)
        toolbar.isHidden = true
        stack.addArrangedSubview(toolbar)

        status.accessibilityIdentifier = "scan-status"
        status.numberOfLines = 0
        status.text = "Scan a card here in the form or in the full-screen scanner."
        status.textColor = .secondaryLabel
        status.font = .systemFont(ofSize: 15)
        stack.addArrangedSubview(status)
    }

    private func scan(inline: Bool) {
        guard !scanner.isScanning else { return }
        let fields: [TextElementUITextField] = [cardNumber, expiry, cvc]
        guard fields.allSatisfy({ $0.metadata.empty }) else {
            let alert = UIAlertController(title: "Replace card?",
                                          message: "Scanning clears the card details you entered.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Replace", style: .destructive) { [weak self] _ in
                self?.start(inline: inline)
            })
            present(alert, animated: true)
            return
        }
        start(inline: inline)
    }

    private func start(inline: Bool) {
        view.endEditing(true)
        if inline {
            zoom.selectedSegmentIndex = 0
            zoom.isEnabled = false
            actions.isHidden = true
            clearButton.isEnabled = false
            previewSlot.isHidden = false
            toolbar.isHidden = false
            view.layoutIfNeeded()
        }
        scanner.start(from: self, preview: inline ? previewSlot : nil)
    }

    private func show(_ scanStatus: CardScanStatus, _ fields: [CardScanField]) {
        switch scanStatus {
        case .starting, .scanning, .progress:
            break
        default:
            toolbar.isHidden = true
            previewSlot.isHidden = true
            actions.isHidden = false
            clearButton.isEnabled = true
        }
        let text: String
        switch scanStatus {
        case .starting: text = "Starting camera…"
        case .scanning: text = "Looking for the number…"
        case .progress: text = "Captured \(names(of: fields)). Show remaining details."
        case .filled:
            let missing = CardScanField.allCases.filter { !fields.contains($0) }
            text = missing.isEmpty ? "Scan complete. Review the details."
                                   : "Captured \(names(of: fields)). Enter the \(names(of: missing))."
        case .cancelled: text = "Scan cancelled. You can type the details."
        case .denied: text = "Allow camera access in Settings or enter the card manually."
        case .unavailable: text = "Camera unavailable. Enter the card manually."
        case .timeout: text = "Scan timed out. Try again with better lighting or type the card."
        case .failed: text = "Could not read this card. Try again or type the details."
        }
        status.text = text
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    private func showZoom(_ value: CGFloat, _ range: ClosedRange<CGFloat>) {
        zoom.isEnabled = range.lowerBound < range.upperBound
        for (index, level) in zoomLevels.enumerated() {
            zoom.setEnabled(range.contains(level), forSegmentAt: index)
        }
        zoom.selectedSegmentIndex = zoomLevels.firstIndex { abs(value - $0) < 0.01 } ?? UISegmentedControl.noSegment
    }

    private func names(of fields: [CardScanField]) -> String {
        fields.map { field -> String in
            switch field {
            case .number: return "number"
            case .expiry: return "expiry date"
            case .cvc: return "security code"
            }
        }.joined(separator: " and ")
    }

    private func clear() {
        cardNumber.text = ""
        expiry.text = ""
        cvc.text = ""
        status.text = "Cleared."
    }
}
