import XCTest
@testable import BasisTheoryElementsScan

final class ScanDeadlineTests: XCTestCase {
    func testNothingReadTimesOutAtNumberTimeout() {
        var deadline = ScanDeadline(numberTimeout: 20)
        deadline.start(now: 0)
        XCTAssertEqual(deadline.nextCheck(), 20)
        XCTAssertNil(deadline.due(now: 19.9))
        XCTAssertEqual(deadline.due(now: 20), .timeout)
    }

    func testNumberOnlySettlesToFilled() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertNil(deadline.read(fields: [.number], complete: false, now: 5))
        XCTAssertEqual(deadline.nextCheck(), 8)
        XCTAssertNil(deadline.due(now: 7.9))
        XCTAssertEqual(deadline.due(now: 8), .filled)
    }

    func testNewFieldRestartsSettle() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        _ = deadline.read(fields: [.number], complete: false, now: 5)
        _ = deadline.read(fields: [.number, .expiry], complete: false, now: 7)
        XCTAssertNil(deadline.due(now: 9))
        XCTAssertEqual(deadline.due(now: 10), .filled)
    }

    func testRepeatedFieldsDoNotRestartSettle() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        _ = deadline.read(fields: [.number], complete: false, now: 5)
        _ = deadline.read(fields: [.number], complete: false, now: 7)
        XCTAssertEqual(deadline.due(now: 8), .filled)
    }

    func testDetailWindowEndsWhileFieldsKeepArriving() {
        var deadline = ScanDeadline(numberTimeout: 20, detailWindow: 4, settle: 3)
        deadline.start(now: 0)
        _ = deadline.read(fields: [.number], complete: false, now: 1)
        _ = deadline.read(fields: [.number, .expiry], complete: false, now: 3)
        XCTAssertEqual(deadline.nextCheck(), 5)
        XCTAssertNil(deadline.due(now: 4.9))
        XCTAssertEqual(deadline.due(now: 5), .filled)
    }

    func testAllThreeCompleteFillsAtOnce() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertEqual(deadline.read(fields: [.number, .expiry, .cvc], complete: true, now: 2), .filled)
    }

    func testThreeFieldsThatAreNotCompleteSettle() {
        var deadline = ScanDeadline()
        deadline.start(now: 0)
        XCTAssertNil(deadline.read(fields: [.number, .expiry, .cvc], complete: false, now: 2))
        XCTAssertEqual(deadline.due(now: 5), .filled)
    }

    func testNothingIsDueBeforeStart() {
        let deadline = ScanDeadline()
        XCTAssertNil(deadline.nextCheck())
        XCTAssertNil(deadline.due(now: 100))
    }
}
