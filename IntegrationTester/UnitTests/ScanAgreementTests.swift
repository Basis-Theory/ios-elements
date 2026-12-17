import XCTest
import BasisTheoryElements
@testable import BasisTheoryElementsScan

final class ScanAgreementTests: XCTestCase {
    func testFieldsNeedTwoAgreeingReadsWithTheNumber() {
        var agreement = ScanAgreement()
        let pan = CardReading.parse(["4000000000000002"])!
        XCTAssertNil(agreement.observe(pan, at: 0))
        XCTAssertNotNil(agreement.observe(pan, at: 1))
        let other = CardReading.parse(["5555555555554444", "08/34", "123"])!
        XCTAssertNil(agreement.observe(other, at: 1.1))
        XCTAssertNil(agreement.observe(other, at: 1.2))
        XCTAssertEqual(agreement.fields, [.number])
        let back = CardReading.parse([pan.number, "08/34", "123"])!
        XCTAssertNil(agreement.observe(back, at: 2)?.code)
        XCTAssertEqual(agreement.observe(back, at: 3)?.code, "123")
        XCTAssertEqual(agreement.fields, [.number, .expiry, .cvc])
    }

    private struct Case {
        let name: String
        let lines: [String]
        var number: String? = nil
        var expiry: String? = nil
        var code: String? = nil
        var fields: [CardScanField] = []
    }

    private let cases: [Case] = [
        Case(name: "all fields", lines: ["4242 4242 4242 4242", "VALID THRU", "12/32", "CVV", "123"],
             number: "4242424242424242", expiry: "12/32", code: "123", fields: [.number, .expiry, .cvc]),
        Case(name: "no number", lines: ["VALID THRU", "12/32", "CVV", "123"]),
        Case(name: "19-digit Visa", lines: ["4242 4242 4242 4242 428"],
             number: "4242424242424242428", fields: [.number]),
        Case(name: "Amex with 4-digit CID", lines: ["3782 822463 10005", "CID", "1234", "09/31"],
             number: "378282246310005", expiry: "09/31", code: "1234", fields: [.number, .expiry, .cvc]),
        Case(name: "Amex ignores 3-digit code", lines: ["3782 822463 10005", "123"],
             number: "378282246310005", fields: [.number]),
        Case(name: "wrapped number", lines: ["5555 5555", "5555 4444"],
             number: "5555555555554444", fields: [.number]),
        Case(name: "a 16-digit row with a 3-digit row that joins to a valid 19-digit number is ambiguous",
             lines: ["4242 4242 4242 4242", "428"]),
        Case(name: "a dashed date under the number is not a tail", lines: ["4242 4242 4242 4242", "8-32"],
             number: "4242424242424242", expiry: "08/32", fields: [.number, .expiry]),
        Case(name: "a spaced date under the number is not a tail", lines: ["4242 4242 4242 4242", "8 32", "CVV 123"],
             number: "4242424242424242", expiry: "08/32", code: "123", fields: [.number, .expiry, .cvc]),
        Case(name: "the same ambiguity with uneven groups reads nothing", lines: ["42424242 4242 4242", "428"]),
        Case(name: "a 19-digit number wrapped as 8 and 11 digits joins", lines: ["4242 4242", "4242 4242 428"],
             number: "4242424242424242428", fields: [.number]),
        Case(name: "a code row never joins in front of a misread number", lines: ["CVV", "421", "5555 5555 5555 4445", "12/32"]),
        Case(name: "a labelled code above the number stays the code", lines: ["CVV", "422", "5555 5555 5555 4444", "12/32"],
             number: "5555555555554444", expiry: "12/32", code: "422", fields: [.number, .expiry, .cvc]),
        Case(name: "a labelled code never becomes the start of an Amex number", lines: ["CID", "3782", "822463 10005", "09/31"]),
        Case(name: "a label above the number does not lift the ambiguity of a 3-digit tail",
             lines: ["VALID THRU", "42424242 4242 4242", "428", "12/32"]),
        Case(name: "dashed number groups still join", lines: ["5555-5555", "5555-4444"],
             number: "5555555555554444", fields: [.number]),
        Case(name: "past valid-from date and 4-digit year",
             lines: ["6011 1111 1111 1117", "VALID FROM", "01/24", "EXP", "11/2030"],
             number: "6011111111111117", expiry: "11/30", fields: [.number, .expiry]),
        Case(name: "one stray number is taken as the code", lines: ["4242 4242 4242 4242", "781"],
             number: "4242424242424242", code: "781", fields: [.number, .cvc]),
        Case(name: "two stray numbers leave the code empty", lines: ["4242 4242 4242 4242", "781", "359"],
             number: "4242424242424242", fields: [.number]),
        Case(name: "two cards in one frame", lines: ["4242 4242 4242 4242", "5555 5555 5555 4444"]),
        Case(name: "number only", lines: ["4242 4242 4242 4242"],
             number: "4242424242424242", fields: [.number]),
        Case(name: "number and code without a date", lines: ["4242 4242 4242 4242", "CVV", "123"],
             number: "4242424242424242", code: "123", fields: [.number, .cvc]),
        Case(name: "17 digits is not a valid Visa length", lines: ["4242 4242 4242 4242 6"])
    ]

    func testReadingCases() {
        for item in cases {
            var agreement = ScanAgreement()
            if let reading = CardReading.parse(item.lines) {
                _ = agreement.observe(reading, at: 0)
                _ = agreement.observe(reading, at: 1)
            }
            XCTAssertEqual(agreement.number, item.number, item.name)
            XCTAssertEqual(agreement.expiry, item.expiry, item.name)
            XCTAssertEqual(agreement.code, item.code, item.name)
            XCTAssertEqual(agreement.fields, item.fields, item.name)
        }
    }
}
