import XCTest
@testable import VCard

/// Round-trip tests for xCard (RFC 6351).
///
/// Round-trip means: parse the vCard text, serialize to xCard, parse the
/// xCard back, and the two property sequences are identical (names,
/// parameters, values, order). Byte-identity of the XML is not required.
///
/// Parameter *order* within a property is not compared: xCard carries
/// parameters in the order of its schema, so the parser cannot recover the
/// source order. The oracle therefore compares parameters as a
/// set.
///
/// The canonical RFC 6350 vCards are used because they exercise the hard
/// cases: structured N and ADR, ORG, TEL with VALUE=uri, DATE / DATE-TIME
/// values, quoted TYPE parameters, PREF parameters, and empty values.
final class XCardRoundTripTests: XCTestCase {

    /// Compares two property sequences, treating each property's parameters
    /// as an unordered set (xCard cannot preserve parameter order).
    private func assertSameProperties(_ a: [VCardProperty], _ b: [VCardProperty], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.count, b.count, "property count differs", file: file, line: line)
        for (x, y) in zip(a, b) {
            XCTAssertEqual(x.group, y.group, file: file, line: line)
            XCTAssertEqual(x.name, y.name, file: file, line: line)
            XCTAssertEqual(x.value, y.value, file: file, line: line)
            let xs = x.parameters.sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
            let ys = y.parameters.sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
            XCTAssertEqual(xs, ys, "parameters differ for \(x.name)", file: file, line: line)
        }
    }

    /// text -> xCard -> text: the property sequence must be stable.
    private func roundTripXCard(_ text: String) throws {
        let first = try VCard(text: text)
        let xml = first.serializeXCard()
        let second = try VCard.parseXCard(xml)
        assertSameProperties(first.properties, second.properties)
    }

    /// xCard -> text -> xCard: the property sequence must be stable.
    private func roundTripXCardFromXML(_ xml: String) throws {
        let first = try VCard.parseXCard(xml)
        let text = first.serialize()
        let second = try VCard(text: text)
        assertSameProperties(first.properties, second.properties)
    }

    // RFC 6350 section 7.2.5 vCard, round-tripped through xCard.
    func testRoundTrip725ThroughXCard() throws {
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
        try roundTripXCard(text)
    }

    // RFC 6350 section 8 (author's vCard), round-tripped through xCard.
    // Exercises structured N and ADR, ORG, BDAY (DATE), ANNIVERSARY
    // (DATE-TIME), quoted TYPE, PREF, GEO, KEY with empty value, TZ, URL.
    func testRoundTripAuthorsVCardThroughXCard() throws {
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
        KEY;TYPE=work:
         http://www.viagenie.ca/simon.perreault/simon.asc
        TZ;VALUE=utc-offset:-0500
        URL;TYPE=home:http://nomis80.org
        END:VCARD
        """
        try roundTripXCard(text)
    }

    // The author's card of RFC 6351 section 4, in part, through text.
    func testRoundTripXCardThroughText() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <vcards xmlns="urn:ietf:params:xml:ns:vcard-4.0">
          <vcard>
            <fn><text>Simon Perreault</text></fn>
            <n>
              <surname>Perreault</surname>
              <given>Simon</given>
              <additional/>
              <prefix/>
              <suffix>ing. jr</suffix>
              <suffix>M.Sc.</suffix>
            </n>
            <bday><date>--0203</date></bday>
            <tel>
              <parameters><type><text>work</text><text>voice</text></type></parameters>
              <uri>tel:+1-418-656-9254;ext=102</uri>
            </tel>
          </vcard>
        </vcards>
        """
        try roundTripXCardFromXML(xml)
    }
}
