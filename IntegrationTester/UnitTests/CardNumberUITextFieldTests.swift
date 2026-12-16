//
//  CardNumberUITextFieldTests.swift
//  IntegrationTesterTests
//
//  Created by Lucas Chociay on 12/05/22.
//

import XCTest
@_spi(CardScan) @testable import BasisTheoryElements
@testable import BasisTheoryElementsScan
import Combine

final class CardNumberUITextFieldTests: XCTestCase {
    private final var TIMEOUT_EXPECTATION = 20.0

    override func setUpWithError() throws {}

    override func tearDownWithError() throws { }
    
    func testInvalidCardNumberEvents() throws {
        let cardNumberTextField = CardNumberUITextField()
        
        let incompleteNumberExpectation = self.expectation(description: "Incomplete card number")
        let luhnInvalidNumberExpectation = self.expectation(description: "Luhn invalid card")
        
        var fieldCleared = false
        var incompleteNumberExpectationHasBeenFulfilled = false
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            XCTAssertEqual(message.type, "textChange")
            XCTAssertEqual(message.valid, false)
            
            if (fieldCleared) {
                XCTAssertEqual(message.empty, true)
                fieldCleared = false
            } else {
                let eventDetails = message.details as [ElementEventDetails]
                let brandDetails = eventDetails[0]
                
                XCTAssertEqual(brandDetails.type, "cardBrand")
                XCTAssertEqual(brandDetails.message, "visa")
                
                // assert metadta
                XCTAssertEqual(cardNumberTextField.metadata.empty, false)
                XCTAssertEqual(cardNumberTextField.metadata.valid, false)
                XCTAssertEqual(cardNumberTextField.cardMetadata.cardBrand, "visa")
                
                if (!incompleteNumberExpectationHasBeenFulfilled) {
                    XCTAssertEqual(message.empty, false)
                    XCTAssertEqual(message.complete, false) // mask incomplete and number is invalid
                    XCTAssertEqual(eventDetails.count, 1)
                    incompleteNumberExpectation.fulfill()
                    incompleteNumberExpectationHasBeenFulfilled = true
                } else {
                    XCTAssertEqual(message.empty, false)
                    XCTAssertEqual(message.complete, false) // mask completed but number invalid
                    XCTAssertEqual(eventDetails.count, 1)
                    
                    luhnInvalidNumberExpectation.fulfill()
                }
            }
            
        }.store(in: &cancellables)
        
        cardNumberTextField.insertText("4129")
        fieldCleared = true
        cardNumberTextField.text = ""
        cardNumberTextField.insertText("4129939187355598") // luhn invalid
        fieldCleared = true
        cardNumberTextField.text = ""
        
        waitForExpectations(timeout: 1, handler: nil)
    }
    
    func testValidNumberAndEventDetails() throws {
        let cardNumberTextField = CardNumberUITextField()
        
        let validVisaCardNumberExpectation = self.expectation(description: "Valid visa card number")
        let validMasterCardNumberExpectation = self.expectation(description: "Valid mastercard card number")
        let validAmexCardNumberExpectation = self.expectation(description: "Valid amex card number")
        
        var fieldCleared = false
        var visaExpectationHasBeenFulfilled = false
        var mastercardExpectationHasBeenFulfilled = false
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            XCTAssertEqual(message.type, "textChange")
            
            
            if (fieldCleared) {
                XCTAssertEqual(message.empty, true)
                XCTAssertEqual(message.valid, false)
                fieldCleared = false
            } else {
                XCTAssertEqual(message.empty, false)
                XCTAssertEqual(message.valid, true)
                
                // assert metadata
                XCTAssertEqual(cardNumberTextField.metadata.empty, false)
                XCTAssertEqual(cardNumberTextField.metadata.valid, true)
                
                let eventDetails = message.details as [ElementEventDetails]
                let brandDetails = eventDetails[0]
                let last4Details = eventDetails[1]
                let binDetails = eventDetails[2]
                
                XCTAssertEqual(brandDetails.type, "cardBrand")
                XCTAssertEqual(last4Details.type, "cardLast4")
                XCTAssertEqual(binDetails.type, "cardBin")
                
                if (!visaExpectationHasBeenFulfilled) {
                    XCTAssertEqual(message.complete, true)
                    XCTAssertEqual(brandDetails.message, "visa")
                    XCTAssertEqual(last4Details.message, "4242")
                    XCTAssertEqual(binDetails.message, "42424242")
                    
                    // assert metadata
                    XCTAssertEqual(cardNumberTextField.metadata.complete, true)
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBrand, "visa")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardLast4, "4242")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBin, "42424242")
                    
                    validVisaCardNumberExpectation.fulfill()
                    visaExpectationHasBeenFulfilled = true
                } else if (!mastercardExpectationHasBeenFulfilled) {
                    XCTAssertEqual(message.complete, true)
                    XCTAssertEqual(brandDetails.message, "mastercard")
                    XCTAssertEqual(last4Details.message, "5717")
                    XCTAssertEqual(binDetails.message, "54544229")
                    
                    // assert metadata
                    XCTAssertEqual(cardNumberTextField.metadata.complete, true)
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBrand, "mastercard")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardLast4, "5717")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBin, "54544229")
                    validMasterCardNumberExpectation.fulfill()
                    mastercardExpectationHasBeenFulfilled = true
                } else {
                    XCTAssertEqual(message.complete, true)
                    XCTAssertEqual(brandDetails.message, "american-express")
                    XCTAssertEqual(last4Details.message, "8868")
                    XCTAssertEqual(binDetails.message, "348570")
                    
                    // assert metadata
                    XCTAssertEqual(cardNumberTextField.metadata.complete, true)
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBrand, "american-express")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardLast4, "8868")
                    XCTAssertEqual(cardNumberTextField.cardMetadata.cardBin, "348570")
                    validAmexCardNumberExpectation.fulfill()
                }
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.insertText("4242424242424242")
        fieldCleared = true
        cardNumberTextField.text = ""
        cardNumberTextField.insertText("5454422955385717")
        fieldCleared = true
        cardNumberTextField.text = ""
        cardNumberTextField.insertText("348570250878868")
        
        waitForExpectations(timeout: 1, handler: nil)
    }
    
    func testWithAndWithoutCardNumberInputEvents() throws {
        let cardNumberTextField = CardNumberUITextField()
        
        let numberInputExpectation = self.expectation(description: "Card number input")
        let numberDeleteExpectation = self.expectation(description: "Card number delete")
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            XCTAssertEqual(message.type, "textChange")
            
            if (!message.empty) {
                XCTAssertEqual(message.valid, true)
                XCTAssertEqual(message.complete, true)
                
                // assert metadata
                XCTAssertEqual(cardNumberTextField.metadata.valid, true)
                XCTAssertEqual(cardNumberTextField.metadata.complete, true)
                numberInputExpectation.fulfill()
            } else {
                XCTAssertEqual(message.valid, false)
                XCTAssertEqual(message.complete, false)
                
                // assert metadata
                XCTAssertEqual(cardNumberTextField.metadata.valid, false)
                XCTAssertEqual(cardNumberTextField.metadata.complete, false)
                
                // card bin and last 4 should be nil for non-complete
                XCTAssertEqual(cardNumberTextField.cardMetadata.cardLast4, nil)
                XCTAssertEqual(cardNumberTextField.cardMetadata.cardBin, nil)
                numberDeleteExpectation.fulfill()
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.insertText("4242424242424242")
        cardNumberTextField.text = ""
        cardNumberTextField.insertText("")
        
        waitForExpectations(timeout: 1, handler: nil)
    }
    
    func testThrowsWithInvalidCardNumberInput() throws {
        let cardNumberTextField = CardNumberUITextField()
        let invalidCardNumber = "4129939187355598" //Luhn invalid
        cardNumberTextField.text = invalidCardNumber
        
        let body: [String: Any] = [
            "data": [
                "cardNumberRef": cardNumberTextField,
            ],
            "type": "card_number"
        ]
        
        let publicApiKey = Configuration.getConfiguration().btApiKey!
        let tokenizeExpectation = self.expectation(description: "Throws before tokenize")
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.tokenize(body: body, apiKey: publicApiKey) { data, error in
            XCTAssertNil(data)
            XCTAssertEqual(error as? TokenizingError, TokenizingError.invalidInput)
            
            tokenizeExpectation.fulfill()
        }
        
        let privateBtApiKey = Configuration.getConfiguration().privateBtApiKey!
        let proxyKey = Configuration.getConfiguration().proxyKey!
        let proxyExpectation = self.expectation(description: "Throws before proxy")
        let proxyHttpRequest = ProxyHttpRequest(method: .post, body: body)
        
        BasisTheoryElements.proxy(
            apiKey: privateBtApiKey,
            proxyKey: proxyKey,
            proxyHttpRequest: proxyHttpRequest)
        { response, data, error in
            XCTAssertNil(data)
            XCTAssertEqual(error as? ProxyError, ProxyError.invalidInput)
            
            proxyExpectation.fulfill()
        }
        
        waitForExpectations(timeout: 30, handler: nil)
        
    }
    
    func testEnableCopy() throws {
        let cardNumberTextField = CardNumberUITextField()
        try! cardNumberTextField.setConfig(options: TextElementOptions(enableCopy: true))
        
        let rightViewContainer = cardNumberTextField.rightView
        let iconImageView = rightViewContainer?.subviews.compactMap { $0 as? UIImageView }.first
        
        // assert icon exists
        XCTAssertNotNil(cardNumberTextField.rightView)
        XCTAssertNotNil(iconImageView)
    }
    
    func testCopyIconColor() throws {
        let cardNumberTextField = CardExpirationDateUITextField()
        try! cardNumberTextField.setConfig(options: TextElementOptions(enableCopy: true, copyIconColor: UIColor.red))
        
        let rightViewContainer = cardNumberTextField.rightView
        let iconImageView = rightViewContainer?.subviews.compactMap { $0 as? UIImageView }.first
        
        // assert icon exists
        XCTAssertNotNil(iconImageView)
        
        // assert color
        XCTAssertEqual(iconImageView?.tintColor, UIColor.red)
    }
    
    func testCopyEventEmitted() throws {
        let cardNumberTextField = CardNumberUITextField()
        try! cardNumberTextField.setConfig(options: TextElementOptions(enableCopy: true))
        
        let copyEventExpectation = self.expectation(description: "Copy event emitted")
        var cancellables = Set<AnyCancellable>()
        
        cardNumberTextField.insertText("4242424242424242")
        
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            if message.type == "copy" {
                XCTAssertEqual(message.type, "copy")
                XCTAssertEqual(message.complete, true)
                XCTAssertEqual(message.empty, false)
                XCTAssertEqual(message.valid, true)
                copyEventExpectation.fulfill()
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.perform(#selector(cardNumberTextField.copyText))
        
        waitForExpectations(timeout: 1, handler: nil)
    }
    
    func testCopyEventWithIncompleteCard() throws {
        let cardNumberTextField = CardNumberUITextField()
        try! cardNumberTextField.setConfig(options: TextElementOptions(enableCopy: true))
        
        let copyEventExpectation = self.expectation(description: "Copy event with incomplete card")
        var cancellables = Set<AnyCancellable>()
        
        // Insert incomplete (and Luhn-invalid) card number
        cardNumberTextField.insertText("4243")
        
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            if message.type == "copy" {
                XCTAssertEqual(message.type, "copy")
                XCTAssertEqual(message.complete, false)
                XCTAssertEqual(message.empty, false)
                XCTAssertEqual(message.valid, false)
                XCTAssertEqual(message.maskSatisfied, false)
                copyEventExpectation.fulfill()
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.perform(#selector(cardNumberTextField.copyText))
        
        waitForExpectations(timeout: 1, handler: nil)
    }

    func testBinLookupTriggeredAfter6Digits() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""
        
        let binLookupExpectation = self.expectation(description: "BIN lookup triggered")
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
        } receiveValue: { message in
            if message.binInfo != nil {
                binLookupExpectation.fulfill()
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.text = "424242"
        
        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }
    
    func testBinInfoIncludedInEvents() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""
        
        let binInfoExpectation = self.expectation(description: "BinInfo included in event")
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
        } receiveValue: { message in

            if let binInfo = message.binInfo {
                XCTAssertNotNil(binInfo.brand)
                XCTAssertNotNil(binInfo.funding)
                XCTAssertNotNil(binInfo.issuer)
                binInfoExpectation.fulfill()
            }
        }.store(in: &cancellables)

        cardNumberTextField.text = "4242424242424242"
        
        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }
    
    func testBinInfoClearedWhenDigitsBelow6() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""
        
        let binInfoReceivedExpectation = self.expectation(description: "BinInfo received")
        let binInfoClearedExpectation = self.expectation(description: "BinInfo cleared")
        var hasSeenBinInfo = false
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
        } receiveValue: { message in
            
            if message.binInfo != nil && !hasSeenBinInfo {
                hasSeenBinInfo = true
                binInfoReceivedExpectation.fulfill()
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    print("DEBUG: Clearing text to 4242")
                    cardNumberTextField.text = "4242"
                }
            }
            
            if hasSeenBinInfo && message.binInfo == nil && !message.empty {
                binInfoClearedExpectation.fulfill()
            }
        }.store(in: &cancellables)
        
        cardNumberTextField.text = "424242"
        
        waitForExpectations(timeout: 10.0)
    }
    
    func testBinLookupNotTriggeredWhenDisabled() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = false
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""

        let noBinInfoExpectation = self.expectation(description: "No BinInfo when disabled")

        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
        } receiveValue: { message in
            XCTAssertNil(message.binInfo)
        }.store(in: &cancellables)
        
        cardNumberTextField.text = "4242424242424242"

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            noBinInfoExpectation.fulfill()
        }

        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }
    
    func testBinLookupCaching() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""

        BinLookup.clearCache()

        let firstLookupExpectation = self.expectation(description: "First BIN lookup")
        let secondLookupExpectation = self.expectation(description: "Second BIN lookup (cached)")

        var lookupCount = 0

        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            if message.binInfo != nil {
                lookupCount += 1
                if lookupCount == 1 {
                    firstLookupExpectation.fulfill()
                } else if lookupCount == 2 {
                    secondLookupExpectation.fulfill()
                }
            }
        }.store(in: &cancellables)

        cardNumberTextField.text = "424242"
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            cardNumberTextField.text = ""
            cardNumberTextField.text = "424242"
        }
        
        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }
    
    func testForceEventSendsEventWithBinInfo() throws {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        BasisTheoryElements.basePath = "https://api.flock-dev.com"
        BasisTheoryElements.apiKey = Configuration.getConfiguration().btApiKey ?? ""
        
        let forceEventExpectation = self.expectation(description: "Force event sends binInfo")
        var receivedBinInfo = false
        
        var cancellables = Set<AnyCancellable>()
        cardNumberTextField.subject.sink { completion in
            print(completion)
        } receiveValue: { message in
            if message.binInfo != nil && !receivedBinInfo {
                receivedBinInfo = true
                forceEventExpectation.fulfill()
            }
        }.store(in: &cancellables)

        cardNumberTextField.text = "424242"
        
        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }

    func testSelectedNetworkClearedWhenBinInfoCleared() {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        cardNumberTextField.coBadgedSupport = [.cartesBancaires]

        cardNumberTextField.text = "4242424242424242"

        NotificationCenter.default.post(
            name: NSNotification.Name("CardBrandSelected"),
            object: "visa"
        )

        XCTAssertEqual(cardNumberTextField.selectedNetwork, "visa")

        let expectation = self.expectation(description: "Selected network cleared")

        var cancellables = Set<AnyCancellable>()
        var eventReceived = false
        cardNumberTextField.subject.sink { completion in
        } receiveValue: { event in
            if eventReceived && event.selectedNetwork == nil {
                expectation.fulfill()
            }
            eventReceived = true
        }.store(in: &cancellables)

        cardNumberTextField.text = ""

        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }

    func testBrandOptionsNotificationSentWhenCoBadgedSupportConfigured() {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        cardNumberTextField.coBadgedSupport = [.cartesBancaires]

        let expectation = self.expectation(description: "Brand options notification sent")

        var cancellables = Set<AnyCancellable>()
        NotificationCenter.default.publisher(for: NSNotification.Name("CardNumberBrandOptionsUpdated"))
            .sink { notification in
                if let brandOptions = notification.object as? [String] {
                    XCTAssertTrue(brandOptions.contains("visa"))
                    expectation.fulfill()
                }
            }
            .store(in: &cancellables)

        cardNumberTextField.text = "424242"

        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }

    func testBrandOptionsNotificationNotSentWhenCoBadgedSupportEmpty() {
        let cardNumberTextField = CardNumberUITextField()
        cardNumberTextField.binLookup = true
        cardNumberTextField.coBadgedSupport = []

        let expectation = self.expectation(description: "Brand options notification should not be sent")
        expectation.isInverted = true

        var cancellables = Set<AnyCancellable>()
        NotificationCenter.default.publisher(for: NSNotification.Name("CardNumberBrandOptionsUpdated"))
            .sink { notification in
                expectation.fulfill()
            }
            .store(in: &cancellables)

        cardNumberTextField.text = "424242"

        waitForExpectations(timeout: TIMEOUT_EXPECTATION)
    }
}

final class CardReadingTests: XCTestCase {
    func testNormalizesOnlyOneUnambiguousDate() {
        let number = "4242 4242 4242 4242"
        XCTAssertEqual(CardReading.parse([number, "12/2032", "123"])?.expiry, "12/32")
        for date in ["12/20", "13/32", "123", "12/32 10/32"] {
            let result = CardReading.parse([number, date])
            XCTAssertEqual(result?.number, "4242424242424242")
            XCTAssertNil(result?.expiry)
        }
        XCTAssertNil(CardReading.parse([number, "12/32", "01/31"])?.expiry)
    }

    func testRejectsMultipleOrUnrecognizedCards() {
        XCTAssertNil(CardReading.parse(["4242424242424242", "5555555555554444"]))
        XCTAssertNil(CardReading.parse(["4242424242424243"]))
        XCTAssertEqual(CardReading.parse(["42424242", "42424242", "THRU08/34 123"])?.code, "123")
        XCTAssertEqual(CardReading.parse(["4000 0000", "0000 0002", "VALID THRU 08-2034"])?.expiry, "08/34")
        XCTAssertEqual(CardReading.parse(["378282246310005", "CID 1234"])?.code, "1234")
        XCTAssertNil(CardReading.parse(["4242424242424242", "123", "456"])?.code)
    }

    @MainActor func testScanFieldsDoNotMirrorDigitsOrExposeClipboardActions() {
        let number = CardNumberUITextField()
        let mirror = TextElementUITextField()
        mirror.setValueRef(element: number)
        number.protectScanInput()
        number.text = "4242424242424242"
        XCTAssertTrue(number.metadata.valid)
        XCTAssertNil(number.text)
        XCTAssertNil(number.attributedText)
        XCTAssertNil(number.cardMetadata.cardBin)
        XCTAssertNil(number.cardMetadata.cardLast4)
        XCTAssertTrue(mirror.metadata.empty)
        XCTAssertFalse(number.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertTrue(number.metadata.empty)
    }

    func testUntrustedNumberDoesNotContributeDetailsToPreviousCard() {
        let previous = "4242424242424242"
        XCTAssertNil(CardReading.parse(["5555 5555 5555 4445", "09/34", "123"]))
        XCTAssertNil(CardReading.parse([previous, "5555555555554444", "09/34"]))
        XCTAssertNil(CardReading.parse(["09/34", "123"]))
        XCTAssertEqual(CardReading.parse([previous, "CVV 424"])?.code, "424")
        XCTAssertNil(CardReading.parse([previous, "424"])?.code)
    }

    @MainActor func testStaleNetworkResponseAfterScan() {
        let number = CardNumberUITextField()
        number.binLookup = true
        number.applyScannedNumber("4242424242424242")
        XCTAssertFalse(number.acceptsLookupResponse(generation: 0, bin: "424242"))
        number.text = ""
        number.text = "555555"
        XCTAssertTrue(number.acceptsLookupResponse(generation: 1, bin: "555555"))
        number.text = "400000"
        XCTAssertFalse(number.acceptsLookupResponse(generation: 1, bin: "555555"))
        XCTAssertTrue(number.acceptsLookupResponse(generation: 1, bin: "400000"))
        number.text = ""
        XCTAssertFalse(number.acceptsLookupResponse(generation: 1, bin: "400000"))
    }

    @MainActor func testBrandReplacementAndManualReset() {
        let number = CardNumberUITextField()
        number.text = "378282246310005"
        number.applyScannedNumber("4242424242424242")
        XCTAssertEqual(number.getValue(), "4242424242424242")
        XCTAssertTrue(number.metadata.complete)
        XCTAssertTrue(number.hasScannedNumber)
        number.text = ""
        number.text = "5555555555554444"
        XCTAssertFalse(number.hasScannedNumber)
        XCTAssertTrue(number.scanProtected)
    }

    @MainActor func testDetachAndReentrantCancellationReleaseInlineScan() {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let slot = UIView(frame: host.view.bounds)
        host.view.addSubview(slot)
        let controls = CardScanner.Controls()
        let number = CardNumberUITextField()
        let expiry = CardExpirationDateUITextField()
        let code = CardVerificationCodeUITextField()
        var statuses: [CardScanStatus] = []
        func start(_ cancel: Bool) {
            CardScanner.present(from: host, number: number, expiry: expiry, cvc: code,
                                previewIn: slot, controls: controls) { status, _ in
                statuses.append(status)
                if cancel && status == .starting { controls.cancel() }
            }
        }
        start(true)
        XCTAssertEqual(statuses, [.starting, .cancelled])
        XCTAssertTrue(host.children.isEmpty)
        statuses.removeAll()
        start(false)
        start(false)
        slot.removeFromSuperview()
        XCTAssertEqual(statuses, [.starting, .scanning, .unavailable, .cancelled])
        XCTAssertTrue(host.children.isEmpty)
        XCTAssertTrue(slot.subviews.isEmpty)
        XCTAssertFalse(number.scanProtected)
    }

    func testAgreement() {
        var gate = ScanAgreement()
        let pan = CardReading.parse(["4000000000000002"])!
        XCTAssertNil(gate.observe(pan, at: 0))
        XCTAssertNotNil(gate.observe(pan, at: 1))
        let other = CardReading.parse(["5555555555554444", "08/34", "123"])!
        XCTAssertNil(gate.observe(other, at: 1.1))
        XCTAssertNil(gate.observe(other, at: 1.2))
        XCTAssertEqual(gate.fields, ["number"])
        let back = CardReading.parse([pan.number, "08/34", "123"])!
        XCTAssertNil(gate.observe(back, at: 2)?.code)
        XCTAssertEqual(gate.observe(back, at: 3)?.code, "123")
        XCTAssertEqual(gate.fields, ["number", "expiry", "cvc"])
    }
}

final class ScanReadingCaseTests: XCTestCase {
    private struct Case {
        let name: String
        let lines: [String]
        var number: String? = nil
        var expiry: String? = nil
        var code: String? = nil
        var fields: [String] = []
    }

    private let cases: [Case] = [
        Case(name: "all fields", lines: ["4242 4242 4242 4242", "VALID THRU", "12/32", "CVV", "123"],
             number: "4242424242424242", expiry: "12/32", code: "123", fields: ["number", "expiry", "cvc"]),
        Case(name: "no number", lines: ["VALID THRU", "12/32", "CVV", "123"]),
        Case(name: "19-digit Visa", lines: ["4242 4242 4242 4242 428"],
             number: "4242424242424242428", fields: ["number"]),
        Case(name: "Amex with 4-digit CID", lines: ["3782 822463 10005", "CID", "1234", "09/31"],
             number: "378282246310005", expiry: "09/31", code: "1234", fields: ["number", "expiry", "cvc"]),
        Case(name: "Amex ignores 3-digit code", lines: ["3782 822463 10005", "123"],
             number: "378282246310005", fields: ["number"]),
        Case(name: "wrapped number", lines: ["5555 5555", "5555 4444"],
             number: "5555555555554444", fields: ["number"]),
        Case(name: "past valid-from date and 4-digit year", lines: ["6011 1111 1111 1117", "VALID FROM", "01/24", "EXP", "11/2030"],
             number: "6011111111111117", expiry: "11/30", fields: ["number", "expiry"]),
        Case(name: "one stray number is taken as the code", lines: ["4242 4242 4242 4242", "781"],
             number: "4242424242424242", code: "781", fields: ["number", "cvc"]),
        Case(name: "two stray numbers leave the code empty", lines: ["4242 4242 4242 4242", "781", "359"],
             number: "4242424242424242", fields: ["number"]),
        Case(name: "two cards in one frame", lines: ["4242 4242 4242 4242", "5555 5555 5555 4444"]),
        Case(name: "number only", lines: ["4242 4242 4242 4242"],
             number: "4242424242424242", fields: ["number"]),
        Case(name: "number and code without a date", lines: ["4242 4242 4242 4242", "CVV", "123"],
             number: "4242424242424242", code: "123", fields: ["number", "cvc"]),
        Case(name: "17 digits is not a valid Visa length", lines: ["4242 4242 4242 4242 6"])
    ]

    func testSharedCaseTable() {
        for item in cases {
            var gate = ScanAgreement()
            if let reading = CardReading.parse(item.lines) {
                _ = gate.observe(reading, at: 0)
                _ = gate.observe(reading, at: 1)
            }
            XCTAssertEqual(gate.number, item.number, item.name)
            XCTAssertEqual(gate.expiry, item.expiry, item.name)
            XCTAssertEqual(gate.code, item.code, item.name)
            XCTAssertEqual(gate.fields, item.fields, item.name)
        }
    }
}

final class ScanDeadlineTests: XCTestCase {
    func testNothingReadTimesOutAtNumberTimeout() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertEqual(deadline.nextCheck(), 20)
        XCTAssertNil(deadline.due(now: 19.9))
        XCTAssertEqual(deadline.due(now: 20), .timedOut)
    }

    func testNumberOnlySettlesToPartial() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertNil(deadline.read(fields: ["number"], complete: false, now: 5))
        XCTAssertEqual(deadline.nextCheck(), 8)
        XCTAssertNil(deadline.due(now: 7.9))
        XCTAssertEqual(deadline.due(now: 8), .partial)
    }

    func testNewFieldRestartsSettle() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        _ = deadline.read(fields: ["number"], complete: false, now: 5)
        _ = deadline.read(fields: ["number", "expiry"], complete: false, now: 7)
        XCTAssertNil(deadline.due(now: 9))
        XCTAssertEqual(deadline.due(now: 10), .partial)
    }

    func testRepeatedFieldsDoNotRestartSettle() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        _ = deadline.read(fields: ["number"], complete: false, now: 5)
        _ = deadline.read(fields: ["number"], complete: false, now: 7)
        XCTAssertEqual(deadline.due(now: 8), .partial)
    }

    func testDetailCapEndsWhileFieldsKeepArriving() {
        var deadline = ScanDeadline(numberTimeout: 20, detailTimeout: 4, settle: 3)
        deadline.start(now: 0)
        _ = deadline.read(fields: ["number"], complete: false, now: 1)
        _ = deadline.read(fields: ["number", "expiry"], complete: false, now: 3)
        XCTAssertEqual(deadline.nextCheck(), 5)
        XCTAssertNil(deadline.due(now: 4.9))
        XCTAssertEqual(deadline.due(now: 5), .partial)
    }

    func testAllThreeCompleteFills() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertEqual(deadline.read(fields: ["number", "expiry", "cvc"], complete: true, now: 2), .filled)
    }

    func testThreeFieldsThatAreNotCompleteSettleToPartial() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertNil(deadline.read(fields: ["number", "expiry", "cvc"], complete: false, now: 2))
        XCTAssertEqual(deadline.due(now: 5), .partial)
    }

    func testNothingIsDueBeforeStart() {
        let deadline = ScanDeadline()
        XCTAssertNil(deadline.nextCheck())
        XCTAssertNil(deadline.due(now: 100))
    }
}

final class ScanZoomTests: XCTestCase {
    func testStartsFartherBackOnlyWhenSupported() {
        XCTAssertEqual(ScanZoom.initial(distanceMM: -1, limit: 3), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 70, limit: 3), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 200, limit: 1), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 150, limit: 2), 1.5)
    }

    func testPinchStaysWithinDeviceAndScannerLimits() {
        XCTAssertEqual(ScanZoom.factor(0.1, base: 2, minimum: 1, maximum: 8), 2)
        XCTAssertEqual(ScanZoom.factor(1.5, base: 2, minimum: 1, maximum: 8), 3)
        XCTAssertEqual(ScanZoom.factor(5, base: 1, minimum: 1, maximum: 8), 2)
        XCTAssertEqual(ScanZoom.factor(2, base: 2, minimum: 1, maximum: 3), 3)
        XCTAssertEqual(ScanZoom.factor(1, base: 1, minimum: 1.2, maximum: 3), 1.2)
    }
}
