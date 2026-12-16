//
//  SplitCardElementsIntegrationTesterUITests.swift
//  AcceptanceTests
//
//  Created by Amber Torres on 12/20/22.
//

import Foundation

import XCTest
import BasisTheoryElements
import Combine

final class SplitCardElementsIntegrationTesterUITests: XCTestCase {
    private var app: XCUIApplication = XCUIApplication()
    
    override func setUpWithError() throws {
        app.launch()
        
        let textElementExampleButton = app.buttons["Split Card Elements Example"]
        textElementExampleButton.press(forDuration: 0.1)
    }
    
    override func tearDownWithError() throws { }
    
    func testTextSetter() throws {
        let setTextButton = app.buttons["Set Text"]
        setTextButton.press(forDuration: 0.1)
        
        let cardNumberTextField = app.textFields["Card Number"]
        let expirationDateTextField = app.textFields["MM/YY"]
        let cvcTextField = app.textFields["CVC"]
        
        XCTAssertEqual(cardNumberTextField.value as! String, "4242 4242 4242 4242")
        XCTAssertEqual(expirationDateTextField.value as! String, "10/26")
        XCTAssertEqual(cvcTextField.value as! String, "909")
    }
    
    
    func testCardNumberMaskForVisaToAmericanExpress() throws {
        let validVisaCardNumber = "4242424242424242"
        let invalidVisaCardNumber = "42424242424242xx"
        
        let validAmericanExpressCardNumber = "348570250878868"
        let invalidAmericanExpressCardNumber = "34xx70250878868"
        
        let visaValidCVC = "432"
        let visaInvalidCVC = "4321"
        
        let americanExpressValidCVC = "1234"
        let americanExpressInvalidCVC = "12345"
        
        let cardNumberTextField = app.textFields["Card Number"]
        cardNumberTextField.tap()
        
        cardNumberTextField.typeText(validVisaCardNumber)
        XCTAssertEqual(cardNumberTextField.value as! String, "4242 4242 4242 4242")
        
        let visaCardBrandResults = CardBrand.getCardBrand(text: validVisaCardNumber)
        XCTAssertEqual(visaCardBrandResults.bestMatchCardBrand!.cardBrandName, CardBrandName.visa)
        
        cardNumberTextField.doubleTap()
        
        cardNumberTextField.typeText(invalidVisaCardNumber)
        XCTAssertEqual(cardNumberTextField.value as! String, "4242 4242 4242 42")
        
        let invalidVisaCardBrandResults = CardBrand.getCardBrand(text: invalidVisaCardNumber)
        XCTAssertEqual(invalidVisaCardBrandResults.bestMatchCardBrand!.cardBrandName, CardBrandName.visa)
        
        try testVisaCVC()
        
        // Change the card from visa to amex to ensure brand change is detected and the mask updates accordingly
        
        cardNumberTextField.doubleTap()
        
        cardNumberTextField.typeText(validAmericanExpressCardNumber)
        XCTAssertEqual(cardNumberTextField.value as! String, "3485 702508 78868")
        
        let cardBrandResults = CardBrand.getCardBrand(text: validAmericanExpressCardNumber)
        XCTAssertEqual(cardBrandResults.bestMatchCardBrand!.cardBrandName, CardBrandName.americanExpress)
        
        cardNumberTextField.doubleTap()
        
        cardNumberTextField.typeText(invalidAmericanExpressCardNumber)
        XCTAssertEqual(cardNumberTextField.value as! String, "3470 250878 868")
        
        try testAmericanExpressCVC()
        
        func testVisaCVC() throws {
            
            let cvcTextField = app.textFields["CVC"]
            cvcTextField.tap()
            
            cvcTextField.typeText(visaValidCVC)
            XCTAssertEqual(cvcTextField.value as! String, "432")
            
            cvcTextField.doubleTap()
            
            cvcTextField.typeText(visaInvalidCVC)
            XCTAssertEqual(cvcTextField.value as! String, "432")
        }
        
        func testAmericanExpressCVC() throws {
            
            let cvcTextField = app.textFields["CVC"]
            cvcTextField.doubleTap()
            
            cvcTextField.typeText(americanExpressValidCVC)
            XCTAssertEqual(cvcTextField.value as! String, "1234")
            
            cvcTextField.doubleTap()
            
            cvcTextField.typeText(americanExpressInvalidCVC)
            XCTAssertEqual(cvcTextField.value as! String, "1234")
        }
    }
    
    func testCvcInputDoesNotChangeWithoutUserActionWhenCardBrandChanges() throws {
        let amExCardNumber = "378282246310005"
        
        let cardNumberTextField = app.textFields["Card Number"]
        cardNumberTextField.tap()
        cardNumberTextField.typeText(amExCardNumber)
        
        let amExCvc = "4321"
        
        let cvcTextField = app.textFields["CVC"]
        cvcTextField.tap()
        cvcTextField.typeText(amExCvc)
        
        XCTAssertEqual(cvcTextField.value as! String, amExCvc)
        
        let visaCardNumber = "4242424242424242"
        
        cardNumberTextField.doubleTap()
        cardNumberTextField.typeText(visaCardNumber)
        
        XCTAssertEqual(cvcTextField.value as! String, amExCvc) // CVC value doesn't change even though new mask is applied
        
        cvcTextField.tap()
        cvcTextField.typeText("5") // user tries to type in 5
        
        XCTAssertEqual(cvcTextField.value as! String, "432") // mask is applied and truncates input after user action
    }
    
    func testMaskedElementSetValueRef() throws {
        let cardNumberTextField = app.textFields["Card Number"]
        let readOnlyTextField = app.textFields["Read Only"]
        
        cardNumberTextField.tap()
        cardNumberTextField.typeText("4242424242")
        
        XCTAssertEqual(readOnlyTextField.value as! String, "4242 4242 42")
    }
    
    func testDoNotAllowInvalidMonths() throws {
        let expirationDateTextField = app.textFields["MM/YY"]
        
        // invalid month
        expirationDateTextField.tap()
        expirationDateTextField.typeText("13")
        XCTAssertEqual(expirationDateTextField.value as! String, "1")
        
        // valid month
        expirationDateTextField.doubleTap()
        expirationDateTextField.typeText("10")
        XCTAssertEqual(expirationDateTextField.value as! String, "10")
        
        // invalid month w/ letter in first/second chars
        expirationDateTextField.doubleTap()
        expirationDateTextField.typeText("ab")
        XCTAssertEqual(expirationDateTextField.value as! String, "MM/YY") // placeholder stays
        
        // invalid month (w/ month starting w/ 2)
        expirationDateTextField.doubleTap()
        expirationDateTextField.typeText("20")
        XCTAssertEqual(expirationDateTextField.value as! String, "02/0")
        

    }
}

#if targetEnvironment(simulator)
final class CardScanUITests: XCTestCase {
    func testCancelAndSwitchModes() {
        let app = XCUIApplication()
        app.launchArguments = ["-scanDemo", "-holdScan"]
        app.launch()
        app.buttons["Scan inline"].tap()
        XCTAssertTrue(app.textFields["Card number"].isHittable)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Scan in popup"].waitForExistence(timeout: 3))
        app.buttons["Scan in popup"].tap()
        app.buttons["Cancel and type"].tap()
        XCTAssertTrue(app.buttons["Scan inline"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Scan in popup"].isEnabled)
        XCTAssertTrue(app.buttons["Clear"].isEnabled)
    }

    func testSyntheticFrames() { exercise(false) }
    func testInline() { exercise(true, inline: true) }
    func testDenseWrappedCard() { exercise(true) }

    func testFixtureWithAllFieldsFills() {
        expectFixture("full", status: "Scan complete. Review the details.", number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutCodeIsPartial() {
        expectFixture("no-cvv", status: "Captured number and expiry date. Enter the security code.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutExpiryIsPartial() {
        expectFixture("no-expiry", status: "Captured number and security code. Enter the expiry date.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithNumberOnlyIsPartial() {
        expectFixture("number-only", status: "Captured number. Enter the expiry date and security code.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutNumberTimesOut() {
        expectFixture("no-number", status: "Scan timed out. Try again with better lighting or type the card.", number: nil)
    }

    private func expectFixture(_ variant: String, status expected: String, number: String?) {
        let app = XCUIApplication()
        app.launchArguments = ["-scanDemo", "-scanFixture", variant]
        app.launch()
        app.buttons["Scan in popup"].tap()
        let status = app.staticTexts["scan-status"]
        let done = NSPredicate(format: "label == %@", expected)
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: done, object: status)], timeout: 120)
        guard result == .completed else {
            XCTFail("Expected '\(expected)' for \(variant). Status was \(status.exists ? status.label : "Scanner still presented")")
            return
        }
        if let number = number {
            XCTAssertEqual(app.textFields["Card number"].value as? String, number)
        }
    }

    private func exercise(_ dense: Bool, inline: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = dense ? ["-scanDemo", "-denseScan"] : ["-scanDemo"]
        app.launch()
        app.buttons[inline ? "Scan inline" : "Scan in popup"].tap()
        let status = app.staticTexts["scan-status"]
        let complete = NSPredicate(format: "label == %@", "Scan complete. Review the details.")
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: complete, object: status)], timeout: 90)
        guard result == .completed else {
            let reason = status.exists ? status.label : "Scanner still presented"
            XCTFail("Expected a complete scan. Status was \(reason)")
            return
        }
        XCTAssertEqual(app.textFields["Card number"].value as? String, dense ? "4000 0000 0000 0002" : "4242 4242 4242 4242")
        XCTAssertEqual(app.textFields["MM/YY"].value as? String, dense ? "08/34" : "12/32")
        XCTAssertEqual(app.textFields["CVC"].value as? String, "123")
    }
}
#endif
