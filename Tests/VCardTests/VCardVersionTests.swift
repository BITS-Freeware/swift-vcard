import XCTest
@testable import VCard

/// M3: reading 3.0 and 2.1, and writing 3.0.
///
/// Round-trip means: parse, serialize (in the card's own version), parse
/// again, and the two property sequences are identical.
final class VCardVersionTests: XCTestCase {

    private func roundTrip(_ text: String) throws {
        let first = try VCard(text: text)
        let serialized = try first.serialize()
        let second = try VCard(text: serialized)
        XCTAssertEqual(first.properties, second.properties,
                       "round-trip changed the property sequence:\\n\\(serialized)")
    }

    // MARK: - RFC 2426 (3.0) examples

    // RFC 2426 section 7, author Frank Dawson's vCard.
    func testRFC2426FrankDawson() throws {
        let text = """
        BEGIN:VCARD
        VERSION:3.0
        FN:Frank Dawson
        ORG:Lotus Development Corporation
        ADR;TYPE=WORK,POSTAL,PARCEL:;;6544 Battleford Drive
         ;Raleigh;NC;27613-3502;U.S.A.
        TEL;TYPE=VOICE,MSG,WORK:+1-919-676-9515
        TEL;TYPE=FAX,WORK:+1-919-676-9564
        EMAIL;TYPE=INTERNET,PREF:Frank_Dawson@Lotus.com
        EMAIL;TYPE=INTERNET:fdawson@earthlink.net
        URL:http://home.earthlink.net/~fdawson
        END:VCARD
        """
        let card = try VCard(text: text)
        XCTAssertEqual(card.version, .v3_0)
        // TYPE=PREF is read as a type label.
        let email = card.properties.first { $0.name == "EMAIL" && $0.hasType("INTERNET") && $0.hasType("PREF") }
        XCTAssertEqual(email?.value, "Frank_Dawson@Lotus.com")
        try roundTrip(text)
    }

    // RFC 2426 section 7, author Tim Howes's vCard.
    func testRFC2426TimHowes() throws {
        let text = """
        BEGIN:VCARD
        VERSION:3.0
        FN:Tim Howes
        ORG:Netscape Communications Corp.
        ADR;TYPE=WORK:;;501 E. Middlefield Rd.;Mountain View;
         CA; 94043;U.S.A.
        TEL;TYPE=VOICE,MSG,WORK:+1-415-937-3419
        TEL;TYPE=FAX,WORK:+1-415-528-4164
        EMAIL;TYPE=INTERNET:howes@netscape.com
        END:VCARD
        """
        let card = try VCard(text: text)
        XCTAssertEqual(card.version, .v3_0)
        try roundTrip(text)
    }

    // RFC 2426 section 2.4.2: AGENT value is a nested vCard with backslash
    // escapes for \n, , and ;.
    func testRFC2426AgentNested() throws {
        let text = """
        BEGIN:VCARD
        VERSION:3.0
        FN:Joe Friday
        AGENT:BEGIN:VCARD\\nFN:Joe Friday\\nTEL:+1-919-555-7878\\n
         TITLE:Area Administrator\\, Assistant\\n EMAIL\\;TYPE=INTERN\\n
         ET:jfriday@host.com\\nEND:VCARD\\n
        END:VCARD
        """
        let card = try VCard(text: text)
        let agent = card.properties.first { $0.name == "AGENT" }
        // The unescaped value contains real newlines, commas and semicolons.
        XCTAssertEqual(agent?.value,
            "BEGIN:VCARD\nFN:Joe Friday\nTEL:+1-919-555-7878\n" +
            "TITLE:Area Administrator, Assistant\n EMAIL;TYPE=INTERN\n" +
            "ET:jfriday@host.com\nEND:VCARD\n")
        try roundTrip(text)
    }

    // MARK: - 2.1 corpus

    // A 2.1 card with groups, unquoted parameters and a QP-encoded value.
    func testV21Basic() throws {
        let text = """
        BEGIN:VCARD
        VERSION:2.1
        N:Smith;Alice
        FN:Alice Smith
        item1.TEL;TYPE=WORK:+1-555-1234
        item2.EMAIL;TYPE=INTERNET:alice@example.com
        END:VCARD
        """
        let card = try VCard(text: text)
        XCTAssertEqual(card.version, .v2_1)
        let tel = card.properties.first { $0.name == "TEL" }
        XCTAssertEqual(tel?.group, "item1")
        XCTAssertEqual(tel?.value, "+1-555-1234")
        let email = card.properties.first { $0.name == "EMAIL" }
        XCTAssertEqual(email?.group, "item2")
        try roundTrip(text)
    }

    // 2.1 quoted-printable: a non-ASCII value with CHARSET=ISO-8859-1.
    // é is 0xE9 in ISO-8859-1, encoded as =E9. CHARSET is per-property.
    func testV21QuotedPrintable() throws {
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nFN:Jean-Pierre\r\nNOTE;ENCODING=QUOTED-PRINTABLE;CHARSET=ISO-8859-1:caf=E9\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let note = card.properties.first { $0.name == "NOTE" }
        XCTAssertEqual(note?.value, "café")
        try roundTrip(text)
    }

    // 2.1 quoted-printable soft break: a line ending in "=" continues on the
    // next line without a leading space.
    func testV21SoftBreak() throws {
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nFN:Alice Smith\r\nNOTE;ENCODING=QUOTED-PRINTABLE:hello worl=\r\nd\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let note = card.properties.first { $0.name == "NOTE" }
        XCTAssertEqual(note?.value, "hello world")
        try roundTrip(text)
    }

    // MARK: - Cross-version writing

    /// The non-VERSION properties, in order.
    private func body(_ card: VCard) -> [Property] {
        card.properties.filter { $0.name != "VERSION" }
    }

    /// Asserts two cards have the same property names and values in order.
    private func assertSameBody(_ a: VCard, _ b: VCard) throws {
        let ba = body(a), bb = body(b)
        XCTAssertEqual(ba.count, bb.count)
        for (x, y) in zip(ba, bb) {
            XCTAssertEqual(x.name, y.name)
            XCTAssertEqual(x.value, y.value)
        }
    }

    // Writing a 4.0 card as 3.0 converts PREF to a TYPE=PREF label.
    func testWrite30From40() throws {
        let text = "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:Alice\r\nEMAIL;TYPE=work;PREF=1:alice@example.com\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let out = try card.serialize(version: .v3_0)
        XCTAssertTrue(out.contains("VERSION:3.0"))
        // The PREF parameter became a TYPE label.
        XCTAssertTrue(out.contains("EMAIL;TYPE=work,PREF:alice@example.com"),
                      "got: \(out)")
        // Re-parsing the 3.0 output keeps the same properties and value,
        // with the preference now carried as a TYPE=PREF label.
        let reparsed = try VCard(text: out)
        try assertSameBody(card, reparsed)
        let email = reparsed.properties.first { $0.name == "EMAIL" }
        XCTAssertTrue(email?.hasType("PREF") ?? false)
        XCTAssertTrue(email?.hasType("work") ?? false)
    }

    // Writing a 3.0 card as 4.0 converts a TYPE=PREF label to a PREF=1 param.
    func testWrite40From30() throws {
        let text = "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Alice\r\nEMAIL;TYPE=INTERNET,PREF:alice@example.com\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let out = try card.serialize(version: .v4_0)
        XCTAssertTrue(out.contains("VERSION:4.0"))
        XCTAssertTrue(out.contains("EMAIL;TYPE=INTERNET;PREF=1:alice@example.com"),
                      "got: \(out)")
        // Re-parsing the 4.0 output keeps the same properties and value,
        // with the preference now carried as a PREF parameter.
        let reparsed = try VCard(text: out)
        try assertSameBody(card, reparsed)
        let email = reparsed.properties.first { $0.name == "EMAIL" }
        XCTAssertTrue(email?.hasParameter("PREF") ?? false)
        XCTAssertTrue(email?.hasType("INTERNET") ?? false)
        XCTAssertFalse(email?.hasType("PREF") ?? false)
    }

    // Writing 3.0 as 3.0 is unchanged (no conversion needed).
    func testWrite30From30() throws {
        let text = "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Alice\r\nEMAIL;TYPE=INTERNET,PREF:alice@example.com\r\nEND:VCARD\r\n"
        let card = try VCard(text: text)
        let out = try card.serialize(version: .v3_0)
        XCTAssertTrue(out.contains("EMAIL;TYPE=INTERNET,PREF:alice@example.com"),
                      "got: \(out)")
    }
}
