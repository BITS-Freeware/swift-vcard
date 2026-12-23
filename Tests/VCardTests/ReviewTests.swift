import XCTest
@testable import VCard

/// Tests for the problems that a review of the whole library found.
final class ReviewTests: XCTestCase {
    private func card(_ lines: String, version: String = "4.0") throws -> VCard {
        try VCard(text: "BEGIN:VCARD\r\nVERSION:\(version)\r\n\(lines)\r\nEND:VCARD\r\n")
    }

    // MARK: Values

    /// The commas and semicolons of an unknown property may be separators.
    func testUnknownPropertiesStayAsWritten() throws {
        for line in [#"X-ADDRESS:a\,b,c;d\;e\nf"#, "X-DATES;VALUE=date:19960415,19960416", "URL:http://example.com/a,b;c"] {
            XCTAssertTrue(try card(line).serialize().contains("\r\n\(line)\r\n"), line)
        }
        let property = try XCTUnwrap(card(#"X-ADDRESS:a\,b,c;d\;e\nf"#).properties.last)
        XCTAssertEqual(property.value, #"a\,b,c;d\;e\nf"#)
        XCTAssertEqual(property.text, "a,b,c;d;e\nf")
        XCTAssertEqual(property.components, ["a,b,c", "d;e\nf"])
    }

    func testTextAndComponents() throws {
        let card = try card("NOTE:a\\, b\r\nORG:A\\;B;C\r\nNICKNAME:x,y\\,z\r\nURL:http://example.com/\\,a")
        let properties = card.properties.dropFirst()
        XCTAssertEqual(properties.map(\.text), ["a, b", "A;B;C", "x,y,z", "http://example.com/,a"])
        XCTAssertEqual(properties.map(\.components), [["a, b"], ["A;B", "C"], ["x", "y,z"], ["http://example.com/,a"]])
        // Some writers escape a URI, which has no escapes.
        XCTAssertEqual(properties.last?.value, "http://example.com/,a")
    }

    func testNamesAreUppercase() {
        let property = VCardProperty(group: "a", name: "tel", parameters: [VCardParameter(name: "type", value: "home")], value: "5")
        XCTAssertEqual(property.name, "TEL")
        XCTAssertEqual(property.types, ["home"])
        XCTAssertTrue(property.hasType("HOME"))
        XCTAssertEqual(property.parameterValue("Type"), "home")
    }

    // MARK: Parameters

    /// RFC 6350 has quotes around each item of a list, or around all of it.
    func testQuotedParameterLists() throws {
        for (text, value) in [(#""Harten","Rene""#, "Harten,Rene"), (#""Harten,Rene""#, "Harten,Rene"), (#"a,"b:c""#, "a,b:c")] {
            let card = try card("N;SORT-AS=\(text):a;b;;;")
            XCTAssertEqual(card.properties.last?.parameterValue("SORT-AS"), value)
            XCTAssertEqual(try VCard(text: card.serialize()), card)
        }
    }

    /// Section 6.3.1 has an example with this label.
    func testLabelWithLineBreaks() throws {
        let card = try card(#"ADR;LABEL="Mr. John Q. Public, Esq.\nMail Drop: TNE QB\nU.S.A.":;;;;;;"#)
        XCTAssertEqual(card.properties.last?.parameterValue("LABEL"), "Mr. John Q. Public, Esq.\nMail Drop: TNE QB\nU.S.A.")
        XCTAssertEqual(try VCard(text: card.serialize()), card)
    }

    func testLoneCRInAParameterIsALineBreak() {
        XCTAssertEqual(ParameterEscaping.encode("a\rb\r\nc\nd"), "a^nb^nc^nd")
    }

    // MARK: Lines

    /// Names, groups, and parameter names from a caller can't add a line.
    func testNamesCannotAddLines() throws {
        let card = VCard(properties: [
            VCardProperty(group: "g\r\nX:1", name: "FN:\r\nEMAIL", parameters: [VCardParameter(name: "P\r\nTEL:5", value: "v")], value: "a"),
            VCardProperty(group: nil, name: " FN", parameters: [VCardParameter(name: "A;B=C", value: nil)], value: "\u{0}b\u{7F}"),
        ])
        for version in [VCardVersion.v2_1, .v3_0, .v4_0] {
            let text = card.serialize(version: version)
            XCTAssertEqual(text.components(separatedBy: "\r\n").count, 6, text)
            XCTAssertEqual(try VCard(text: text).properties.map(\.name), ["VERSION", "FN---EMAIL", "-FN"])
            XCTAssertThrowsError(try card.serializeStrict(version: version))
        }
        XCTAssertTrue(card.serialize().contains("\r\n-FN;A-B-C:b\r\n"))
    }

    func testStrictThrowsOnControlCharacters() {
        for property in [
            VCardProperty(group: nil, name: "NOTE", parameters: [], value: "a\u{1}"),
            VCardProperty(group: nil, name: "NOTE", parameters: [VCardParameter(name: "A", value: "a\u{7F}")], value: "a"),
        ] {
            XCTAssertThrowsError(try VCard(properties: [property]).serializeStrict())
        }
        let fine = VCard(properties: [VCardProperty(group: nil, name: "NOTE", parameters: [], value: "a\t\r\nb")])
        XCTAssertNoThrow(try fine.serializeStrict())
    }

    func testByteOrderMark() throws {
        let card = try VCard(text: "\u{FEFF}BEGIN:VCARD\r\nVERSION:3.0\r\nFN:A\r\nEND:VCARD\r\n")
        XCTAssertEqual(card.version, .v3_0)
        XCTAssertEqual(card.properties.map(\.name), ["VERSION", "FN"])
    }

    func testVersionLineForms() throws {
        for line in ["version:3.0", "VERSION: 3.0 ", "a.VERSION:3.0", "VERSION;VALUE=text:3.0"] {
            let card = try VCard(text: "BEGIN:VCARD\nFN:a\n\(line)\nEND:VCARD\n")
            XCTAssertEqual(card.version, .v3_0, line)
        }
        // A 2.1 card is read with the rules of 2.1.
        XCTAssertEqual(try VCard(text: "BEGIN:VCARD\nversion:2.1\nFN:a\\, b\nEND:VCARD\n").properties.last?.value, "a\\, b")
    }

    // MARK: Cards in cards

    /// The properties of a 2.1 AGENT card are not those of its parent.
    func testAgentCard() throws {
        let text = """
        BEGIN:VCARD
        VERSION:2.1
        FN:Boss
        AGENT:
        BEGIN:VCARD
        VERSION:3.0
        FN:Helper
        END:VCARD
        TEL:5
        END:VCARD
        """
        let card = try VCard(text: text)
        XCTAssertEqual(card.version, .v2_1)
        XCTAssertEqual(card.properties.map(\.name), ["VERSION", "FN", "AGENT", "TEL"])
        XCTAssertEqual(card.properties[2].value, "BEGIN:VCARD\nVERSION:3.0\nFN:Helper\nEND:VCARD")
        XCTAssertEqual(try VCard(text: card.serialize()).properties[2].value, card.properties[2].value)
        XCTAssertEqual(try VCard(text: card.serialize(version: .v3_0)).properties[2].value, card.properties[2].value)
    }

    /// A card without its last line doesn't take the next one with it.
    func testMissingEnd() throws {
        let cards = try VCard.parseAll(text: "BEGIN:VCARD\nFN:A\nBEGIN:VCARD\nFN:B\nEND:VCARD\nBEGIN:VCARD\nFN:C\n")
        XCTAssertEqual(cards.map { $0.properties.map(\.value) }, [["A"], ["B"], ["C"]])
    }

    // MARK: 2.1

    func testCharsets() throws {
        for (charset, encoded, value) in [
            ("windows-1251", "=CF=F0=E8=E2=E5=F2", "Привет"), ("ISO-8859-2", "=A3=F3d=BC", "Łódź"),
            ("Windows-1252", "=80", "€"), ("Shift_JIS", "=93=FA=96{", "日本"), ("x-other", "=C3=A9", "é"), ("US-ASCII", "=C3=A9", "é"),
        ] {
            let card = try card("NOTE;ENCODING=QUOTED-PRINTABLE;CHARSET=\(charset):\(encoded)", version: "2.1")
            XCTAssertEqual(card.properties.last?.value, value, charset)
            XCTAssertEqual(try VCard(text: card.serialize()).properties.last?.value, value, charset)
        }
        // A charset that isn't known can't be what the bytes are written in.
        let line = ContentLine(group: nil, name: "NOTE", parameters: [VCardParameter(name: "CHARSET", value: "x-other")], value: "é")
        XCTAssertEqual(ContentLineSerializer().serialize([line], version: .v2_1),
                       "NOTE;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=C3=A9\r\n")
    }

    /// In 2.1 a comma is a comma, and only a semicolon has an escape.
    func testV21Components() throws {
        let card = try card("ORG:Acme, Inc.;R&D\\; Labs\r\nN:Doe;Jane", version: "2.1")
        XCTAssertEqual(card.properties[1].components, ["Acme, Inc.", "R&D; Labs"])
        XCTAssertEqual(card.properties[2].structuredName, VCardName(family: "Doe", given: "Jane"))
        XCTAssertTrue(card.serialize().contains("\r\nORG:Acme, Inc.;R&D\\; Labs\r\n"))
    }

    /// 2.1 readers differ on whether a fold in a text adds a space.
    func testLongV21TextHasNoFolds() throws {
        let value = String(repeating: "word ", count: 40) + "end"
        let text = VCard(properties: [VCardProperty(group: nil, name: "NOTE", parameters: [], value: value)]).serialize(version: .v2_1)
        XCTAssertFalse(text.contains("\r\n "), text)
        XCTAssertTrue(text.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
        XCTAssertEqual(try VCard(text: text).properties.last?.value, value)
    }

    func testBase64WithExtraSpaces() throws {
        let card = try card("PHOTO;BASE64;JPEG:\r\n   QUJD\r\n   REVG\r\n \r\nTEL:5", version: "2.1")
        XCTAssertEqual(card.properties[1].value, "QUJDREVG")
    }

    // MARK: Validation

    private func codes(_ lines: String, version: String = "4.0") throws -> [String] {
        try card(lines, version: version).validate().map { "\($0.code) \($0.propertyName ?? "")" }
    }

    func testPropertiesThatMayRepeat() throws {
        let names = ["FN", "ORG", "PHOTO", "SOUND", "LOGO", "NOTE", "LANG", "TITLE", "ROLE", "TZ", "ADR", "NICKNAME"]
        XCTAssertEqual(try codes(names.map { "\($0):a\r\n\($0):b" }.joined(separator: "\r\n")), [])
        XCTAssertEqual(try codes("FN:a\r\nN:a;;;;\r\nN;ALTID=1:b;;;;\r\nN;ALTID=1:c;;;;\r\nKIND:org\r\nKIND:org"),
                       ["duplicate-property KIND", "duplicate-property N"])
        // Section 5.4: the same name in two scripts.
        XCTAssertEqual(try codes("FN:a\r\nN;ALTID=1;LANGUAGE=jp:b;;;;\r\nN;ALTID=1;LANGUAGE=en:c;;;;"), [])
    }

    func testRequiredProperties() throws {
        XCTAssertEqual(try codes("TEL:5"), ["missing-fn FN"])
        XCTAssertEqual(try codes("TEL:5", version: "3.0"), ["missing-fn FN", "missing-n N"])
        XCTAssertEqual(try codes("TEL:5", version: "2.1"), ["missing-n N"])
    }

    func testValuesOfEachVersion() throws {
        XCTAssertEqual(try codes("FN:a\r\nBDAY;VALUE=text:circa 1800\r\nTZ:Raleigh/North America\r\nREV:19951031T222710"), [])
        XCTAssertEqual(try codes("FN:a\r\nN:a\r\nBDAY:1996-04-15\r\nREV:1995-10-31\r\nTZ:-05:00", version: "3.0"), [])
        XCTAssertEqual(try codes("FN:a\r\nN:a\r\nBDAY:1996-13-15\r\nTZ:EST", version: "3.0"),
                       ["malformed-date BDAY", "malformed-date TZ"])
        XCTAssertEqual(try codes("FN;PREF=0:a\r\nTEL;PREF=100:5\r\nGENDER:X\r\nMEMBER:mailto:a@example.com"),
                       ["malformed-pref FN", "malformed-gender GENDER", "member-without-group MEMBER"])
        XCTAssertEqual(try codes("FN:a\r\nKIND:group\r\nMEMBER:mailto:a@example.com\r\nGENDER:;text"), [])
        XCTAssertEqual(try codes("FN:a\r\nX-A;VALUE=date:19960415,19961315"), ["malformed-date X-A"])
    }

    // MARK: Speed

    /// Each of these took time that grows with the square of its size.
    func testLargeValuesAreFast() throws {
        let start = Date()
        let percent = String(repeating: "=é", count: 100_000)
        let note = VCard(properties: [VCardProperty(group: nil, name: "NOTE", parameters: [], value: percent)])
        XCTAssertEqual(try VCard(text: note.serialize(version: .v2_1)).properties.last?.value, percent)
        let ampersands = "<vcards><vcard><note><text>" + String(repeating: "&amp;", count: 200_000) + "</text></note></vcard></vcards>"
        XCTAssertEqual(try VCard.parseXCard(ampersands).properties.last?.value.utf8.count, 200_000)
        XCTAssertThrowsError(try VCard.parseXCard("<vcards>" + String(repeating: "&", count: 500_000)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }
}
