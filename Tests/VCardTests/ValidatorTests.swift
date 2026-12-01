import XCTest
@testable import VCard

/// Tests for the RFC 6350 validator: cardinality, the recommended `FN`
/// property, and the shape of date/time values.
final class ValidatorTests: XCTestCase {

    // MARK: - Helpers

    private func prop(_ name: String, _ value: String,
                      params: [Parameter] = []) -> Property {
        Property(group: nil, name: name, parameters: params, value: value)
    }

    private func card(_ props: [Property]) -> VCard {
        VCard(properties: props)
    }

    private func codes(_ issues: [ValidationIssue]) -> [String] {
        issues.map { $0.code }
    }

    // MARK: - Clean card

    func testCleanCardHasNoIssues() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("N", "Doe;Alice;;;"),
            prop("TEL", "tel:+1-555-0100"),
            prop("BDAY", "19850412"),
            prop("REV", "20240101T000000Z"),
            prop("TZ", "-0500"),
        ])
        XCTAssertEqual(Validator.validate(vcard), [])
        XCTAssertEqual(vcard.validate(), [])
    }

    // MARK: - Cardinality

    func testMissingVersionIsAnError() {
        let vcard = card([prop("FN", "Alice")])
        let issues = Validator.validate(vcard)
        XCTAssertTrue(issues.contains { $0.code == "missing-version"
            && $0.severity == .error })
    }

    func testDuplicateVersionIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
        ])
        XCTAssertTrue(Validator.validate(vcard)
            .contains { $0.code == "duplicate-version" })
    }

    func testDuplicateAtMostOnePropertyIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("N", "Doe;Alice;;;"),
            prop("N", "Doe;Bob;;;"),
        ])
        let issues = Validator.validate(vcard)
        XCTAssertTrue(issues.contains { $0.code == "duplicate-property"
            && $0.propertyName == "N" })
    }

    func testMultipleAllowedPropertiesAreFine() {
        // TEL and EMAIL may appear many times.
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("TEL", "tel:+1-555-0100"),
            prop("TEL", "tel:+1-555-0101"),
            prop("EMAIL", "alice@example.com"),
            prop("EMAIL", "alice2@example.com"),
        ])
        XCTAssertEqual(Validator.validate(vcard), [])
    }

    // MARK: - FN

    func testMissingFNIsAWarning() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("N", "Doe;Alice;;;"),
        ])
        let issues = Validator.validate(vcard)
        XCTAssertTrue(issues.contains { $0.code == "missing-fn"
            && $0.severity == .warning })
    }

    // MARK: - Dates

    func testMalformedBDayIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("BDAY", "1985-04-12"),  // extended form, not basic
        ])
        XCTAssertTrue(Validator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "BDAY" })
    }

    func testValidBDayFormsAreFine() {
        for value in ["19850412", "--0203", "19850412T1430", "--0203T143000-0500"] {
            let vcard = card([
                prop("VERSION", "4.0"),
                prop("FN", "Alice"),
                prop("BDAY", value),
            ])
            XCTAssertFalse(Validator.validate(vcard)
                .contains { $0.code == "malformed-date" },
                "expected \(value) to be valid")
        }
    }

    func testMalformedAnniversaryIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("ANNIVERSARY", "not-a-date"),
        ])
        XCTAssertTrue(Validator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "ANNIVERSARY" })
    }

    func testMalformedRevIsAnError() {
        // REV must be a date-time-stamp with a zone.
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("REV", "20240101T000000"),  // missing zone
        ])
        XCTAssertTrue(Validator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "REV" })
    }

    func testValidRevIsFine() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("REV", "20240101T000000Z"),
        ])
        XCTAssertFalse(Validator.validate(vcard)
            .contains { $0.code == "malformed-date" })
    }

    func testMalformedTZIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("TZ", "5:00"),  // missing sign
        ])
        XCTAssertTrue(Validator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "TZ" })
    }

    func testValidTZFormsAreFine() {
        for value in ["-0500", "+0530"] {
            let vcard = card([
                prop("VERSION", "4.0"),
                prop("FN", "Alice"),
                prop("TZ", value),
            ])
            XCTAssertFalse(Validator.validate(vcard)
                .contains { $0.code == "malformed-date" },
                "expected \(value) to be valid")
        }
    }

    // MARK: - Date shape primitives

    func testDateAndOrTimeShapes() {
        XCTAssertTrue(isValidDateAndOrTime("19850412"))
        XCTAssertTrue(isValidDateAndOrTime("--0203"))
        XCTAssertTrue(isValidDateAndOrTime("1430"))
        XCTAssertTrue(isValidDateAndOrTime("19850412T1430"))
        XCTAssertTrue(isValidDateAndOrTime("19850412T143000-0500"))
        XCTAssertFalse(isValidDateAndOrTime(""))
        XCTAssertFalse(isValidDateAndOrTime("1985-04-12"))
        XCTAssertFalse(isValidDateAndOrTime("19851301"))  // month 13
        XCTAssertFalse(isValidDateAndOrTime("19850432"))  // day 32
    }

    func testDateTimeStampShapes() {
        XCTAssertTrue(isValidDateTimeStamp("20240101T000000Z"))
        XCTAssertTrue(isValidDateTimeStamp("20240101T000000+0500"))
        XCTAssertFalse(isValidDateTimeStamp("20240101T000000"))  // no zone
        XCTAssertFalse(isValidDateTimeStamp("20240101"))         // no time
    }

    func testUtcOffsetShapes() {
        XCTAssertTrue(isValidUtcOffset("-0500"))
        XCTAssertTrue(isValidUtcOffset("+0530"))
        XCTAssertFalse(isValidUtcOffset("0500"))   // no sign
        XCTAssertFalse(isValidUtcOffset("+05"))    // needs 4 digits
        XCTAssertFalse(isValidUtcOffset("Z"))      // not an offset
    }
}
