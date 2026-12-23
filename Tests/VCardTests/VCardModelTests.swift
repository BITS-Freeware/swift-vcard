import XCTest
@testable import VCard

/// Round-trip tests using the RFC 6350 examples.
///
/// Round-trip means: parse, then serialize, then parse again, and the two
/// parsed property sequences are identical (names, parameters, values,
/// order). Byte-identity is not required because the serializer escapes
/// `;` and `,` in values, which some RFC examples do not.
final class VCardRoundTripTests: XCTestCase {

    private func roundTrip(_ text: String) throws {
        let first = try VCard(text: text)
        let serialized = first.serialize()
        let second = try VCard(text: serialized)
        XCTAssertEqual(first.properties, second.properties,
                       "round-trip changed the property sequence:\n\(serialized)")
    }

    // RFC 6350 section 7.2.5 (global context simplification).
    func testRoundTrip725() throws {
        let text = """
        BEGIN:VCARD
        VERSION:4.0
        UID:urn:uuid:4fbe8971-0bc3-424c-9c26-36c3e1eff6b1
        FN:J. Doe
        N:Doe;J.;;;
        EMAIL;PID=1.1:jdoe@example.com
        EMAIL;PID=2.1:boss@example.com
        EMAIL;PID=3.1:ceo@example.com
        TEL;PID=1.1;VALUE=uri:tel:+1-555-555-5555
        TEL;PID=2.1;VALUE=uri:tel:+1-666-666-6666
        CLIENTPIDMAP:1;urn:uuid:53e374d9-337e-4727-8803-a1e9c14e0556
        END:VCARD
        """
        try roundTrip(text)
    }

    // RFC 6350 section 8 (author's vCard): structured N and ADR, quoted
    // TYPE parameter, folded ADR and KEY lines, empty KEY value.
    func testRoundTripAuthorsVCard() throws {
        let text = """
        BEGIN:VCARD
        VERSION:4.0
        FN:Simon Perreault
        N:Perreault;Simon;;;ing. jr,M.Sc.
        BDAY:--0203
        ANNIVERSARY:20090808T1430-0500
        GENDER:M
        LANG;PREF=1:fr
        LANG;PREF=2:en
        ORG;TYPE=work:Viagenie
        ADR;TYPE=work:;Suite D2-630;2875 Laurier;
         Quebec;QC;G1V 2M2;Canada
        TEL;VALUE=uri;TYPE="work,voice";PREF=1:tel:+1-418-656-9254;ext=102
        TEL;VALUE=uri;TYPE="work,cell,voice,video,text":tel:+1-418-262-6501
        EMAIL;TYPE=work:simon.perreault@viagenie.ca
        GEO;TYPE=work:geo:46.772673,-71.282945
        KEY;TYPE=work;VALUE=uri:
         http://www.viagenie.ca/simon.perreault/simon.asc
        TZ:-0500
        URL;TYPE=home:http://nomis80.org
        END:VCARD
        """
        try roundTrip(text)
    }

    // BEGIN/END are not stored; VERSION is re-emitted immediately after BEGIN.
    func testBeginEndNotStored() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:A\r\nEND:VCARD\r\n")
        let names = card.properties.map { $0.name }
        XCTAssertFalse(names.contains("BEGIN"))
        XCTAssertFalse(names.contains("END"))
        XCTAssertTrue(names.contains("VERSION"))
        let out = card.serialize()
        XCTAssertTrue(out.hasPrefix("BEGIN:VCARD\r\nVERSION:4.0\r\n"))
        XCTAssertTrue(out.hasSuffix("END:VCARD\r\n"))
    }

    // A missing or unknown VERSION defaults to 4.0.
    func testVersionDefault() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nFN:A\r\nEND:VCARD\r\n")
        XCTAssertEqual(card.version, .v4_0)
        let out = card.serialize()
        XCTAssertTrue(out.contains("VERSION:4.0"))
    }

    // Unknown X- properties are kept exactly as written.
    func testXPropertyKept() throws {
        let text = "BEGIN:VCARD\r\nVERSION:4.0\r\nX-CUSTOM;TYPE=note:hello\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let custom = card.properties.first { $0.name == "X-CUSTOM" }
        XCTAssertEqual(custom?.value, "hello")
        XCTAssertEqual(custom?.types, ["note"])
        try roundTrip(text)
    }
}

/// Structured N and ADR value tests.
final class StructuredValueTests: XCTestCase {

    func testNameParse() {
        let name = VCardName(value: "Doe;J.;;;")
        XCTAssertEqual(name?.family, "Doe")
        XCTAssertEqual(name?.given, "J.")
        XCTAssertEqual(name?.additional, [])
        XCTAssertEqual(name?.honorific, [])
        XCTAssertEqual(name?.suffix, [])
        XCTAssertEqual(name?.value, "Doe;J.;;;")
    }

    func testNameWithLists() {
        let name = VCardName(value: "Perreault;Simon;;;ing. jr,M.Sc.")
        XCTAssertEqual(name?.suffix, ["ing. jr", "M.Sc."])
        XCTAssertEqual(name?.value, "Perreault;Simon;;;ing. jr,M.Sc.")
    }

    func testNameWithAnotherNumberOfComponents() {
        // 2.1 and 3.0 cards leave out the ones at the end; RFC 9554 adds two.
        XCTAssertEqual(VCardName(value: "Doe;Jane"), VCardName(family: "Doe", given: "Jane"))
        XCTAssertEqual(VCardName(value: ""), VCardName(family: "", given: ""))
        XCTAssertEqual(VCardName(value: "a;b;c;d;e;f;g"),
                       VCardName(family: "a", given: "b", additional: ["c"], honorific: ["d"], suffix: ["e"]))
    }

    func testAddressParse() {
        let address = VCardAddress(value: ";Suite D2-630;2875 Laurier;Quebec;QC;G1V 2M2;Canada")
        XCTAssertEqual(address?.pobox, "")
        XCTAssertEqual(address?.extended, "Suite D2-630")
        XCTAssertEqual(address?.street, "2875 Laurier")
        XCTAssertEqual(address?.locality, "Quebec")
        XCTAssertEqual(address?.region, "QC")
        XCTAssertEqual(address?.postalCode, "G1V 2M2")
        XCTAssertEqual(address?.country, "Canada")
        XCTAssertEqual(address?.value, ";Suite D2-630;2875 Laurier;Quebec;QC;G1V 2M2;Canada")
    }

    func testAddressWithAnotherNumberOfComponents() {
        XCTAssertEqual(VCardAddress(value: ";;1 Main St")?.street, "1 Main St")
        XCTAssertEqual(VCardAddress(value: ";;1 Main St")?.country, "")
        XCTAssertEqual(VCardAddress(value: ";;a;b;c;d;e;f;g")?.country, "e")
    }

    // Property accessors return nil for other properties.
    func testPropertyAccessors() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nN:Doe;J.;;;\r\nADR;TYPE=work:;Suite;Street;City;ST;123;US\r\nFN:x\r\nEND:VCARD\r\n")
        let n = card.properties.first { $0.name == "N" }
        XCTAssertEqual(n?.structuredName?.family, "Doe")
        let adr = card.properties.first { $0.name == "ADR" }
        XCTAssertEqual(adr?.structuredAddress?.country, "US")
        let fn = card.properties.first { $0.name == "FN" }
        XCTAssertNil(fn?.structuredName)
        XCTAssertNil(fn?.structuredAddress)
    }
}
