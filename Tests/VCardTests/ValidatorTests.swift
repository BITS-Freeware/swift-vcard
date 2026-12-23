import XCTest
@testable import VCard

/// Tests for the validator: cardinality, the required properties, and the
/// shape of date/time values.
final class ValidatorTests: XCTestCase {

    // MARK: - Helpers

    private func prop(_ name: String, _ value: String,
                      params: [VCardParameter] = []) -> VCardProperty {
        VCardProperty(group: nil, name: name, parameters: params, value: value)
    }

    private func card(_ props: [VCardProperty]) -> VCard {
        VCard(properties: props)
    }

    private func codes(_ issues: [VCardValidationIssue]) -> [String] {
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
        XCTAssertEqual(VCardValidator.validate(vcard), [])
        XCTAssertEqual(vcard.validate(), [])
    }

    // MARK: - Cardinality

    func testMissingVersionIsAnError() {
        let vcard = card([prop("FN", "Alice")])
        let issues = VCardValidator.validate(vcard)
        XCTAssertTrue(issues.contains { $0.code == "missing-version"
            && $0.severity == .error })
    }

    func testDuplicateVersionIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
        ])
        XCTAssertTrue(VCardValidator.validate(vcard)
            .contains { $0.code == "duplicate-version" })
    }

    func testDuplicateAtMostOnePropertyIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("N", "Doe;Alice;;;"),
            prop("N", "Doe;Bob;;;"),
        ])
        let issues = VCardValidator.validate(vcard)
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
        XCTAssertEqual(VCardValidator.validate(vcard), [])
    }

    // MARK: - FN

    func testMissingFNIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("N", "Doe;Alice;;;"),
        ])
        let issues = VCardValidator.validate(vcard)
        XCTAssertTrue(issues.contains { $0.code == "missing-fn"
            && $0.severity == .error })
    }

    // MARK: - Dates

    func testMalformedBDayIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("BDAY", "1985-04-12"),  // extended form, not basic
        ])
        XCTAssertTrue(VCardValidator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "BDAY" })
    }

    func testValidBDayFormsAreFine() {
        for value in ["19850412", "--0203", "19850412T1430", "--0203T143000-0500"] {
            let vcard = card([
                prop("VERSION", "4.0"),
                prop("FN", "Alice"),
                prop("BDAY", value),
            ])
            XCTAssertFalse(VCardValidator.validate(vcard)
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
        XCTAssertTrue(VCardValidator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "ANNIVERSARY" })
    }

    func testMalformedRevIsAnError() {
        // REV must be a timestamp: a whole date and a whole time.
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("REV", "20240101T0000"),  // no seconds
        ])
        XCTAssertTrue(VCardValidator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "REV" })
    }

    func testValidRevIsFine() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("REV", "20240101T000000Z"),
        ])
        XCTAssertFalse(VCardValidator.validate(vcard)
            .contains { $0.code == "malformed-date" })
    }

    func testMalformedTZIsAnError() {
        let vcard = card([
            prop("VERSION", "4.0"),
            prop("FN", "Alice"),
            prop("TZ", "5:00", params: [VCardParameter(name: "VALUE", value: "utc-offset")]),  // missing sign
        ])
        XCTAssertTrue(VCardValidator.validate(vcard)
            .contains { $0.code == "malformed-date" && $0.propertyName == "TZ" })
    }

    func testValidTZFormsAreFine() {
        for value in ["-0500", "+0530"] {
            let vcard = card([
                prop("VERSION", "4.0"),
                prop("FN", "Alice"),
                prop("TZ", value),
            ])
            XCTAssertFalse(VCardValidator.validate(vcard)
                .contains { $0.code == "malformed-date" },
                "expected \(value) to be valid")
        }
    }

    // MARK: - Date shape primitives

    private func isValid(_ value: String, _ type: VCardValueType) throws -> Bool {
        try XCTUnwrap(DateFormat.check(for: type))(value[...])
    }

    /// The examples of RFC 6350 section 4.3, and values just outside them.
    func testShapes() throws {
        let valid: [(VCardValueType, [String])] = [
            (.date, ["19850412", "1985-04", "1985", "--0412", "---12", "--04", "20240229", "--0229"]),
            (.time, ["102200", "1022", "10", "-2200", "--00", "102200Z", "102200-0800", "235960", "10+02", "-22"]),
            (.dateTime, ["19961022T140000", "--1022T1400", "---22T14", "19961022T14Z"]),
            (.dateAndOrTime, ["19961022T140000", "--1022T1400", "---22T14", "19850412", "1985-04", "1985", "--0412",
                              "---12", "T102200", "T1022", "T10", "T-2200", "T--00", "T102200Z", "T102200-0800"]),
            (.timestamp, ["19961022T140000", "19961022T140000Z", "19961022T140000-05", "19961022T140000-0500"]),
            (.utcOffset, ["-0500", "+0530", "+05"]),
        ]
        for (type, values) in valid {
            for value in values { XCTAssertTrue(try isValid(value, type), "\(type.identifier) \(value)") }
        }
        let invalid: [(VCardValueType, [String])] = [
            (.date, ["", "1985-04-12", "19851301", "19850432", "19850229", "19000229", "198504", "--13", "---32", "----",
                     "1985-4", "१९८५", "+985", "T10"]),
            (.time, ["", "2400", "1060", "101", "10220", "--2200", "---00", "10:22", "T10", "102200+5", "102200z", "-"]),
            (.dateTime, ["19961022", "1996-10T14", "19961022T", "19961022T-2200", "T10"]),
            (.dateAndOrTime, ["", "T", "1430Z", "1985-04-12", "19850412T", "19850412 10"]),
            (.timestamp, ["20240101", "20240101T0000", "--0101T000000Z", "20240101T000000 Z"]),
            (.utcOffset, ["0500", "Z", "+5", "+05:00", "+2400", "+0560", ""]),
        ]
        for (type, values) in invalid {
            for value in values { XCTAssertFalse(try isValid(value, type), "\(type.identifier) \(value)") }
        }
    }
}
