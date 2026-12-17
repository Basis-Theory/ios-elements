import Foundation

extension BasisTheoryElements {
    @_spi(CardScan) public static func logScan(status: String, fields: [String]) {
        TelemetryLogging.info("CardScanner status", attributes: ["status": status, "fields": fields])
    }
}
