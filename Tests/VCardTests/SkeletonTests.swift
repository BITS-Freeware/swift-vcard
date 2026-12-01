import XCTest
@testable import VCard

final class SkeletonTests: XCTestCase {
    func testVCardHoldsVersion() {
        let card = VCard(version: "4.0")
        XCTAssertEqual(card.version, "4.0")
    }
}
