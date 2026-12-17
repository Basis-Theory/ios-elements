import XCTest
@_spi(CardScan) @testable import BasisTheoryElements
@testable import BasisTheoryElementsScan

final class ScanFieldsTests: XCTestCase {
    @MainActor func testScannedValueIsNeverExposed() {
        let number = CardNumberUITextField()
        let mirror = TextElementUITextField()
        mirror.setValueRef(element: number)
        number.setScannedValue("4242424242424242")
        XCTAssertTrue(number.isScanned)
        XCTAssertTrue(number.metadata.valid)
        XCTAssertNil(number.text)
        XCTAssertNil(number.attributedText)
        XCTAssertNil(number.cardMetadata.cardBin)
        XCTAssertNil(number.cardMetadata.cardLast4)
        XCTAssertTrue(mirror.metadata.empty)
        XCTAssertFalse(number.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertTrue(number.metadata.empty)
        XCTAssertFalse(number.isScanned)
    }

    @MainActor func testScanOfTheTypedNumberStillRefreshesMirrors() {
        let number = CardNumberUITextField()
        let mirror = TextElementUITextField()
        mirror.setValueRef(element: number)
        number.text = "4242424242424242"
        XCTAssertFalse(mirror.metadata.empty)
        XCTAssertEqual(number.cardMetadata.cardLast4, "4242")
        number.setScannedValue("4242424242424242")
        XCTAssertTrue(mirror.metadata.empty)
        XCTAssertNil(number.cardMetadata.cardLast4)
    }

    @MainActor func testTypedValueAfterClearingBehavesAsBefore() {
        let number = CardNumberUITextField()
        number.setScannedValue("4242424242424242")
        XCTAssertTrue(number.metadata.complete)
        number.text = ""
        XCTAssertFalse(number.isScanned)
        number.text = "5555555555554444"
        XCTAssertFalse(number.isScanned)
        XCTAssertEqual(number.getValue(), "5555555555554444")
        XCTAssertEqual(number.cardMetadata.cardLast4, "4444")
    }

    @MainActor func testEditCountIgnoresMetadataRefreshes() {
        let number = CardNumberUITextField()
        number.text = "4242424242424242"
        let edits = number.editCount
        number.triggerTextChange()
        XCTAssertEqual(number.editCount, edits)
        number.text = "4242424242424243"
        XCTAssertEqual(number.editCount, edits + 1)
    }

    @MainActor func testScannedExpiryIsNotPubliclyResolvable() {
        let expiry = CardExpirationDateUITextField()
        expiry.setScannedValue("12/32")
        XCTAssertEqual(JSON.elementValueReference(expiry.month()).value as? String, "")
        XCTAssertEqual(JSON.elementValueReference(expiry.year()).value as? String, "")
        XCTAssertEqual(JSON.elementValueReference(expiry.format(dateFormat: "yyyy-MM")).value as? String, "")
        XCTAssertEqual(expiry.month().getValue(), "12")
        XCTAssertEqual(expiry.year().getValue(), "2032")
        let formatted = expiry.format(dateFormat: "yyyy-MM")
        expiry.text = ""
        expiry.text = "11/31"
        XCTAssertEqual(JSON.elementValueReference(expiry.month()).value as? String, "11")
        XCTAssertEqual(JSON.elementValueReference(formatted).value as? String, "2031-11")
    }

    @MainActor func testReferenceOfAReleasedFieldIsIncomplete() {
        var expiry: CardExpirationDateUITextField? = CardExpirationDateUITextField()
        expiry?.text = "12/32"
        let year = expiry!.year()
        let formatted = expiry!.format(dateFormat: "yyyy-MM")
        XCTAssertEqual(year.isComplete, true)
        expiry = nil
        XCTAssertEqual(year.isComplete, false)
        XCTAssertEqual(formatted.isComplete, false)
        XCTAssertEqual(formatted.getValue(), "")
    }

    @MainActor func testClearedScannedExpiryResolvesSafely() {
        let expiry = CardExpirationDateUITextField()
        expiry.setScannedValue("12/32")
        let year = expiry.year()
        let month = expiry.month()
        XCTAssertEqual(year.isComplete, true)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertTrue(expiry.metadata.empty)
        XCTAssertEqual(year.getValue(), "")
        XCTAssertEqual(month.getValue(), "")
        XCTAssertEqual(year.isComplete, false)
        XCTAssertEqual(JSON.elementValueReference(year).value as? String, "")
    }

    @MainActor func testFormattedExpiryReferenceFollowsTheField() {
        let expiry = CardExpirationDateUITextField()
        expiry.setScannedValue("12/32")
        let formatted = expiry.format(dateFormat: "yyyy-MM")
        XCTAssertEqual(formatted.getValue(), "2032-12")
        XCTAssertEqual(formatted.isComplete, true)
        XCTAssertEqual(JSON.elementValueReference(formatted).value as? String, "")
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertEqual(formatted.getValue(), "")
        XCTAssertEqual(formatted.isComplete, false)
        expiry.text = "11/31"
        XCTAssertEqual(JSON.elementValueReference(formatted).value as? String, "2031-11")
    }

    @MainActor func testCopiesOfAScannedValueStayProtected() {
        let expiry = CardExpirationDateUITextField()
        expiry.setScannedValue("12/32")
        let destination = CardExpirationDateUITextField()
        destination.setValue(month: expiry.month(), year: expiry.year())
        XCTAssertTrue(destination.isScanned)
        XCTAssertTrue(destination.metadata.complete)
        XCTAssertEqual(JSON.elementValueReference(destination.year()).value as? String, "")
        let plain = TextElementUITextField()
        plain.setValue(elementValueReference: expiry.month())
        XCTAssertTrue(plain.isScanned)
        XCTAssertNil(plain.getMaskedValue())
        let typed = CardExpirationDateUITextField()
        typed.text = "11/31"
        let copy = CardExpirationDateUITextField()
        copy.setValue(month: typed.month(), year: typed.year())
        XCTAssertFalse(copy.isScanned)
        XCTAssertEqual(JSON.elementValueReference(copy.month()).value as? String, "11")
    }

    @MainActor func testCoBadgedNumberFieldIsNotScanned() {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let number = CardNumberUITextField()
        number.coBadgedSupport = [.cartesBancaires]
        let scanner = CardScanner(number: number, expiry: CardExpirationDateUITextField(),
                                  cvc: CardVerificationCodeUITextField())
        var statuses: [CardScanStatus] = []
        scanner.onStatus = { status, _ in statuses.append(status) }
        scanner.start(from: host)
        XCTAssertEqual(statuses, [.unavailable])
        XCTAssertFalse(scanner.isScanning)
    }

    #if targetEnvironment(simulator)
    @MainActor func testScanOutlivesAReleasedScanner() {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let slot = UIView(frame: host.view.bounds)
        host.view.addSubview(slot)
        var scanner: CardScanner? = CardScanner(number: CardNumberUITextField(), expiry: CardExpirationDateUITextField(),
                                                cvc: CardVerificationCodeUITextField())
        scanner?.start(from: host, preview: slot)
        scanner = nil
        XCTAssertFalse(slot.subviews.isEmpty)
        slot.removeFromSuperview()
        XCTAssertTrue(slot.subviews.isEmpty)
    }

    @MainActor func testScannerLifecycle() {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let slot = UIView(frame: host.view.bounds)
        host.view.addSubview(slot)
        let number = CardNumberUITextField()
        let scanner = CardScanner(number: number, expiry: CardExpirationDateUITextField(),
                                  cvc: CardVerificationCodeUITextField())
        var statuses: [CardScanStatus] = []
        scanner.onStatus = { status, _ in statuses.append(status) }

        number.text = "4242424242424242"
        scanner.start(from: host, preview: slot)
        XCTAssertTrue(number.metadata.empty)
        XCTAssertEqual(statuses, [.starting, .scanning])
        XCTAssertTrue(scanner.isScanning)
        number.triggerTextChange()
        XCTAssertTrue(scanner.isScanning)
        number.text = "4"
        XCTAssertEqual(statuses, [.starting, .scanning, .cancelled])
        XCTAssertFalse(scanner.isScanning)
        XCTAssertTrue(slot.subviews.isEmpty)

        statuses.removeAll()
        scanner.start(from: host, preview: slot)
        scanner.start(from: host, preview: slot)
        XCTAssertEqual(statuses, [.starting, .scanning, .unavailable])
        slot.removeFromSuperview()
        XCTAssertEqual(statuses.last, .cancelled)
        XCTAssertFalse(scanner.isScanning)
    }
    #endif
}
