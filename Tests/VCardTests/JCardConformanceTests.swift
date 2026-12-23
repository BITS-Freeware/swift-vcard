import XCTest
@testable import VCard

/// The rules and examples of RFC 7095.
final class JCardConformanceTests: XCTestCase {
    private func card(_ lines: String, version: String = "4.0") throws -> VCard {
        try VCard(text: "BEGIN:VCARD\nVERSION:\(version)\n\(lines)\nEND:VCARD\n")
    }

    /// The jCard of one content line, without the version.
    private func jCard(_ line: String, version: String = "4.0") throws -> String {
        let json = try card(line, version: version).serializeJCard()
        let head = #"["vcard",[["version",{},"text","4.0"],"#
        XCTAssertTrue(json.hasPrefix(head) && json.hasSuffix("]]"), json)
        return String(json.dropFirst(head.count).dropLast(2))
    }

    /// The content line of one jCard property.
    private func line(_ property: String) throws -> String {
        let text = try VCard.parseJCard(#"["vcard",[["version",{},"text","4.0"],\#(property)]]"#).serialize()
        return text.replacingOccurrences(of: "\r\n ", with: "").components(separatedBy: "\r\n")[2]
    }

    /// Appendix B.1: the card of the author of RFC 6350.
    func testAuthorExample() throws {
        let text = """
        FN:Simon Perreault
        N:Perreault;Simon;;;ing. jr,M.Sc.
        BDAY:--0203
        ANNIVERSARY:20090808T143000-0500
        GENDER:M
        LANG;PREF=1:fr
        LANG;PREF=2:en
        ORG;TYPE=work:Viagenie
        ADR;TYPE=work:;Suite D2-630;2875 Laurier;
         Quebec;QC;G1V 2M2;Canada
        TEL;VALUE=uri;TYPE="work,voice";PREF=1:tel:+1-418-656-9254;ext=102
        TEL;VALUE=uri;TYPE="work,cell,voice,video,text":tel:+1-418-262-6501
        EMAIL;TYPE=work:simon.perreault@example.com
        GEO;TYPE=work:geo:46.772673,-71.282945
        KEY;TYPE=work;VALUE=uri:
         http://www.example.com/simon.perreault/simon.asc
        TZ:-0500
        URL;TYPE=home:http://example.org
        """
        let expected = """
        ["vcard",
          [
            ["version", {}, "text", "4.0"],
            ["fn", {}, "text", "Simon Perreault"],
            ["n", {}, "text", ["Perreault", "Simon", "", "", ["ing. jr", "M.Sc."]]],
            ["bday", {}, "date-and-or-time", "--02-03"],
            ["anniversary", {}, "date-and-or-time", "2009-08-08T14:30:00-05:00"],
            ["gender", {}, "text", "M"],
            ["lang", { "pref": "1" }, "language-tag", "fr"],
            ["lang", { "pref": "2" }, "language-tag", "en"],
            ["org", { "type": "work" }, "text", "Viagenie"],
            ["adr", { "type": "work" }, "text",
              ["", "Suite D2-630", "2875 Laurier", "Quebec", "QC", "G1V 2M2", "Canada"]],
            ["tel", { "type": ["work", "voice"], "pref": "1" }, "uri", "tel:+1-418-656-9254;ext=102"],
            ["tel", { "type": ["work", "cell", "voice", "video", "text"] }, "uri", "tel:+1-418-262-6501"],
            ["email", { "type": "work" }, "text", "simon.perreault@example.com"],
            ["geo", { "type": "work" }, "uri", "geo:46.772673,-71.282945"],
            ["key", { "type": "work" }, "uri", "http://www.example.com/simon.perreault/simon.asc"],
            ["tz", {}, "utc-offset", "-05:00"],
            ["url", { "type": "home" }, "uri", "http://example.org"]
          ]
        ]
        """
        func object(_ json: String) throws -> NSArray {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSArray)
        }
        let original = try card(text)
        XCTAssertEqual(try object(original.serializeJCard()), try object(expected))
        XCTAssertEqual(try object(VCard.parseJCard(expected).serializeJCard()), try object(expected))
    }

    /// The date and time examples of sections 3.5.3 to 3.5.7, both ways.
    func testDatesAndTimes() throws {
        let examples: [(String, String, String)] = [
            ("BDAY;VALUE=date", "19850412", "1985-04-12"),
            ("BDAY;VALUE=date", "1985-04", "1985-04"),
            ("BDAY;VALUE=date", "1985", "1985"),
            ("BDAY;VALUE=date", "--0412", "--04-12"),
            ("BDAY;VALUE=date", "---12", "---12"),
            ("X-T;VALUE=time", "123000", "12:30:00"),
            ("X-T;VALUE=time", "123000Z", "12:30:00Z"),
            ("X-T;VALUE=time", "123000-0800", "12:30:00-08:00"),
            ("X-T;VALUE=time", "23", "23"),
            ("X-T;VALUE=time", "-30", "-30"),
            ("X-T;VALUE=time", "-2050", "-20:50"),
            ("X-T;VALUE=time", "--50", "--50"),
            ("ANNIVERSARY;VALUE=date-time", "20130214T123000", "2013-02-14T12:30:00"),
            ("ANNIVERSARY;VALUE=date-time", "20130815T094500+0100", "2013-08-15T09:45:00+01:00"),
            ("ANNIVERSARY;VALUE=date-time", "---15T094500+0100", "---15T09:45:00+01:00"),
            ("BDAY", "---22T1400", "---22T14:00"),
            ("BDAY", "1985", "1985"),
            ("BDAY", "T1230", "T12:30"),
            ("BDAY", "T-2050Z", "T-20:50Z"),
            ("REV", "20130214T123000", "2013-02-14T12:30:00"),
            ("REV", "20130214T123000Z", "2013-02-14T12:30:00Z"),
            ("REV", "20130214T123000-05", "2013-02-14T12:30:00-05"),
            ("REV", "20130214T123000-0500", "2013-02-14T12:30:00-05:00"),
            ("TZ;VALUE=utc-offset", "-0500", "-05:00"),
            ("TZ;VALUE=utc-offset", "+04", "+04"),
        ]
        for (name, basic, extended) in examples {
            let json = try jCard("\(name):\(basic)")
            XCTAssertTrue(json.hasSuffix("\"\(extended)\"]"), "\(name) \(basic): \(json)")
            XCTAssertEqual(try line(json), "\(name):\(basic)")
        }
        // What is in no known shape stays as it is.
        XCTAssertEqual(try jCard("BDAY:circa 1800"), #"["bday",{},"date-and-or-time","circa 1800"]"#)
    }

    /// Sections 5.1 to 5.3: a property that the library doesn't know.
    func testUnknownProperties() throws {
        for (text, json) in [
            ("X-COMPLAINT-URI:mailto:abuse@example.org", #"["x-complaint-uri",{},"unknown","mailto:abuse@example.org"]"#),
            (#"X-COFFEE-DATA:Stenophylla;Guinea\,Africa"#, #"["x-coffee-data",{},"unknown","Stenophylla;Guinea\\,Africa"]"#),
            ("GENDER;X-PROBABILITY=0.8:M", #"["gender",{"x-probability":"0.8"},"text","M"]"#),
        ] {
            XCTAssertEqual(try jCard(text), json)
            XCTAssertEqual(try line(json), text)
        }
        XCTAssertEqual(try line(#"["fn",{},"unknown","a\\, b"]"#), #"FN:a\, b"#)
    }

    /// Section 3.3.1.2 and 3.3.1.3: several values, and structured ones.
    func testListsAndComponents() throws {
        for (text, json) in [
            (#"CATEGORIES:computers,cameras\, old"#, #"["categories",{},"text","computers","cameras, old"]"#),
            ("ADR:;;My Street,Left Side,Second Shack;Hometown;PA;18252;U.S.A.",
             #"["adr",{},"text",["","",["My Street","Left Side","Second Shack"],"Hometown","PA","18252","U.S.A."]]"#),
            ("ORG:ABC;North;Marketing", #"["org",{},"text",["ABC","North","Marketing"]]"#),
            ("GENDER:;it's complicated", #"["gender",{},"text",["","it's complicated"]]"#),
            ("N:a;b;c;d;e;f;g", #"["n",{},"text",["a","b","c","d","e","f","g"]]"#),
            ("CLIENTPIDMAP:1;urn:uuid:3;4", #"["clientpidmap",{},"text",["1","urn:uuid:3;4"]]"#),
        ] {
            XCTAssertEqual(try jCard(text), json)
            XCTAssertEqual(try line(json), text)
        }
        // The components of an unknown property.
        XCTAssertEqual(try line(#"["x-a",{},"text",["a;b",["c","d,e"]]]"#), #"X-A;VALUE=text:a\;b;c,d\,e"#)
    }

    /// Section 3.4: parameters, with lists as arrays, and the group.
    func testParametersAndGroup() throws {
        for (text, json) in [
            ("contact.FN:Mr. John", #"["fn",{"group":"contact"},"text","Mr. John"]"#),
            ("TEL;TYPE=work,voice;PREF=1:555", #"["tel",{"type":["work","voice"],"pref":"1"},"text","555"]"#),
            (#"N;SORT-AS="Harten","Rene":van der Harten;Rene"#,
             #"["n",{"sort-as":["Harten","Rene"]},"text",["van der Harten","Rene"]]"#),
            ("EMAIL;PID=4.1,5.2:a@example.com", #"["email",{"pid":["4.1","5.2"]},"text","a@example.com"]"#),
            ("EMAIL;TYPE=a;TYPE=b:a@example.com", #"["email",{"type":["a","b"]},"text","a@example.com"]"#),
        ] {
            XCTAssertEqual(try jCard(text), json)
        }
        XCTAssertEqual(try line(#"["fn",{"group":"contact","pref":"1"},"text","J"]"#), "contact.FN;PREF=1:J")
        XCTAssertEqual(try line(#"["tel",{"type":["work","voice"]},"text","5"]"#), "TEL;TYPE=work,voice:5")
        XCTAssertEqual(try line(#"["n",{"sort-as":["Harten","Rene"]},"text",["a","b"]]"#), #"N;SORT-AS="Harten,Rene":a;b"#)
    }

    /// Sections 3.5.8 to 3.5.10: JSON numbers and booleans.
    func testNumbers() throws {
        for (text, json, back) in [
            ("X-A;VALUE=integer:+095", "95", "95"), ("X-A;VALUE=integer:-7", "-7", "-7"),
            ("X-A;VALUE=integer:123456789012345678901", "123456789012345678901", nil),
            ("X-A;VALUE=integer:1,2", "1,2", "1,2"), ("X-A;VALUE=integer:1.5", #""1.5""#, "1.5"),
            ("X-A;VALUE=float:0.50", "0.50", "0.5"), ("X-A;VALUE=float:1e5", #""1e5""#, "1e5"),
            ("X-A;VALUE=float:.5", #"".5""#, ".5"), ("X-A;VALUE=float:NaN", #""NaN""#, "NaN"),
            ("X-A;VALUE=boolean:TRUE", "true", "true"), ("X-A;VALUE=boolean:yes", #""yes""#, "yes"),
        ] as [(String, String, String?)] {
            let result = try jCard(text)
            XCTAssertTrue(result.hasSuffix("\"," + json + "]"), result)
            if let back { XCTAssertTrue(try line(result).hasSuffix(":" + back), result) }
        }
        // A vCard float has no exponent.
        XCTAssertEqual(try line(#"["x-a",{},"float",1e22]"#), "X-A;VALUE=float:10000000000000000000000")
        XCTAssertEqual(try line(#"["x-a",{},"float",1.5e-7]"#), "X-A;VALUE=float:0.00000015")
        XCTAssertEqual(try line(#"["x-a",{},"integer",1E2]"#), "X-A;VALUE=integer:100")
    }

    /// A card of another version becomes a 4.0 one.
    func testOlderVersions() throws {
        XCTAssertEqual(try jCard("TEL;HOME;PREF:555", version: "2.1"), #"["tel",{"type":"HOME","pref":"1"},"text","555"]"#)
        XCTAssertEqual(try jCard("PHOTO;ENCODING=b;TYPE=JPEG:QUJD", version: "3.0"),
                       #"["photo",{},"uri","data:image/jpeg;base64,QUJD"]"#)
        XCTAssertEqual(try jCard("BDAY:1996-04-15", version: "3.0"), #"["bday",{},"date-and-or-time","1996-04-15"]"#)
        let card = try VCard.parseJCard(#"["vcard",[["fn",{},"text","A"]]]"#)
        XCTAssertEqual(card.properties.map(\.name), ["VERSION", "FN"])
    }

    func testMalformed() {
        for json in ["", "{}", "[]", #"["vcard"]"#, #"["vcard",{}]"#, #"["vcard",[[]]]"#, #"["vcard",[["fn",{},"text"]]]"#,
                     #"["vcard",[["",{},"text","a"]]]"#, #"["vcard",[["fn",{},"text",1]]]"#, #"["vcard",[["fn",{},"text",null,{}]]]"#,
                     #"["vcard",[["fn",{"type":{}},"text","a"]]]"#, #"["vcard",[["x",{},"boolean",1]]]"#,
                     #"["vcard",[["x",{},"date",19850412]]]"#, #"["vcard",[["fn",{},"text","a"]]"#] {
            XCTAssertThrowsError(try VCard.parseJCard(json), json) { XCTAssertTrue($0 is VCardError, json) }
        }
    }

    func testControlCharactersAreEscaped() throws {
        let card = VCard(properties: [VCardProperty(group: nil, name: "FN", parameters: [], value: "a\u{1}\u{1F}\u{7F}\"\\\t\r\n")])
        let json = card.serializeJCard()
        XCTAssertTrue(json.contains(#""a\u0001\u001f\#u{7F}\"\\\t\r\n""#), json)
        XCTAssertEqual(try VCard.parseJCard(json).properties.last?.value, card.properties[0].value)
    }
}
