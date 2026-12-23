import XCTest
@testable import VCard

/// Round trips of structured values (N, ADR, ORG, GENDER, text lists) through
/// the serializer, jCard and xCard. Structural separators must survive and
/// escaped separators must stay inside their component.
final class StructuredRoundTripTests: XCTestCase {
    private func card(_ lines: String, version: String = "4.0") throws -> VCard {
        try VCard(text: "BEGIN:VCARD\r\nVERSION:\(version)\r\n\(lines)\r\nEND:VCARD\r\n")
    }

    private func serializedLine(_ vcard: VCard, _ prefix: String, version: VCardVersion = .v4_0) -> String? {
        vcard.serialize(version: version)
            .components(separatedBy: "\r\n")
            .first { $0.hasPrefix(prefix) }
    }

    func testNIsWrittenBackWithStructuralSeparators() throws {
        let vcard = try card("N:Smith;John;;;")
        XCTAssertEqual(serializedLine(vcard, "N:"), "N:Smith;John;;;")
    }

    func testAdrIsWrittenBackWithStructuralSeparators() throws {
        let vcard = try card("ADR;TYPE=HOME:;;1 Main St;City;ST;12345;US", version: "3.0")
        XCTAssertEqual(serializedLine(vcard, "ADR", version: .v3_0),
                       "ADR;TYPE=HOME:;;1 Main St;City;ST;12345;US")
    }

    func testEscapedSemicolonStaysInsideNameComponent() throws {
        let vcard = try card(#"N:Smith\;Jones;John;;;"#)
        let name = try XCTUnwrap(vcard.properties.first { $0.name == "N" }?.structuredName)
        XCTAssertEqual(name.family, "Smith;Jones")
        XCTAssertEqual(name.given, "John")
        XCTAssertEqual(name.additional, [])
        XCTAssertEqual(name.suffix, [])
        XCTAssertEqual(serializedLine(vcard, "N:"), #"N:Smith\;Jones;John;;;"#)
    }

    func testEscapedCommaStaysInsideListComponent() throws {
        let vcard = try card(#"N:Doe;J;Ann\,Marie,Lee;;"#)
        let name = try XCTUnwrap(vcard.properties.first { $0.name == "N" }?.structuredName)
        XCTAssertEqual(name.additional, ["Ann,Marie", "Lee"])
        XCTAssertEqual(serializedLine(vcard, "N:"), #"N:Doe;J;Ann\,Marie,Lee;;"#)
    }

    func testEscapedSemicolonInAddressKeepsLaterFieldsInPlace() throws {
        let vcard = try card(#"ADR:;;1 Main\; Suite 2;City;ST;12345;US"#)
        let address = try XCTUnwrap(vcard.properties.first { $0.name == "ADR" }?.structuredAddress)
        XCTAssertEqual(address.street, "1 Main; Suite 2")
        XCTAssertEqual(address.postalCode, "12345")
        XCTAssertEqual(address.country, "US")
    }

    func testNameModelEscapesEachComponent() {
        let name = VCardName(family: "A;B", given: "C,D", additional: ["E,F", "G"])
        XCTAssertEqual(name.value, #"A\;B;C\,D;E\,F,G;;"#)
        XCTAssertEqual(VCardName(value: name.value), name)
    }

    func testAddressModelRoundTrip() {
        let address = VCardAddress(pobox: "", extended: "a;b", street: #"1\2"#, locality: "x,y",
                              region: "R", postalCode: "P", country: "line1\nline2")
        XCTAssertEqual(VCardAddress(value: address.value), address)
    }

    func testOrgRoundTripAndComponents() throws {
        let vcard = try card(#"ORG:Acme\; Inc;Sales\, West;Team"#)
        XCTAssertEqual(serializedLine(vcard, "ORG:"), #"ORG:Acme\; Inc;Sales\, West;Team"#)
        let jcard = vcard.serializeJCard()
        XCTAssertTrue(jcard.contains(#"["Acme; Inc","Sales, West","Team"]"#), jcard)
        XCTAssertEqual(try VCard.parseJCard(jcard).serialize(), vcard.serialize())
        let xcard = vcard.serializeXCard()
        XCTAssertEqual(try VCard.parseXCard(xcard).serialize(), vcard.serialize())
    }

    func testGenderRoundTrip() throws {
        let vcard = try card(#"GENDER:O;non\; binary"#)
        XCTAssertEqual(serializedLine(vcard, "GENDER:"), #"GENDER:O;non\; binary"#)
        XCTAssertEqual(try VCard.parseJCard(vcard.serializeJCard()).serialize(), vcard.serialize())
        XCTAssertEqual(try VCard.parseXCard(vcard.serializeXCard()).serialize(), vcard.serialize())
    }

    func testCategoriesAndNicknameKeepEscapedCommas() throws {
        let vcard = try card(#"CATEGORIES:a\,b,c"# + "\r\n" + #"NICKNAME:Bob,Bobby\, Jr"#)
        XCTAssertEqual(serializedLine(vcard, "CATEGORIES:"), #"CATEGORIES:a\,b,c"#)
        XCTAssertEqual(serializedLine(vcard, "NICKNAME:"), #"NICKNAME:Bob,Bobby\, Jr"#)
        XCTAssertEqual(try VCard.parseJCard(vcard.serializeJCard()).serialize(), vcard.serialize())
        XCTAssertEqual(try VCard.parseXCard(vcard.serializeXCard()).serialize(), vcard.serialize())
    }

    func testJCardExportUsesComponentsForEscapedName() throws {
        let vcard = try card(#"N:Smith\;Jones;John;;;"#)
        let jcard = vcard.serializeJCard()
        XCTAssertTrue(jcard.contains(#"["Smith;Jones","John","","",""]"#), jcard)
        XCTAssertEqual(try VCard.parseJCard(jcard).serialize(), vcard.serialize())
    }

    func testXCardExportUsesComponentsForEscapedAddress() throws {
        let vcard = try card(#"ADR:;;1 Main\; Suite 2;City;ST;12345;US"#)
        let xcard = vcard.serializeXCard()
        XCTAssertTrue(xcard.contains("<street>1 Main; Suite 2</street>"), xcard)
        XCTAssertEqual(try VCard.parseXCard(xcard).serialize(), vcard.serialize())
    }

    func testPlainTextValuesStillEscapedAndUnescaped() throws {
        let vcard = try card(#"NOTE:a\, b\; c\nd"#)
        XCTAssertEqual(vcard.properties.first { $0.name == "NOTE" }?.value, "a, b; c\nd")
        XCTAssertEqual(serializedLine(vcard, "NOTE:"), #"NOTE:a\, b\; c\nd"#)
    }

    func testGeo30IsNotEscaped() throws {
        let vcard = try card("GEO:37.386;-122.083", version: "3.0")
        XCTAssertEqual(serializedLine(vcard, "GEO:", version: .v3_0), "GEO:37.386;-122.083")
    }

    func testStructuredValueConvertsBetweenVersions() throws {
        let vcard = try card(#"N:Smith\;Jones;John;;;"# + "\r\n" + #"ADR:;;1 Main\, 2;C;S;1;US"#, version: "3.0")
        let out = vcard.serialize(version: .v4_0)
        XCTAssertTrue(out.contains(#"N:Smith\;Jones;John;;;"#), out)
        XCTAssertTrue(out.contains(#"ADR:;;1 Main\, 2;C;S;1;US"#), out)
    }
}
