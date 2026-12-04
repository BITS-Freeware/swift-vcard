import XCTest
@testable import VCard

final class ContentLineTests: XCTestCase {
    private let parser = ContentLineParser()
    private let serializer = ContentLineSerializer()

    // MARK: - Unfolding

    func testUnfoldSpaceContinuation() throws {
        // The leading space of a continuation line is the fold marker and is
        // consumed, so the two parts join directly.
        let raw = "NOTE:line one\r\n line two\r\n line three"
        let lines = try parser.parse(raw, version: .v3_0)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].value, "line oneline twoline three")
    }

    func testUnfoldTabContinuation() throws {
        let raw = "NOTE:abc\r\n\tdef"
        let lines = try parser.parse(raw, version: .v4_0)
        XCTAssertEqual(lines[0].value, "abcdef")
    }

    func testUnfoldCRLFAndLF() throws {
        let crlf = try parser.parse("FN:A\r\nFN:B", version: .v4_0)
        let lf = try parser.parse("FN:A\nFN:B", version: .v4_0)
        XCTAssertEqual(crlf.count, 2)
        XCTAssertEqual(lf.count, 2)
    }

    func testUnfold21SoftBreak() throws {
        // 2.1 quoted-printable soft break: trailing "=" joins without space.
        let raw = "NOTE;ENCODING=QUOTED-PRINTABLE:part1=\r\npart2"
        let lines = try parser.parse(raw, version: .v2_1)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].value, "part1part2")
    }

    // MARK: - Parameters

    func testBareParameter() throws {
        let lines = try parser.parse("TEL;TYPE=HOME,WORK:+15551234567", version: .v4_0)
        XCTAssertEqual(lines[0].parameters.count, 1)
        XCTAssertEqual(lines[0].parameters[0].name, "TYPE")
        XCTAssertEqual(lines[0].parameters[0].value, "HOME,WORK")
    }

    func testQuotedParameterValue() throws {
        let lines = try parser.parse("TEL;TYPE=\"VOICE;FAX\":x", version: .v4_0)
        XCTAssertEqual(lines[0].parameters[0].value, "VOICE;FAX")
    }

    func testColonInsideQuotedParameterIsNotSeparator() throws {
        let lines = try parser.parse("TEL;NOTE=\"a:b\":x", version: .v4_0)
        XCTAssertEqual(lines[0].name, "TEL")
        XCTAssertEqual(lines[0].value, "x")
        XCTAssertEqual(lines[0].parameters[0].value, "a:b")
    }

    func testMultipleParameters() throws {
        let lines = try parser.parse("EMAIL;TYPE=INTERNET;PREF=1:a@example.com", version: .v4_0)
        XCTAssertEqual(lines[0].parameters.count, 2)
        XCTAssertEqual(lines[0].parameters[0].name, "TYPE")
        XCTAssertEqual(lines[0].parameters[1].name, "PREF")
    }

    func testParameterLookupIsCaseInsensitive() throws {
        let lines = try parser.parse("TEL;type=home:x", version: .v4_0)
        XCTAssertEqual(lines[0].parameterValue("TYPE"), "home")
        XCTAssertTrue(lines[0].hasParameter("type"))
    }

    // MARK: - Groups

    func testGroupPrefix() throws {
        let lines = try parser.parse("item1.TEL:+15551234567", version: .v4_0)
        XCTAssertEqual(lines[0].group, "item1")
        XCTAssertEqual(lines[0].name, "TEL")
        XCTAssertEqual(lines[0].fullName, "item1.TEL")
    }

    func testNoGroup() throws {
        let lines = try parser.parse("TEL:+15551234567", version: .v4_0)
        XCTAssertNil(lines[0].group)
        XCTAssertEqual(lines[0].fullName, "TEL")
    }

    // MARK: - Escaping (3.0/4.0)

    func testUnescape30() throws {
        let raw = "NOTE:123 Main St\\, Apt 4\\; Springfield\\; IL\\; 62704"
        let lines = try parser.parse(raw, version: .v4_0)
        XCTAssertEqual(lines[0].value, "123 Main St, Apt 4; Springfield; IL; 62704")
    }

    func testUnescapeNewline() throws {
        let lines = try parser.parse("NOTE:line1\\nline2", version: .v4_0)
        XCTAssertEqual(lines[0].value, "line1\nline2")
    }

    func testUnescapeBackslash() throws {
        let lines = try parser.parse("NOTE:a\\\\b", version: .v4_0)
        XCTAssertEqual(lines[0].value, "a\\b")
    }

    // MARK: - 2.1 quoted-printable and charset

    func test21QuotedPrintableDecoding() throws {
        // "=E9" is é in ISO-8859-1.
        let raw = "FN;ENCODING=QUOTED-PRINTABLE;CHARSET=ISO-8859-1:Joa=E7n"
        let lines = try parser.parse(raw, version: .v2_1)
        XCTAssertEqual(lines[0].value, "Joa\u{00E7}n")
    }

    func test21DefaultCharsetIsASCII() throws {
        let raw = "FN:plain"
        let lines = try parser.parse(raw, version: .v2_1)
        XCTAssertEqual(lines[0].value, "plain")
    }

    func test21QuotedEquals() throws {
        let raw = "NOTE;ENCODING=QUOTED-PRINTABLE:a=3Db"
        let lines = try parser.parse(raw, version: .v2_1)
        XCTAssertEqual(lines[0].value, "a=b")
    }

    // MARK: - Round-trips

    func testRoundTrip30() throws {
        let raw = "FN:Doe, John\r\nTEL;TYPE=HOME:+15551234567\r\nNOTE:semi;colon\\,comma"
        let lines = try parser.parse(raw, version: .v3_0)
        let out = try serializer.serialize(lines, version: .v3_0)
        let again = try parser.parse(out, version: .v3_0)
        XCTAssertEqual(lines, again)
    }

    func testRoundTrip40() throws {
        let raw = "item1.TEL;TYPE=CELL:+15550001111\r\nADR;PREF=1:123 Main St\\, Springfield\\; IL\\; 62704"
        let lines = try parser.parse(raw, version: .v4_0)
        let out = try serializer.serialize(lines, version: .v4_0)
        let again = try parser.parse(out, version: .v4_0)
        XCTAssertEqual(lines, again)
    }

    func testRoundTrip21() throws {
        let raw = "FN;ENCODING=QUOTED-PRINTABLE;CHARSET=ISO-8859-1:Joa=E7n\r\nTEL;TYPE=HOME:+15551234567"
        let lines = try parser.parse(raw, version: .v2_1)
        let out = try serializer.serialize(lines, version: .v2_1)
        let again = try parser.parse(out, version: .v2_1)
        XCTAssertEqual(lines, again)
    }

    // MARK: - Folding

    func testFoldLongLine() throws {
        let value = String(repeating: "a", count: 200)
        let line = ContentLine(group: nil, name: "NOTE", parameters: [], value: value)
        let out = try serializer.serialize([line], version: .v4_0)
        // Re-parse and confirm the value is intact.
        let reparsed = try! parser.parse(out, version: .v4_0)
        XCTAssertEqual(reparsed[0].value, value)
        // Every physical line is at most 75 octets. Split on the two-char
        // CRLF: on Linux, splitting a CRLF string on a lone "\n" does not
        // break where the "\n" is preceded by "\r" (corelibs-foundation).
        for physical in out.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(physical.utf8.count, 75)
        }
    }

    func testFoldDoesNotBreakMultibyte() throws {
        // 80 é characters: 160 octets, forces folding across multi-byte chars.
        let value = String(repeating: "\u{00E9}", count: 80)
        let line = ContentLine(group: nil, name: "NOTE", parameters: [], value: value)
        let out = try serializer.serialize([line], version: .v4_0)
        let reparsed = try parser.parse(out, version: .v4_0)
        XCTAssertEqual(reparsed[0].value, value)
    }

    // MARK: - Errors

    func testMissingSeparatorThrows() {
        XCTAssertThrowsError(try parser.parse("NOVALUE", version: .v4_0)) {
            XCTAssertEqual($0 as? ContentLineError, .missingValueSeparator(line: "NOVALUE"))
        }
    }
}
