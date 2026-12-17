import XCTest
@testable import BasisTheoryElementsScan

final class ScanZoomTests: XCTestCase {
    func testStartsFartherBackOnlyWhenSupported() {
        XCTAssertEqual(ScanZoom.initial(distanceMM: -1, limit: 3), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 70, limit: 3), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 200, limit: 1), 1)
        XCTAssertEqual(ScanZoom.initial(distanceMM: 150, limit: 2), 1.5)
    }

    func testZoomStaysWithinDeviceAndScannerLimits() {
        XCTAssertEqual(ScanZoom.factor(0.1, base: 2, minimum: 1, maximum: 8), 2)
        XCTAssertEqual(ScanZoom.factor(1.5, base: 2, minimum: 1, maximum: 8), 3)
        XCTAssertEqual(ScanZoom.factor(5, base: 1, minimum: 1, maximum: 8), 2)
        XCTAssertEqual(ScanZoom.factor(2, base: 2, minimum: 1, maximum: 3), 3)
        XCTAssertEqual(ScanZoom.factor(1, base: 1, minimum: 1.2, maximum: 3), 1.2)
    }
}
