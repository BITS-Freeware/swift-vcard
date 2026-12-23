import XCTest
@testable import VCard

/// What the versions write in different ways.
final class VersionConversionTests: XCTestCase {
    /// Reads one line in one version and writes it in another.
    private func convert(_ line: String, _ source: VCardVersion, _ target: VCardVersion) throws -> String {
        let card = try VCard(text: "BEGIN:VCARD\r\nVERSION:\(source.versionString)\r\n\(line)\r\nEND:VCARD\r\n")
        let lines = card.serialize(version: target).replacingOccurrences(of: "\r\n ", with: "").components(separatedBy: "\r\n")
        return lines.dropFirst(2).dropLast(2).joined(separator: "\n")
    }

    func testTo40() throws {
        for (source, line, expected) in [
            (.v3_0, "PHOTO;ENCODING=b;TYPE=JPEG:QUJD", "PHOTO:data:image/jpeg;base64,QUJD"),
            (.v3_0, "PHOTO;TYPE=image/png;ENCODING=B:QUJD", "PHOTO:data:image/png;base64,QUJD"),
            (.v3_0, "PHOTO;ENCODING=b:QUJD", "PHOTO:data:application/octet-stream;base64,QUJD"),
            (.v2_1, "PHOTO;JPEG;BASE64:QUJD", "PHOTO:data:image/jpeg;base64,QUJD"),
            (.v2_1, "SOUND;WAVE;ENCODING=BASE64:QUJD", "SOUND:data:audio/wav;base64,QUJD"),
            (.v3_0, "KEY;TYPE=PGP,home;ENCODING=b:QUJD", "KEY;TYPE=home:data:application/pgp-keys;base64,QUJD"),
            (.v3_0, "LOGO;VALUE=uri;TYPE=GIF:http://example.com/a,b",
             "LOGO;VALUE=uri;MEDIATYPE=image/gif:http://example.com/a,b"),
            (.v2_1, "LOGO;VALUE=URL;GIF:http://example.com/a", "LOGO;VALUE=uri;MEDIATYPE=image/gif:http://example.com/a"),
            (.v3_0, "GEO:37.386013;-122.082932", "GEO:geo:37.386013,-122.082932"),
            (.v3_0, "TZ:-05:00", "TZ;VALUE=utc-offset:-0500"),
            (.v3_0, "TZ;VALUE=text:-05:00; EST; Raleigh", #"TZ;VALUE=text:-05:00\; EST\; Raleigh"#),
            (.v3_0, "BDAY:1996-04-15", "BDAY:19960415"),
            (.v3_0, "BDAY;VALUE=date-time:1953-10-15T23:10:00Z", "BDAY;VALUE=date-time:19531015T231000Z"),
            (.v3_0, "REV:1995-10-31T22:27:10-06:00", "REV:19951031T222710-0600"),
            (.v3_0, "TEL;TYPE=PREF:5", "TEL;PREF=1:5"),
            (.v3_0, "TEL;TYPE=home;TYPE=pref:5", "TEL;TYPE=home;PREF=1:5"),
            (.v2_1, "TEL;HOME;VOICE:5", "TEL;TYPE=HOME,VOICE:5"),
            (.v2_1, "NOTE;ENCODING=QUOTED-PRINTABLE;CHARSET=UTF-8:a=0D=0Ab", #"NOTE:a\nb"#),
            (.v2_1, #"ADR;HOME:;;1 Main St, Apt\; 2;City;ST;1;US"#, #"ADR;TYPE=HOME:;;1 Main St\, Apt\; 2;City;ST;1;US"#),
        ] as [(VCardVersion, String, String)] {
            XCTAssertEqual(try convert(line, source, .v4_0), expected)
        }
    }

    func testFrom40() throws {
        for (target, line, expected) in [
            (.v3_0, "PHOTO:data:image/jpeg;base64,QUJD", "PHOTO;ENCODING=b;TYPE=JPEG:QUJD"),
            (.v2_1, "PHOTO:data:image/png;base64,QUJD", "PHOTO;ENCODING=BASE64;TYPE=PNG:QUJD"),
            (.v3_0, "PHOTO:http://example.com/a", "PHOTO;VALUE=uri:http://example.com/a"),
            (.v2_1, "PHOTO:http://example.com/a", "PHOTO;VALUE=URL:http://example.com/a"),
            (.v3_0, "PHOTO:data:text/plain,a", "PHOTO;VALUE=uri:data:text/plain,a"),
            (.v3_0, "GEO:geo:37.386013,-122.082932;u=35", "GEO:37.386013;-122.082932"),
            (.v3_0, "TZ;VALUE=utc-offset:-0500", "TZ:-05:00"),
            (.v3_0, "TEL;PREF=1:5", "TEL;TYPE=PREF:5"),
            (.v2_1, #"ADR:;;1 Main St\, Apt\; 2;City;ST;1;US"#, #"ADR:;;1 Main St, Apt\; 2;City;ST;1;US"#),
            (.v2_1, #"NOTE:a\, b"#, "NOTE:a, b"),
        ] as [(VCardVersion, String, String)] {
            XCTAssertEqual(try convert(line, .v4_0, target), expected)
        }
        XCTAssertEqual(try convert("PHOTO;VALUE=URL:http://example.com/a", .v2_1, .v3_0), "PHOTO;VALUE=uri:http://example.com/a")
        XCTAssertEqual(try convert("PHOTO;BASE64;GIF:QUJD", .v2_1, .v3_0), "PHOTO;ENCODING=b;TYPE=GIF:QUJD")
        XCTAssertEqual(try convert("PHOTO;TYPE=GIF;ENCODING=b:QUJD", .v3_0, .v2_1), "PHOTO;TYPE=GIF;ENCODING=BASE64:QUJD")
    }

    /// The same version never changes a line.
    func testSameVersion() throws {
        for (version, line) in [
            (.v2_1, "PHOTO;JPEG;BASE64:QUJD"), (.v2_1, "TEL;HOME;PREF:5"), (.v3_0, "BDAY:1996-04-15"), (.v3_0, "TZ:-05:00"),
            (.v4_0, "TZ:-0500"), (.v4_0, "TEL;TYPE=pref:5"),
        ] as [(VCardVersion, String)] {
            XCTAssertEqual(try convert(line, version, version), line)
        }
    }
}
