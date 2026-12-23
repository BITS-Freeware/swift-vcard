import XCTest
@testable import VCard

/// Regression tests for crashes, silent corruption and resource problems
/// reachable from untrusted input.
final class HostileInputTests: XCTestCase {
    // MARK: xCard

    func testTruncatedXCardThrowsInsteadOfTrapping() {
        for xml in ["<vCard", "<vCard a", "<vCard a=", "<vCard a=\"1\"", "<", "<vCard/", "<vCard><N"] {
            XCTAssertThrowsError(try VCard.parseXCard(xml), xml)
        }
    }

    func testDeeplyNestedXCardThrows() {
        let depth = 300
        let xml = "<vcards>" + String(repeating: "<a>", count: depth)
            + String(repeating: "</a>", count: depth) + "</vCard>"
        XCTAssertThrowsError(try VCard.parseXCard(xml))
    }

    func testHugeXCardNestingIsRejectedQuickly() {
        let depth = 20_000
        let xml = "<vcards>" + String(repeating: "<a>", count: depth)
        XCTAssertThrowsError(try VCard.parseXCard(xml))
    }

    func testNestingLimitIsConfigurable() throws {
        let xml = "<vcards><vcard><fn><text>A</text></fn></vcard></vcards>"
        XCTAssertThrowsError(try XCardParser.parse(xml, maxDepth: 3))
        XCTAssertNoThrow(try XCardParser.parse(xml, maxDepth: 10))
    }

    // MARK: jCard

    func testJCardIntegerOutOfRangeThrows() {
        for literal in ["1e30", "12345678901234567890", "1.5"] {
            let json = "[\"vcard\",[[\"x-n\",{},\"integer\",\(literal)]]]"
            XCTAssertThrowsError(try VCard.parseJCard(json), literal)
        }
    }

    func testJCardIntegerBelowIntMinThrows() {
        for literal in ["-9223372036854775809", "-9223372036854775810", "-18446744073709551616", "true"] {
            let json = "[\"vcard\",[[\"x-n\",{},\"integer\",\(literal)]]]"
            XCTAssertThrowsError(try VCard.parseJCard(json), literal)
        }
    }

    func testJCardIntegerEdgesParseExactly() throws {
        for literal in ["-9223372036854775808", "9223372036854775807", "9007199254740993", "-0"] {
            let json = "[\"vcard\",[[\"x-n\",{},\"integer\",\(literal)]]]"
            let expected = literal == "-0" ? "0" : literal
            XCTAssertEqual(try VCard.parseJCard(json).properties.last?.value, expected)
        }
    }

    func testJCardFloatNullThrows() {
        XCTAssertThrowsError(try VCard.parseJCard("[\"vcard\",[[\"x-f\",{},\"float\",null]]]"))
    }

    func testJCardNonStringAddressMemberThrows() {
        let json = "[\"vcard\",[[\"adr\",{},\"text\",[\"\",\"\",5,\"\",\"\",\"\",\"\"]]]]"
        XCTAssertThrowsError(try VCard.parseJCard(json))
    }

    func testJCardTextWithWrongTypeThrows() {
        XCTAssertThrowsError(try VCard.parseJCard("[\"vcard\",[[\"fn\",{},\"text\",{\"a\":1}]]]"))
    }

    func testJCardValidNumbersStillParse() throws {
        let json = "[\"vcard\",[[\"x-i\",{},\"integer\",42],[\"x-f\",{},\"float\",1.5],[\"x-b\",{},\"boolean\",true]]]"
        let vcard = try VCard.parseJCard(json)
        XCTAssertEqual(vcard.properties.map(\.value), ["4.0", "42", "1.5", "true"])
    }

    func testDeeplyNestedJCardThrows() {
        let depth = 100_000
        let json = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        XCTAssertThrowsError(try VCard.parseJCard(json))
    }

    func testJCardSerializationOfNonFiniteFloatDoesNotTrap() {
        let props = ["nan", "inf", "-inf", "1e999"].map {
            VCardProperty(group: nil, name: "X-F", parameters: [VCardParameter(name: "VALUE", value: "float")], value: $0)
        }
        let json = VCard(properties: props).serializeJCard()
        XCTAssertTrue(json.hasPrefix("[\"vcard\""))
    }

    // MARK: vCard 2.1

    func testTrailingEqualsInPlainValueDoesNotSwallowNextLine() throws {
        let vcard = try VCard(text: "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE:price=\r\nTEL:555\r\nEND:VCARD\r\n")
        XCTAssertEqual(vcard.properties.filter { $0.name != "VERSION" }.map(\.value), ["price=", "555"])
    }

    func testBase64PaddingIsNotTreatedAsSoftBreak() throws {
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nPHOTO;ENCODING=BASE64;TYPE=JPEG:QUJDQQ==\r\n\r\nTEL:555\r\nEND:VCARD\r\n"
        let vcard = try VCard(text: text)
        let values = vcard.properties.filter { $0.name != "VERSION" }.map(\.value)
        XCTAssertEqual(values, ["QUJDQQ==", "555"])
    }

    func testQuotedPrintableSoftBreakStillJoins() throws {
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE;ENCODING=QUOTED-PRINTABLE:a=\r\nb=3D\r\nEND:VCARD\r\n"
        let vcard = try VCard(text: text)
        XCTAssertEqual(vcard.properties.last?.value, "ab=")
    }

    func testQuotedPrintableInsideAnotherParameterIsNotASoftBreak() throws {
        for param in ["X-INFO=notQUOTED-PRINTABLE", "TYPE=QUOTED-PRINTABLE-LOOKALIKE", "X-QUOTED-PRINTABLE"] {
            let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE;\(param):ends=\r\nFN:Alice\r\nEND:VCARD\r\n"
            let values = try VCard(text: text).properties.filter { $0.name != "VERSION" }.map(\.value)
            XCTAssertEqual(values, ["ends=", "Alice"], param)
        }
        let bare = "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE;QUOTED-PRINTABLE:a=\r\nb\r\nEND:VCARD\r\n"
        XCTAssertEqual(try VCard(text: bare).properties.last?.value, "ab")
    }

    func testPlainValueIsNotQuotedPrintableDecoded() throws {
        let vcard = try VCard(text: "BEGIN:VCARD\r\nVERSION:2.1\r\nFN:A=41B\r\nEND:VCARD\r\n")
        XCTAssertEqual(vcard.properties.last?.value, "A=41B")
        XCTAssertEqual(try VCard(text: vcard.serialize()).properties.last?.value, "A=41B")
    }

    func testPlainAsciiValueIsWrittenWithoutEncoding() throws {
        let vcard = try VCard(text: "BEGIN:VCARD\r\nVERSION:2.1\r\nFN:Jane Doe\r\nEND:VCARD\r\n")
        XCTAssertTrue(vcard.serialize().contains("FN:Jane Doe\r\n"))
    }

    func testNonAsciiValueSurvivesWritingTo21WithoutCharset() throws {
        let vcard = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:José Müller\r\nEND:VCARD\r\n")
        let out = vcard.serialize(version: .v2_1)
        XCTAssertFalse(out.contains("FN:\r\n"), out)
        let back = try VCard(text: out)
        XCTAssertEqual(back.properties.last?.value, "José Müller")
    }

    func testNonAsciiWith21AsciiCharsetStillSurvives() throws {
        let line = ContentLine(group: nil, name: "FN",
                               parameters: [VCardParameter(name: "CHARSET", value: "US-ASCII")], value: "Müller")
        let text = ContentLineSerializer().serialize([line], version: .v2_1)
        let back = try ContentLineParser().parse(text, version: .v2_1)
        XCTAssertEqual(back.first?.value, "Müller")
    }

    // MARK: Parameters

    func testParameterValueWithQuoteRoundTrips() throws {
        let p = VCardProperty(group: nil, name: "ADR",
                         parameters: [VCardParameter(name: "LABEL", value: "say \"hi\"; ok\nline2^"),
                                      VCardParameter(name: "TYPE", value: "home")],
                         value: ";;a;b;c;d;e")
        let out = VCard(properties: [p]).serialize()
        let back = try VCard(text: out)
        XCTAssertEqual(back.properties.last?.parameters, p.parameters)
    }

    func testSimpleParametersAreNotQuoted() {
        let p = VCardProperty(group: nil, name: "TEL",
                         parameters: [VCardParameter(name: "TYPE", value: "home,voice")], value: "555")
        XCTAssertTrue(VCard(properties: [p]).serialize().contains("TEL;TYPE=home,voice:555"))
    }

    func testParameterWithColonOrSemicolonIsQuoted() {
        let p = VCardProperty(group: nil, name: "X-A",
                         parameters: [VCardParameter(name: "P", value: "a:b;c")], value: "v")
        XCTAssertTrue(VCard(properties: [p]).serialize().contains("X-A;P=\"a:b;c\":v"))
    }

    func testParameterSeparatorsCannotBreakA21Line() throws {
        // 2.1 cannot quote a parameter value, so these characters must not
        // end the value, the parameter list or the line.
        for value in ["a;b", "a:b", "a\r\nEMAIL:x", "a\nEMAIL:x"] {
            let line = ContentLine(group: nil, name: "TEL",
                                   parameters: [VCardParameter(name: "X-P", value: value)], value: "555")
            let text = ContentLineSerializer().serialize([line], version: .v2_1)
            XCTAssertTrue(text.hasPrefix("TEL;X-P=a "), value)
            let back = try ContentLineParser().parse(text, version: .v2_1)
            XCTAssertEqual(back.map(\.name), ["TEL"], value)
            XCTAssertEqual(back.first?.parameters.map(\.name), ["X-P"], value)
            XCTAssertEqual(back.first?.value, "555", value)
        }
        for value in ["a\"b", "a,b", "a^b"] {
            let line = ContentLine(group: nil, name: "TEL",
                                   parameters: [VCardParameter(name: "X-P", value: value)], value: "555")
            let text = ContentLineSerializer().serialize([line], version: .v2_1)
            let back = try ContentLineParser().parse(text, version: .v2_1)
            XCTAssertEqual(back.first?.parameters, [VCardParameter(name: "X-P", value: value)], value)
        }
    }

    func testStrictSerializationThrowsOnUnrepresentable21Parameter() throws {
        for value in ["a;b", "a:b", "a\r\nEMAIL:x", "a\nEMAIL:x", "a\rb"] {
            let line = ContentLine(group: nil, name: "TEL",
                                   parameters: [VCardParameter(name: "X-P", value: value)], value: "555")
            XCTAssertThrowsError(try ContentLineSerializer().serializeStrict([line], version: .v2_1), value) { error in
                guard case VCardSerializationError.unrepresentable? = error as? VCardSerializationError else {
                    return XCTFail("unexpected error \(error)")
                }
            }
            let card = VCard(properties: [VCardProperty(group: nil, name: "TEL",
                                                   parameters: [VCardParameter(name: "X-P", value: value)],
                                                   value: "555")])
            XCTAssertThrowsError(try card.serializeStrict(version: .v2_1), value)
            // serialize() still writes it, with spaces, and never throws.
            XCTAssertTrue(card.serialize(version: .v2_1).contains("TEL;X-P=a "), value)
            // 3.0 and 4.0 can quote the value, so strict output is the same.
            for version in [VCardVersion.v3_0, .v4_0] {
                XCTAssertEqual(try card.serializeStrict(version: version), card.serialize(version: version), value)
            }
        }
        // A 2.1 card with nothing unrepresentable writes the same either way.
        let fine = VCard(properties: [VCardProperty(group: nil, name: "VERSION", parameters: [], value: "2.1"),
                                      VCardProperty(group: nil, name: "TEL",
                                               parameters: [VCardParameter(name: "TYPE", value: "home,voice")],
                                               value: "555")])
        XCTAssertEqual(fine.version, .v2_1)
        XCTAssertEqual(try fine.serializeStrict(), fine.serialize())
    }

    func testLineBreaksInValuesCannotAddLines() throws {
        // Structured values are written as stored, so their line breaks must
        // still be escaped; a lone CR also ends a line on re-parse.
        for name in ["ORG", "NICKNAME", "N", "ADR", "NOTE"] {
            for value in ["x\nEMAIL:evil@example.com", "x\r\nEMAIL:evil@example.com",
                          "x\rEMAIL:evil@example.com"] {
                let card = VCard(properties: [VCardProperty(group: nil, name: "FN", parameters: [], value: "A"),
                                              VCardProperty(group: nil, name: name, parameters: [], value: value)])
                for version in [VCardVersion.v3_0, .v4_0] {
                    let text = card.serialize(version: version)
                    let back = try VCard(text: text)
                    XCTAssertFalse(back.properties.contains { $0.name == "EMAIL" }, "\(name) \(version)")
                    XCTAssertEqual(back.properties.filter { $0.name == name }.count, 1, "\(name) \(version)")
                }
            }
        }
    }

    func testNonAsciiParameterValueParses() throws {
        let vcard = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nX-A;P=\"é=ü\":v\r\nEND:VCARD\r\n")
        XCTAssertEqual(vcard.properties.last?.parameters, [VCardParameter(name: "P", value: "é=ü")])
    }

    // MARK: Multiple cards

    func testParseAllReturnsEachCard() throws {
        let text = "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:A\r\nEND:VCARD\r\nBEGIN:VCARD\r\nVERSION:3.0\r\nFN:B\r\nEND:VCARD\r\n"
        let cards = try VCard.parseAll(text: text)
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards.map { $0.properties.last?.value }, ["A", "B"])
        XCTAssertEqual(cards[1].version, .v3_0)
    }

    func testSingleCardInitRejectsMultipleCards() {
        let text = "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:A\r\nEND:VCARD\r\nBEGIN:VCARD\r\nVERSION:4.0\r\nFN:B\r\nEND:VCARD\r\n"
        XCTAssertThrowsError(try VCard(text: text))
    }

    // MARK: Folding

    func testLongGraphemeClusterFoldsAndRoundTrips() throws {
        let cluster = "e" + String(repeating: "\u{0301}", count: 60)
        let vcard = VCard(properties: [VCardProperty(group: nil, name: "NOTE", parameters: [], value: cluster)])
        let out = vcard.serialize()
        for line in out.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(line.utf8.count, 75)
        }
        XCTAssertEqual(try VCard(text: out).properties.last?.value, cluster)
    }
}
