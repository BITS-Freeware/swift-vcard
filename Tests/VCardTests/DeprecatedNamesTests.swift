import VCard
import XCTest

final class DeprecatedNamesTests: XCTestCase {
    @available(*, deprecated, message: "Tests the old names.")
    func testOldNamesAreAliases() {
        XCTAssert(Property.self == VCardProperty.self)
        XCTAssert(Parameter.self == VCardParameter.self)
        XCTAssert(Name.self == VCardName.self)
        XCTAssert(Address.self == VCardAddress.self)
        XCTAssert(Validator.self == VCardValidator.self)
        XCTAssert(ValidationIssue.self == VCardValidationIssue.self)
        XCTAssert(ValueType.self == VCardValueType.self)
    }
}
