import XCTest
@testable import VCard

/// The rules and examples of RFC 6351.
final class XCardConformanceTests: XCTestCase {
    private let namespace = "urn:ietf:params:xml:ns:vcard-4.0"

    private func card(_ lines: String, version: String = "4.0") throws -> VCard {
        try VCard(text: "BEGIN:VCARD\nVERSION:\(version)\n\(lines)\nEND:VCARD\n")
    }

    /// The content of the `<vcard>` element.
    private func xCard(_ lines: String, version: String = "4.0") throws -> String {
        let xml = try card(lines, version: version).serializeXCard()
        let head = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<vcards xmlns=\"\(namespace)\">\n<vcard>\n"
        let tail = "\n</vcard>\n</vcards>\n"
        XCTAssertTrue(xml.hasPrefix(head) && xml.hasSuffix(tail), xml)
        return String(xml.dropFirst(head.count).dropLast(tail.count))
    }

    /// The content lines of what is in a `<vcard>` element.
    private func lines(_ content: String) throws -> [String] {
        let text = try VCard.parseXCard("<vcards xmlns=\"\(namespace)\"><vcard>\(content)</vcard></vcards>").serialize()
        return text.replacingOccurrences(of: "\r\n ", with: "").components(separatedBy: "\r\n").dropFirst(2).dropLast(2)
    }

    /// Pairs from sections 4 to 6 and appendix A, both ways.
    func testProperties() throws {
        for (text, xml) in [
            ("FN:J. Doe", "<fn><text>J. Doe</text></fn>"),
            ("N:Perreault;Simon;;;ing. jr,M.Sc.",
             "<n><surname>Perreault</surname><given>Simon</given><additional/><prefix/><suffix>ing. jr</suffix><suffix>M.Sc.</suffix></n>"),
            ("BDAY:--0203", "<bday><date>--0203</date></bday>"),
            ("BDAY;VALUE=text:circa 1800", "<bday><text>circa 1800</text></bday>"),
            ("BDAY:T1230", "<bday><time>1230</time></bday>"),
            ("ANNIVERSARY:20090808T1430-0500", "<anniversary><date-time>20090808T1430-0500</date-time></anniversary>"),
            ("GENDER:M", "<gender><sex>M</sex></gender>"),
            ("GENDER:;it's complicated", "<gender><sex/><identity>it's complicated</identity></gender>"),
            ("LANG;PREF=1:fr", "<lang><parameters><pref><integer>1</integer></pref></parameters><language-tag>fr</language-tag></lang>"),
            ("ORG;TYPE=work:A;B", "<org><parameters><type><text>work</text></type></parameters><text>A</text><text>B</text></org>"),
            (#"ADR;TYPE=work;LABEL="a: b":;;2875 Laurier;Quebec;QC;G1V 2M2;Canada"#,
             "<adr><parameters><type><text>work</text></type><label><text>a: b</text></label></parameters><pobox/><ext/>"
                + "<street>2875 Laurier</street><locality>Quebec</locality><region>QC</region><code>G1V 2M2</code>"
                + "<country>Canada</country></adr>"),
            ("TEL;TYPE=work,voice;VALUE=uri:tel:+1-418-656-9254;ext=102",
             "<tel><parameters><type><text>work</text><text>voice</text></type></parameters><uri>tel:+1-418-656-9254;ext=102</uri></tel>"),
            ("TZ;VALUE=utc-offset:-0500", "<tz><utc-offset>-0500</utc-offset></tz>"),
            ("REV:20130214T123000Z", "<rev><timestamp>20130214T123000Z</timestamp></rev>"),
            (#"CATEGORIES:a,b\,c"#, "<categories><text>a</text><text>b,c</text></categories>"),
            ("CLIENTPIDMAP:1;urn:uuid:3", "<clientpidmap><sourceid>1</sourceid><uri>urn:uuid:3</uri></clientpidmap>"),
            ("X-FILE;MEDIATYPE=image/jpeg:alien.jpg",
             "<x-file><parameters><mediatype><text>image/jpeg</text></mediatype></parameters><unknown>alien.jpg</unknown></x-file>"),
            (#"X-A;X-B=1:a\,b"#, #"<x-a><parameters><x-b><unknown>1</unknown></x-b></parameters><unknown>a\,b</unknown></x-a>"#),
            (#"NOTE:a\nb & <c>"#, "<note><text>a\nb &amp; &lt;c&gt;</text></note>"),
            ("URL:http://example.com/?a&b", "<url><uri>http://example.com/?a&amp;b</uri></url>"),
            ("XML:<a xmlns=\"http://www.w3.org/1999/xhtml\" href=\"http://www.example.com\">My web page!</a>",
             "<a xmlns=\"http://www.w3.org/1999/xhtml\" href=\"http://www.example.com\">My web page!</a>"),
        ] {
            XCTAssertEqual(try xCard(text), xml)
            XCTAssertEqual(try lines(xml), [text])
        }
    }

    /// Section 5: neighbors with a group share its element.
    func testGroups() throws {
        let xml = """
        <group name="contact">
        <fn><text>A</text></fn>
        <email><text>a@example.com</text></email>
        </group>
        <group name="media">
        <photo><uri>http://example.com/a</uri></photo>
        </group>
        <categories><text>x</text></categories>
        """
        let text = ["contact.FN:A", "contact.EMAIL:a@example.com", "media.PHOTO:http://example.com/a", "CATEGORIES:x"]
        XCTAssertEqual(try xCard(text.joined(separator: "\n")), xml)
        XCTAssertEqual(try lines(xml), text)
    }

    /// Appendix A has the parameters in a fixed order.
    func testParameterOrder() throws {
        let xml = try xCard("ADR;LABEL=l;TYPE=home;PREF=1;PID=1;ALTID=1;LANGUAGE=en;TZ=x;GEO=\"geo:1,2\":;;;;;;")
        let names = ["language", "altid", "pid", "pref", "type", "geo", "tz", "label"]
        let positions = try names.map { try XCTUnwrap(xml.range(of: "<\($0)>")).lowerBound }
        XCTAssertEqual(positions, positions.sorted())
        XCTAssertTrue(xml.contains("<geo><uri>geo:1,2</uri></geo><tz><text>x</text></tz>"), xml)
        XCTAssertTrue(try xCard("N;ALTID=1;SORT-AS=\"a,b\":;;;;").hasPrefix(
            "<n><parameters><sort-as><text>a</text><text>b</text></sort-as><altid>"))
    }

    func testSeveralCards() throws {
        let cards = [try card("FN:A"), try card("FN:B")]
        let xml = VCard.serializeXCard(cards)
        XCTAssertEqual(try VCard.parseAllXCard(xml), cards)
        XCTAssertThrowsError(try VCard.parseXCard(xml))
        XCTAssertThrowsError(try VCard.parseXCard(VCard.serializeXCard([])))
        XCTAssertEqual(try VCard.parseAllXCard(VCard.serializeXCard([])), [])
    }

    /// Section 5.1: what a reader doesn't know is left out, and namespaces
    /// count, not prefixes.
    func testExtensionsAndPrefixes() throws {
        let xml = """
        <?xml version='1.0'?><?style x?><!-- <a> -->
        <v:vcards xmlns:v='\(namespace)' xmlns:e="http://example.com/ext" xmlns:u="http://example.com/unused">
          <e:other/>
          <v:vcard e:id="1">
            <v:fn e:a="1"><e:x>no</e:x><v:text e:b="1"><![CDATA[a]]>&#x62;<!-- c -->c<e:y>no</e:y></v:text></v:fn>
            <v:rev><v:timestamp> 20130214T123000Z\u{20}
            </v:timestamp></v:rev>
            <e:my-prop e:k="&lt;&quot;"><v:text>t</v:text></e:my-prop>
          </v:vcard>
        </v:vcards>
        """
        let card = try VCard.parseXCard(xml)
        XCTAssertEqual(card.properties.map(\.name), ["VERSION", "FN", "REV", "XML"])
        XCTAssertEqual(card.properties[1].value, "abc")
        XCTAssertEqual(card.properties[2].value, "20130214T123000Z")
        // It stands on its own, with only the namespaces that it uses.
        XCTAssertEqual(card.properties[3].value, "<e:my-prop xmlns:e=\"http://example.com/ext\" e:k=\"&lt;&quot;\">"
            + "<v:text xmlns:v=\"\(namespace)\">t</v:text></e:my-prop>")
        XCTAssertEqual(try VCard.parseXCard(card.serializeXCard()), card)
        XCTAssertEqual(try VCard(text: card.serialize()), card)
    }

    /// The content of an `XML` property can't add anything to the document.
    func testXMLPropertyThatIsNotOneForeignElement() throws {
        for value in ["</vcard><vcard><fn><text>B</text></fn>", "<fn xmlns=\"\(namespace)\"><text>B</text></fn>", "<a>",
                      "<a xmlns=\"x\"/><a xmlns=\"x\"/>", "<fn/>", "text", "<!DOCTYPE a><a xmlns=\"x\"/>", ""] {
            let original = VCard(properties: [
                VCardProperty(group: nil, name: "VERSION", parameters: [], value: "4.0"),
                VCardProperty(group: nil, name: "XML", parameters: [], value: value),
            ])
            XCTAssertEqual(try VCard.parseAllXCard(original.serializeXCard()), [original], value)
        }
    }

    func testNothingFromACallerIsMarkup() throws {
        let original = VCard(properties: [
            VCardProperty(group: "g\"><x>", name: "X-A><B", parameters: [VCardParameter(name: "P/><Q", value: "<&\">")], value: "</unknown>"),
            VCardProperty(group: nil, name: "1", parameters: [], value: "]]>\u{0}\u{B}\u{FFFF}\r"),
        ])
        let card = try VCard.parseXCard(original.serializeXCard())
        XCTAssertEqual(card.properties.map(\.name), ["VERSION", "X-A--B", "X-1"])
        XCTAssertEqual(card.properties[1].group, "g\"><x>")
        XCTAssertEqual(card.properties[1].parameters, [VCardParameter(name: "P---Q", value: "<&\">")])
        XCTAssertEqual(card.properties.map(\.value), ["4.0", "</unknown>", "]]>\r"])
    }

    func testMalformed() {
        let documents = [
            "", "x", "<vcards>", "<vcards></vcard>", "<vcards/><vcards/>", "<vcards/>x", "<vcard/>", "<vCard/>", "< vcards/>",
            "<vcards xmlns=\"urn:x\"/>", "<vcards a/>", "<vcards a=b/>", "<vcards a=\"1\" a=\"2\"/>", "<vcards a=\"1\"b=\"2\"/>",
            "<vcards a=\"<\"/>", "<p:vcards/>", "<vcards>&nbsp;</vcards>", "<vcards>&#0;</vcards>", "<vcards>&#x+41;</vcards>",
            "<vcards>&#+65;</vcards>", "<vcards>&#xD800;</vcards>", "<vcards>& </vcards>", "<vcards>\u{1}</vcards>",
            "<!DOCTYPE vcards [<!ENTITY a \"b\">]><vcards/>", "<vcards><!-- </vcards>", "<vcards><![CDATA[</vcards>",
            "<vcards><vcard><fn/></vcard></vcards>", "<a:b:vcards/>", "<1/>", "</vcards>", "<vcards", "<vcards /",
        ]
        for xml in documents {
            XCTAssertThrowsError(try VCard.parseAllXCard(xml), xml) { XCTAssertTrue($0 is VCardError, xml) }
        }
    }

    /// The components of RFC 9554 come back.
    func testAddedComponents() throws {
        for text in ["N:a;b;c;d;e;f;g", "ADR:;;;;;;;1;2;3;4;5;6;7;8;9;10;11"] {
            XCTAssertEqual(try lines(try xCard(text)), [text])
        }
    }
}
