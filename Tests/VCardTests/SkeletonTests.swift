import XCTest
@testable import VCard

final class SkeletonTests: XCTestCase {
    func testVCardHoldsVersion() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nEND:VCARD\r\n")
        XCTAssertEqual(card.version, .v4_0)
    }
}
