//
//  SplitCardElementsViewController.swift
//  IntegrationTester
//
//  Created by Brian Gonzalez on 11/10/22.
//

import Foundation
import UIKit
import BasisTheoryElements
import BasisTheoryElementsScan
import Combine

class SplitCardElementsViewController: UIViewController {
    private let lightBackgroundColor : UIColor = UIColor( red: 240/255, green: 240/255, blue: 240/255, alpha: 1.0 )
    private let darkBackgroundColor : UIColor = UIColor( red: 200/255, green: 200/255, blue: 200/255, alpha: 1.0 )
    private var cancellables = Set<AnyCancellable>()
    
    @IBOutlet weak var readOnlyTextField: TextElementUITextField!
    @IBOutlet weak var cardNumberTextField: CardNumberUITextField!
    @IBOutlet weak var expirationDateTextField: CardExpirationDateUITextField!
    @IBOutlet weak var cvcTextField: CardVerificationCodeUITextField!
    @IBOutlet weak var cardBrandSelector: CardBrandSelectorUIButton!
    @IBOutlet weak var output: UITextView!
    @IBOutlet weak var cardBrand: UITextView!

    @IBAction func printToConsoleLog(_ sender: Any) {
        cardNumberTextField.text = "4242424242424242"
        expirationDateTextField.text = "10/26"
        cvcTextField.text = "909"
        
        print("cardNumberTextField.text: \(cardNumberTextField.text)")
        print("expirationDateTextField.text: \(expirationDateTextField.text)")
        print("cvcTextField.text: \(cvcTextField.text)")
    }

    @IBAction func tokenize(_ sender: Any) {
        let body: [String: Any] = [
            "data": [
                "number": self.cardNumberTextField,
                "expiration_month": self.expirationDateTextField.month(),
                "expiration_year": self.expirationDateTextField.year(),
                "cvc": self.cvcTextField
            ],
            "type": "card"
        ]

        // this next line is used for our own testing purposes. you can simply pass in your public API key into the tokenize request below
        let config = Configuration.getConfiguration()
        BasisTheoryElements.tokenize(body: body, apiKey: config.btApiKey!) { data, error in
            guard error == nil else {
                self.output.text = "There was an error!"
                print(error)
                return
            }
            
            let stringifiedData = String(data: try! JSONSerialization.data(withJSONObject: data!.value as! [String: Any], options: .prettyPrinted), encoding: .utf8)!
            
            self.output.text = stringifiedData
            print(stringifiedData)
        }
    }
    
    
    override func viewDidLoad() {
        super.viewDidLoad()

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-scanDemo") {
            configureScanDemo()
            return
        }
        #endif

        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""
        readOnlyTextField.setValueRef(element: cardNumberTextField)

        setStyles(textField: cardNumberTextField, placeholder: "Card Number")
        setStyles(textField: expirationDateTextField, placeholder: "MM/YY")
        setStyles(textField: cvcTextField, placeholder: "CVC")
        setStyles(textField: readOnlyTextField, placeholder: "Read Only")

        // Enable BIN lookup on card number field
        cardNumberTextField.binLookup = true

        let cvcOptions = CardVerificationCodeOptions(cardNumberUITextField: cardNumberTextField)
        cvcTextField.setConfig(options: cvcOptions)

        // Configure cobadge support on CardNumberElement
        cardNumberTextField.coBadgedSupport = [.cartesBancaires]

        let brandSelectorOptions = CardBrandSelectorOptions(
            cardNumberUITextField: cardNumberTextField
        )

        cardBrandSelector.setConfig(options: brandSelectorOptions)

        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            print("cardNumber:")
            print(message)

            if (!message.details.isEmpty) {
                let brandDetails = message.details[0]
                
                self.cardBrand.text = brandDetails.type + ": " + brandDetails.message
            }
        }.store(in: &cancellables)
        
        expirationDateTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            print("expirationDate:")
            print(message)
        }.store(in: &cancellables)
        
        cvcTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            print("CVC:")
            print(message)
        }.store(in: &cancellables)
    }
    
    private func setStyles(textField: UITextField, placeholder: String) {
        textField.layer.cornerRadius = 15.0
        textField.placeholder = placeholder
        textField.backgroundColor = lightBackgroundColor
        textField.addTarget(self, action: #selector(didBeginEditing(_:)), for: .editingDidBegin)
        textField.addTarget(self, action: #selector(didEndEditing(_:)), for: .editingDidEnd)
    }

    @objc private func didBeginEditing(_ textField: UITextField) {
        textField.backgroundColor = darkBackgroundColor
    }

    @objc private func didEndEditing(_ textField: UITextField) {
        textField.backgroundColor = lightBackgroundColor
    }

    #if DEBUG
    private let scanStatus = UILabel()
    private let previewSlot = UIView()
    private let actions = UIStackView()
    private let toolbar = UIStackView()
    private let zoom = UISegmentedControl(items: ["1×", "1.5×", "2×"])
    private let clearButton = UIButton(configuration: .plain())
    private var controls: CardScanner.Controls?
    private var clearing: DispatchWorkItem?

    private func configureScanDemo() {
        BasisTheoryElements.basePath = "https://api.test.basistheory.com"
        view.subviews.forEach { $0.isHidden = true }
        let title = UILabel()
        title.text = "Card details"
        title.font = .boldSystemFont(ofSize: 30)
        let label = UILabel()
        label.text = "BASIS THEORY   /   ELEMENTS"
        label.font = .boldSystemFont(ofSize: 13)
        label.textColor = .secondaryLabel
        clearButton.setTitle("Clear", for: .normal)
        clearButton.addTarget(self, action: #selector(clearScan), for: .touchUpInside)
        let heading = UIStackView(arrangedSubviews: [title, clearButton])
        heading.alignment = .center
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .onDrag
        view.addSubview(scroll)
        let stack = UIStackView(arrangedSubviews: [label, heading])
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
        cardNumberTextField.binLookup = false
        cvcTextField.setConfig(options: CardVerificationCodeOptions(cardNumberUITextField: cardNumberTextField))
        let fields: [UITextField] = [cardNumberTextField, expirationDateTextField, cvcTextField]
        let details = UIStackView()
        details.distribution = .fillEqually
        details.spacing = 12
        for (field, hint) in zip(fields, ["Card number", "MM/YY", "CVC"]) {
            field.isHidden = false
            field.placeholder = hint
            field.borderStyle = .roundedRect
            field.font = .monospacedDigitSystemFont(ofSize: 19, weight: .regular)
            field.heightAnchor.constraint(equalToConstant: 50).isActive = true
            (field === cardNumberTextField ? stack : details).addArrangedSubview(field)
        }
        stack.addArrangedSubview(details)
        actions.axis = .vertical
        actions.spacing = 12
        for inline in [true, false] {
            var config: UIButton.Configuration = inline ? .filled() : .tinted()
            config.title = inline ? "Scan inline" : "Scan in popup"
            config.image = UIImage(systemName: inline ? "viewfinder" : "rectangle.on.rectangle")
            config.imagePadding = 10
            config.cornerStyle = .large
            let button = UIButton(configuration: config)
            button.addAction(UIAction { [weak self] _ in self?.scanTestCard(inline: inline) }, for: .touchUpInside)
            button.heightAnchor.constraint(equalToConstant: 52).isActive = true
            actions.addArrangedSubview(button)
        }
        stack.addArrangedSubview(actions)
        previewSlot.layer.cornerRadius = 16
        previewSlot.clipsToBounds = true
        previewSlot.backgroundColor = .black
        let ratio = previewSlot.heightAnchor.constraint(equalTo: previewSlot.widthAnchor, multiplier: 9.0/16)
        ratio.priority = .defaultHigh
        ratio.isActive = true
        previewSlot.isHidden = true
        stack.addArrangedSubview(previewSlot)
        toolbar.spacing = 10
        toolbar.alignment = .center
        #if targetEnvironment(macCatalyst)
        let rotate = UIButton(configuration: .tinted())
        rotate.setTitle("Rotate camera 90°", for: .normal)
        rotate.addAction(UIAction { [weak self] _ in self?.controls?.rotate() }, for: .touchUpInside)
        toolbar.addArrangedSubview(rotate)
        #else
        zoom.accessibilityLabel = "Camera zoom"
        zoom.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.controls?.setZoom(1 + CGFloat(self.zoom.selectedSegmentIndex) / 2)
        }, for: .valueChanged)
        toolbar.addArrangedSubview(zoom)
        #endif
        let cancel = UIButton(configuration: .plain())
        cancel.setTitle("Cancel", for: .normal)
        cancel.addAction(UIAction { [weak self] _ in self?.controls?.cancel() }, for: .touchUpInside)
        toolbar.addArrangedSubview(cancel)
        toolbar.isHidden = true
        stack.addArrangedSubview(toolbar)
        scanStatus.accessibilityIdentifier = "scan-status"
        scanStatus.numberOfLines = 0
        scanStatus.text = "Scan here in the form or open the Elements scanner."
        scanStatus.textColor = .secondaryLabel
        scanStatus.font = .systemFont(ofSize: 15)
        stack.addArrangedSubview(scanStatus)
        NotificationCenter.default.addObserver(self, selector: #selector(clearScan),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    private func scanTestCard(inline: Bool) {
        guard controls == nil, presentedViewController == nil else { return }
        view.endEditing(true)
        if inline {
            let camera = CardScanner.Controls(initialZoom: 1)
            controls = camera
            zoom.selectedSegmentIndex = 0
            zoom.isEnabled = false
            camera.onZoomChange = { [weak self] value, range in
                guard let zoom = self?.zoom else { return }
                let levels: [CGFloat] = [1, 1.5, 2]
                zoom.isEnabled = range.lowerBound < range.upperBound
                for (index, level) in levels.enumerated() {
                    zoom.setEnabled(range.contains(level), forSegmentAt: index)
                }
                zoom.selectedSegmentIndex = levels.firstIndex { abs(value - $0) < 0.01 } ?? UISegmentedControl.noSegment
            }
            actions.isHidden = true
            clearButton.isEnabled = false
            previewSlot.isHidden = false
            toolbar.isHidden = false
            view.layoutIfNeeded()
        }
        scanStatus.text = "Looking for a card…"
        CardScanner.present(from: self, number: cardNumberTextField, expiry: expirationDateTextField,
                            cvc: cvcTextField, previewIn: inline ? previewSlot : nil, controls: controls) { [weak self] status, fields in
            switch status {
            case .starting, .scanning, .progress: break
            default:
                self?.controls = nil
                self?.toolbar.isHidden = true
                self?.previewSlot.isHidden = true
                self?.actions.isHidden = false
                self?.clearButton.isEnabled = true
            }
            let text: String
            switch status {
            case .starting: text = "Starting camera…"
            case .scanning: text = "Looking for the number…"
            case .progress: text = "Captured " + fields.joined(separator: ", ") + ". Show remaining details."
            case .filled: text = "Scan complete. Review the details."
            case .partial:
                let labels = ["number": "number", "expiry": "expiry date", "cvc": "security code"]
                let missing = ["number", "expiry", "cvc"].filter { !fields.contains($0) }.compactMap { labels[$0] }
                let captured = fields.compactMap { labels[$0] }.joined(separator: " and ")
                let next = missing.isEmpty ? "Review the details." : "Enter the \(missing.joined(separator: " and "))."
                text = "Captured \(captured). \(next)"
            case .cancelled: text = "Scan cancelled. You can type the details."
            case .denied: text = "Allow camera access in Settings or enter the card manually."
            case .unavailable: text = "Camera unavailable. Enter the card manually."
            case .timedOut: text = "Scan timed out. Try again with better lighting or type the card."
            case .failed: text = "Could not read this card. Try again or type the details."
            }
            if status == .filled || status == .partial || status == .timedOut || status == .progress {
                self?.clearing?.cancel()
                let clear = DispatchWorkItem { [weak self] in self?.clearScan() }
                self?.clearing = clear
                DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: clear)
            }
            self?.scanStatus.text = text
            UIAccessibility.post(notification: .announcement, argument: text)
        }
    }

    @objc private func clearScan() {
        clearing?.cancel()
        cardNumberTextField.text = ""
        expirationDateTextField.text = ""
        cvcTextField.text = ""
        scanStatus.text = "Cleared."
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-scanDemo"),
           ProcessInfo.processInfo.arguments.contains("-replayScan"), scanStatus.tag == 0 {
            scanStatus.tag = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.scanTestCard(inline: ProcessInfo.processInfo.arguments.contains("-inlineScan")) }
        }
        #endif
    }
    #endif
}
