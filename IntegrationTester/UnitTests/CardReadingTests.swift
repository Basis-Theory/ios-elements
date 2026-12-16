import XCTest
import BasisTheoryElements
@testable import BasisTheoryElementsScan

final class CardReadingTests: XCTestCase {
    private let number = "4242 4242 4242 4242"

    func testNormalizesOnlyOneUnambiguousDate() {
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

    func testDetailsNeedTheNumberInTheSameFrame() {
        let previous = "4242424242424242"
        XCTAssertNil(CardReading.parse(["5555 5555 5555 4445", "09/34", "123"]))
        XCTAssertNil(CardReading.parse([previous, "5555555555554444", "09/34"]))
        XCTAssertNil(CardReading.parse(["09/34", "123"]))
        XCTAssertEqual(CardReading.parse([previous, "CVV 424"])?.code, "424")
        XCTAssertNil(CardReading.parse([previous, "424"])?.code)
    }
}
