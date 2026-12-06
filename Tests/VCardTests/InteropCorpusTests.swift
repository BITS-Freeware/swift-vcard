import XCTest
@testable import VCard

/// Interop corpus (M6): a set of hand-written exports shaped like the big
/// address books (Google, Apple, Outlook) plus edge cases. Each export must
/// parse, convert (to jCard, xCard, and a different text version where
/// applicable) and round-trip: parse -> serialize -> parse gives an
/// identical property sequence.
///
/// Round-trip compares names, values, groups and parameters (as a set, since
/// jCard/xCard do not preserve parameter order). Byte-identity is not
/// required: the serializer escapes `;` and `,` in values, which some
/// exports omit.
final class InteropCorpusTests: XCTestCase {

    /// A corpus entry: a label and the raw export text.
    private struct Entry {
        let name: String
        /// Whether the card is 4.0 (jCard/xCard round-trip applies).
        let isV4: Bool
        let text: String
    }

    private let corpus: [Entry] = [
        // 1. Google-style 4.0 export with X-ABLabel, base64 PHOTO, many TEL/EMAIL.
        Entry(name: "google-4.0-rich", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        UID:00000000-1111-2222-3333-444444444444
        FN:Jane Q. Public
        N:Public;Jane Q.;Ms.;;
        ORG:Example Corp
        TITLE:VP of Engineering
        TEL;TYPE=CELL:tel:+1-415-555-0100
        TEL;TYPE=WORK:tel:+1-415-555-0101
        TEL;TYPE=HOME:tel:+1-415-555-0102
        EMAIL;TYPE=WORK:jane.public@example.com
        EMAIL;TYPE=HOME:jane@example.org
        URL:https://example.com/jane
        ADR;TYPE=WORK:;Suite 400;100 Market St;San Francisco;CA;94105;USA
        PHOTO;ENCODING=b;TYPE=image/jpeg:JVBERi0xLjQKJcTl
        X-ABLabel:Cell
        END:VCARD
        """),

        // 2. Minimal Google 4.0 card.
        Entry(name: "google-4.0-minimal", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Bob
        TEL:tel:+1-555-0100
        END:VCARD
        """),

        // 3. Apple-style 3.0 export with ADR, BDAY, NOTE, CATEGORIES.
        Entry(name: "apple-3.0", isV4: false, text: """
        BEGIN:VCARD
        VERSION:3.0
        N:Smith;Alice;;;
        FN:Alice Smith
        ORG:Acme
        TITLE:Designer
        TEL;TYPE=CELL:(555) 010-0100
        TEL;TYPE=WORK:(555) 010-0101
        EMAIL;TYPE=WORK:alice.smith@example.com
        ADR;TYPE=WORK:;;123 Main St;Springfield;IL;62704;USA
        BDAY:19900101
        NOTE:Met at the conference
        CATEGORIES:Friends,Work
        UID:apple-0001
        REV:20240101T000000Z
        END:VCARD
        """),

        // 4. Apple 3.0 with multiple phones and a long note (folding).
        Entry(name: "apple-3.0-multiphone", isV4: false, text: """
        BEGIN:VCARD
        VERSION:3.0
        N:Doe;John;;;
        FN:John Doe
        TEL;TYPE=HOME:555-0100
        TEL;TYPE=HOME:555-0101
        TEL;TYPE=WORK:555-0102
        TEL;TYPE=WORK:555-0103
        TEL;TYPE=PAGER:555-0104
        NOTE:This is a very long note that exceeds the seventy-five octet
         line length limit so it must be folded across two physical lines in
         the serialized output to remain conformant with the content line
         rules of the specification.
        END:VCARD
        """),

        // 5. Outlook/Exchange 3.0 with ORG and TITLE.
        Entry(name: "outlook-3.0", isV4: false, text: """
        BEGIN:VCARD
        VERSION:3.0
        N:Anderson;Carol;;;
        FN:Carol Anderson
        ORG:Globex
        TITLE:CEO
        TEL;TYPE=WORK:555-0200
        EMAIL;TYPE=WORK:carol.anderson@globex.example
        ADR;TYPE=WORK:;;1 Corporate Way;Metropolis;NY;10001;USA
        URL:http://globex.example
        END:VCARD
        """),

        // 6. 4.0 card with special characters (commas, semicolons, quotes).
        Entry(name: "special-chars", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:O'Neil, "The Great"
        N:O'Neil;The Great;;;
        NOTE:Works with; commas, and "quotes"
        ORG:Comma, Inc.; R&D
        END:VCARD
        """),

        // 6b. The same card with the comma in ORG escaped, as RFC 6350 asks.
        Entry(name: "special-chars-escaped", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:O'Neil, "The Great"
        N:O'Neil;The Great;;;
        ORG:Comma\\, Inc.; R&D
        END:VCARD
        """),

        // 7. 4.0 card with quoted TYPE parameter.
        Entry(name: "quoted-type", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Quoted
        TEL;VALUE=uri;TYPE="work,voice":tel:+1-555-0300
        EMAIL;TYPE="work,internet":quoted@example.com
        END:VCARD
        """),

        // 8. 4.0 card with PREF parameters.
        Entry(name: "pref", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Pref
        TEL;PREF=1:tel:+1-555-0400
        TEL:tel:+1-555-0401
        EMAIL;PREF=1:pref@example.com
        END:VCARD
        """),

        // 9. 4.0 card with groups (work/home).
        Entry(name: "groups", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Grouped
        work;X-ABLabel=Work:tel:+1-555-0500
        home;X-ABLabel=Home:tel:+1-555-0501
        work;X-ABLabel=Work:work@example.com
        END:VCARD
        """),

        // 10. 4.0 card with base64 PHOTO and LOGO.
        Entry(name: "base64-photo", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:With Photo
        PHOTO;ENCODING=b;TYPE=image/png:iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ
        LOGO;ENCODING=b;TYPE=image/png:iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ
        END:VCARD
        """),

        // 11. 4.0 card with quoted-printable value.
        Entry(name: "quoted-printable", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:QP
        NOTE;ENCODING=Q:Hello =C3=A9=C3=A8 world
        END:VCARD
        """),

        // 12. 4.0 card with a soft line break in the source.
        Entry(name: "soft-break", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Soft
        NOTE:This note is broken across lines with a leading space that
         must be stripped on parse.
        END:VCARD
        """),

        // 13. 4.0 card with X- properties.
        Entry(name: "x-properties", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:X
        X-CUSTOM-1:value1
        X-CUSTOM-2:value2
        X-ABLabel:Cell
        END:VCARD
        """),

        // 14. 4.0 card with many CATEGORIES.
        Entry(name: "many-categories", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Categorized
        CATEGORIES:Work,Personal,Important,FollowUp
        END:VCARD
        """),

        // 15. 4.0 card with multiple ADR.
        Entry(name: "multi-adr", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Two Addresses
        ADR;TYPE=HOME:;;1 Home St;Homeville;CA;90001;USA
        ADR;TYPE=WORK:;;2 Work Ave;Worktown;NY;10001;USA
        END:VCARD
        """),

        // 16. 4.0 card with URL and IMPP.
        Entry(name: "url-impp", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Online
        URL:https://example.com
        IMPP:xmpp:online@example.com
        END:VCARD
        """),

        // 17. 4.0 card with GENDER and LANG.
        Entry(name: "gender-lang", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Localized
        GENDER:F
        LANG;PREF=1:en
        LANG;PREF=2:fr
        END:VCARD
        """),

        // 18. 4.0 card with UID and REV.
        Entry(name: "uid-rev", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Stamped
        UID:urn:uuid:abcd-1234-efgh-5678
        REV:20240601T120000Z
        END:VCARD
        """),

        // 19. 4.0 card with empty values.
        Entry(name: "empty-values", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Empty
        N:;;;;
        TEL;TYPE=WORK:
        END:VCARD
        """),

        // 20. 4.0 card with a long value that forces folding.
        Entry(name: "long-value", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Long
        NOTE:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
         aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
        END:VCARD
        """),

        // 21. 4.0 card with unicode in values.
        Entry(name: "unicode", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:José Müller
        N:Müller;José;;;
        ORG:Ünïcödé Cörp
        END:VCARD
        """),

        // 22. 4.0 card with TZ and BDAY.
        Entry(name: "tz-bday", isV4: true, text: """
        BEGIN:VCARD
        VERSION:4.0
        FN:Zoned
        TZ:-0500
        BDAY:19850412
        END:VCARD
        """),

        // 23. 2.1 card (oldest supported version).
        Entry(name: "v2.1", isV4: false, text: """
        BEGIN:VCARD
        VERSION:2.1
        N:Old;Style;;;
        FN:Old Style
        TEL;TYPE=HOME:555-0900
        EMAIL:old@example.com
        ADR;TYPE=HOME:;;9 Old Rd;Oldtown;CA;90001;USA
        END:VCARD
        """),

        // 24. 3.0 card with AGENT and base64 PHOTO.
        Entry(name: "agent-photo-3.0", isV4: false, text: """
        BEGIN:VCARD
        VERSION:3.0
        N:Agent;Test;;;
        FN:Agent Test
        AGENT;ENCODING=b:BASE64DATA
        PHOTO;ENCODING=b:BASE64PHOTODATA
        END:VCARD
        """),
    ]

    /// Compares two property sequences, treating each property's parameters
    /// as an unordered set. When `normalizeVersion` is true, the `VERSION`
    /// value and the `PREF`/`TYPE=PREF` parameter difference are ignored,
    /// because a version conversion legitimately rewrites both.
    private func assertSameProperties(_ a: [Property], _ b: [Property],
                                      normalizeVersion: Bool = false,
                                      byComponents: Bool = false,
                                      file: StaticString = #filePath,
                                      line: UInt = #line) {
        XCTAssertEqual(a.count, b.count, "property count differs", file: file, line: line)
        for (x, y) in zip(a, b) {
            XCTAssertEqual(x.group, y.group, file: file, line: line)
            XCTAssertEqual(x.name, y.name, file: file, line: line)
            if x.name == "VERSION" && normalizeVersion {
                // VERSION is rewritten by the conversion; skip the value.
            } else if byComponents, let sep = VCardText.componentSeparator(of: x.name) {
                // jCard and xCard carry components, not escapes, so an
                // unescaped comma in ORG comes back escaped: compare meaning.
                XCTAssertEqual(VCardText.components(x.value, separator: sep),
                               VCardText.components(y.value, separator: sep),
                               file: file, line: line)
            } else {
                XCTAssertEqual(x.value, y.value, file: file, line: line)
            }
            let xs = normalized(x.parameters, normalizeVersion: normalizeVersion)
            let ys = normalized(y.parameters, normalizeVersion: normalizeVersion)
            XCTAssertEqual(xs, ys, "parameters differ for \(x.name)", file: file, line: line)
        }
    }

    /// Sorts parameters for comparison, optionally dropping the
    /// `PREF`/`TYPE=PREF` parameter that a version conversion rewrites.
    private func normalized(_ params: [Parameter],
                             normalizeVersion: Bool) -> [Parameter] {
        let filtered = normalizeVersion
            ? params.filter { !($0.name == "PREF") && !($0.name == "TYPE" && $0.value == "PREF") }
            : params
        return filtered.sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
    }

    /// text -> serialize (same version) -> text: property sequence stable.
    private func roundTripText(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard(text: first.serialize())
        assertSameProperties(first.properties, second.properties)
    }

    /// text -> jCard -> text: property sequence stable (4.0 only).
    private func roundTripJCard(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard.parseJCard(first.serializeJCard())
        assertSameProperties(first.properties, second.properties, byComponents: true)
    }

    /// text -> xCard -> text: property sequence stable (4.0 only).
    private func roundTripXCard(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard.parseXCard(first.serializeXCard())
        assertSameProperties(first.properties, second.properties, byComponents: true)
    }

    /// 4.0 -> 3.0 text -> 4.0: the property sequence must survive the
    /// version conversion. The conversion legitimately rewrites `VERSION`
    /// and the `PREF` parameter (a 4.0 `PREF=n` becomes a 3.0 `TYPE=PREF`
    /// label), so the oracle compares everything else and normalizes those
    /// two differences.
    private func roundTripVersion(_ text: String) throws {
        let first = try VCard(text: text)
        let as30 = first.serialize(version: .v3_0)
        let back = try VCard(text: as30)
        assertSameProperties(first.properties, back.properties,
                             normalizeVersion: true, byComponents: true)
    }

    func testCorpusParsesConvertsAndRoundTrips() throws {
        for entry in corpus {
            // Parse.
            let card = try VCard(text: entry.text)
            // Round-trip through text (same version).
            try roundTripText(entry.text)
            if entry.isV4 {
                // Convert to jCard and xCard and round-trip.
                try roundTripJCard(entry.text)
                try roundTripXCard(entry.text)
                // Convert to 3.0 and back.
                try roundTripVersion(entry.text)
            }
            // The card must be non-empty.
            XCTAssertFalse(card.properties.isEmpty, "\(entry.name) parsed to zero properties")
        }
    }

    func testCorpusSize() {
        XCTAssertGreaterThanOrEqual(corpus.count, 20,
                                    "corpus must have at least 20 exports")
    }
}
