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

    #if targetEnvironment(simulator)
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
