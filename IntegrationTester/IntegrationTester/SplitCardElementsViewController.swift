//
//  SplitCardElementsViewController.swift
//  IntegrationTester
//
//  Created by Brian Gonzalez on 11/10/22.
//

import Foundation
import UIKit
import BasisTheoryElements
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
    private var clearing: DispatchWorkItem?

    private func configureScanDemo() {
        BasisTheoryElements.basePath = "https://api.test.basistheory.com"
        view.subviews.forEach { $0.isHidden = true }
        let title = UILabel()
        title.text = "Card details"
        title.font = .boldSystemFont(ofSize: 32)
        let label = UILabel()
        label.text = "BASIS THEORY   /   iOS ELEMENTS"
        label.font = .boldSystemFont(ofSize: 13)
        label.textColor = .secondaryLabel
        let scan = UIButton(configuration: .filled())
        scan.setTitle("Scan card", for: .normal)
        scan.addTarget(self, action: #selector(scanTestCard), for: .touchUpInside)
        let submit = UIButton(configuration: .tinted())
        submit.setTitle("Clear", for: .normal)
        submit.addTarget(self, action: #selector(clearScan), for: .touchUpInside)
        scanStatus.numberOfLines = 0
        scanStatus.text = "On-device scan. Review your fields and clear when finished."
        scanStatus.font = .systemFont(ofSize: 16)
        let stack = UIStackView(arrangedSubviews: [label, title])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 32),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
        cardNumberTextField.binLookup = false
        cvcTextField.setConfig(options: CardVerificationCodeOptions(cardNumberUITextField: cardNumberTextField))
        let fields: [UITextField] = [cardNumberTextField, expirationDateTextField, cvcTextField]
        for (field, hint) in zip(fields, ["Card number", "MM/YY", "CVC"]) {
            field.isHidden = false
            field.placeholder = hint
            field.borderStyle = .roundedRect
            field.font = .monospacedDigitSystemFont(ofSize: 20, weight: .regular)
            field.heightAnchor.constraint(equalToConstant: 50).isActive = true
            stack.addArrangedSubview(field)
        }
        for button in [scan, submit] {
            button.heightAnchor.constraint(equalToConstant: 48).isActive = true
            stack.addArrangedSubview(button)
        }
        stack.addArrangedSubview(scanStatus)
        if ProcessInfo.processInfo.arguments.contains("-inlineScan") {
            previewSlot.heightAnchor.constraint(equalToConstant: 318).isActive = true
            stack.addArrangedSubview(previewSlot)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(clearScan),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func scanTestCard() {
        guard !children.contains(where: { $0 is CardScanner }) else { return }
        scanStatus.text = "Looking for a card…"
        CardScanner.present(from: self, number: cardNumberTextField, expiry: expirationDateTextField,
                            cvc: cvcTextField, previewIn: previewSlot.superview == nil ? nil : previewSlot) { [weak self] status, fields in
            let text: String
            switch status {
            case .starting: text = "Starting camera…"
            case .scanning: text = "Looking for the number…"
            case .progress: text = "Captured " + fields.joined(separator: ", ") + ". Show remaining details."
            case .filled: text = "Scan complete. Review the details."
            case .cancelled: text = "Scan cancelled. You can type the details."
            case .denied: text = "Allow camera access in Settings or enter the card manually."
            case .unavailable: text = "Camera unavailable. Enter the card manually."
            case .timedOut: text = "Scan timed out. Try again with better lighting or type the card."
            case .failed: text = "Could not read this card. Try again or type the details."
            }
            if status == .filled || status == .timedOut || status == .progress {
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.scanTestCard() }
        }
        #endif
    }
    #endif
}
