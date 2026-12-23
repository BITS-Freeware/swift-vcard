import XCTest
@testable import VCard

/// Markup characters followed by combining marks, quoted-printable folding
/// and card-boundary lines inside folded values.
final class UnicodeRobustnessTests: XCTestCase {
    private let mark = "\u{0301}"

    func testValueStartingWithCombiningMarkParses() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:4.0\r\nNOTE:\(mark)abc\r\nEND:VCARD\r\n")
        XCTAssertEqual(card.properties.last?.value, "\(mark)abc")
    }

    func testQuotedParameterStartingWithCombiningMarkParses() throws {
        let line = "NOTE;X-A=\"\(mark)x;y\":v"
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:3.0\r\n\(line)\r\nEND:VCARD\r\n")
        let note = try XCTUnwrap(card.properties.last)
        XCTAssertEqual(note.parameterValue("X-A"), "\(mark)x;y")
        XCTAssertEqual(note.value, "v")
    }

    func testQuotedPrintableOddInputDoesNotTrap() throws {
        let ended = try ContentLineParser().parse("NOTE;ENCODING=QUOTED-PRINTABLE:abc=", version: .v2_1)
        XCTAssertEqual(ended.first?.value, "abc")
        for tail in ["=", "=4", "=5\(mark)1", "=\(mark)41", "=ZZ", "=E9=", "x==", "=\u{0663}1"] {
            let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE;ENCODING=QUOTED-PRINTABLE:a\(tail)\r\nEND:VCARD\r\n"
            XCTAssertNoThrow(try VCard(text: text), tail)
        }
    }

    func testLongQuotedPrintableValueUsesSoftBreaksAndRoundTrips() throws {
        let value = String(repeating: "caf\u{00E9} \u{1F600} a=b ", count: 20)
        let props = [VCardProperty(group: nil, name: "NOTE", parameters: [], value: value)]
        let text = VCard(properties: props).serialize(version: .v2_1)
        for line in text.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(line.utf8.count, 76, line)
            XCTAssertFalse(line.hasPrefix(" "), "white-space fold inside a QP value: \(line)")
        }
        XCTAssertEqual(try VCard(text: text).properties.last?.value, value)
    }

    func testFoldedValueContainingCardMarkersStaysOneCard() throws {
        // Place END:VCARD so that it starts exactly on a fold boundary.
        for pad in 60...80 {
            let value = String(repeating: "a", count: pad) + "END:VCARD BEGIN:VCARD tail"
            let props = [VCardProperty(group: nil, name: "NOTE", parameters: [], value: value)]
            let text = VCard(properties: props).serialize(version: .v4_0)
            let cards = try VCard.parseAll(text: text)
            XCTAssertEqual(cards.count, 1, "pad \(pad)")
            XCTAssertEqual(cards.first?.properties.last?.value, value, "pad \(pad)")
        }
    }

    func testXCardTextWithMarkupFollowedByCombiningMarks() throws {
        let value = "a<\(mark)b&\(mark)c;\(mark)>\(mark)\"'"
        let props = [VCardProperty(group: nil, name: "NOTE", parameters: [], value: value)]
        let xml = VCard(properties: props).serializeXCard()
        XCTAssertEqual(try VCard.parseXCard(xml).properties.last?.value, value)
    }

    func testXCardParameterWithQuoteAndNewlineRoundTrips() throws {
        let label = "say \"hi\"\n<b> & 'x'\ttab"
        let props = [VCardProperty(group: nil, name: "NOTE",
                              parameters: [VCardParameter(name: "X-LABEL", value: label)], value: "v")]
        let xml = VCard(properties: props).serializeXCard()
        let back = try VCard.parseXCard(xml).properties.last
        XCTAssertEqual(back?.parameterValue("X-LABEL"), label)
    }

    func testXCardParameterOrderIsKept() throws {
        let xml = "<vcards><vcard><note><parameters><x-b><unknown>1</unknown></x-b><x-a><unknown>2</unknown></x-a>"
            + "<x-c><unknown>3</unknown></x-c></parameters><text>v</text></note></vcard></vcards>"
        for _ in 0..<5 {
            let names = try VCard.parseXCard(xml).properties.last?.parameters.map(\.name)
            XCTAssertEqual(names, ["X-B", "X-A", "X-C"])
        }
    }

    func testUnescapedCommaInOrgIsKeptAsText() throws {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:3.0\r\nORG:Comma, Inc.; R&D\r\nEND:VCARD\r\n")
        let jcard = try VCard.parseJCard(card.serializeJCard())
        // Through jCard the comma is escaped; the components are the same.
        XCTAssertEqual(jcard.properties.last?.value, #"Comma\, Inc.; R&D"#)
        XCTAssertTrue(card.serialize(version: .v3_0).contains("ORG:Comma, Inc.; R&D"))
    }

    func testManyQuotedPrintableSoftBreaksAreLinear() throws {
        // Joining soft-broken lines must not copy the growing buffer each time.
        let lines = String(repeating: "abc=\r\n", count: 30_000)
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nNOTE;ENCODING=QUOTED-PRINTABLE:" + lines + "\r\nEND:VCARD\r\n"
        let start = Date()
        let card = try VCard(text: text)
        XCTAssertEqual(card.properties.last?.value.count, 90_000)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testPidListIsWrittenUnquoted() throws {
        let text = "BEGIN:VCARD\r\nVERSION:4.0\r\nTEL;PID=1.1,2.1:tel:+1-555\r\nEND:VCARD\r\n"
        let out = try VCard(text: text).serialize()
        XCTAssertTrue(out.contains("TEL;PID=1.1,2.1:tel:+1-555"), out)
    }
}
