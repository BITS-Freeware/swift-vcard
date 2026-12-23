import XCTest
@testable import VCard

/// Round-trip helpers for `InteropCorpusTests`.
extension InteropCorpusTests {

    /// Compares two property sequences, treating each property's parameters
    /// as an unordered set. When `normalizeVersion` is true, the `VERSION`
    /// value and the `PREF`/`TYPE=PREF` parameter difference are ignored,
    /// because a version conversion legitimately rewrites both.
    func assertSameProperties(_ a: [VCardProperty], _ b: [VCardProperty],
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
            } else if byComponents {
                // jCard and xCard carry components, not escapes, so an
                // unescaped comma in ORG comes back escaped: compare meaning.
                XCTAssertEqual(x.components, y.components, file: file, line: line)
            } else {
                XCTAssertEqual(x.value, y.value, file: file, line: line)
            }
            var x = x
            if byComponents, x.name == "TZ", y.valueType == "utc-offset", x.valueType == nil {
                // jCard and xCard say that an offset is one.
                x = VCardProperty(group: x.group, name: x.name,
                             parameters: x.parameters + [VCardParameter(name: "VALUE", value: "utc-offset")], value: x.value)
            }
            let xs = normalized(x.parameters, normalizeVersion: normalizeVersion)
            let ys = normalized(y.parameters, normalizeVersion: normalizeVersion)
            XCTAssertEqual(xs, ys, "parameters differ for \(x.name)", file: file, line: line)
        }
    }

    /// Sorts parameters for comparison, optionally dropping the
    /// `PREF`/`TYPE=PREF` parameter that a version conversion rewrites.
    func normalized(_ params: [VCardParameter],
                    normalizeVersion: Bool) -> [VCardParameter] {
        let filtered = normalizeVersion
            ? params.filter { !($0.name == "PREF") && !($0.name == "TYPE" && $0.value == "PREF") }
            : params
        return filtered.sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
    }

    /// text -> serialize (same version) -> text: property sequence stable.
    func roundTripText(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard(text: first.serialize())
        assertSameProperties(first.properties, second.properties)
    }

    /// text -> jCard -> text: property sequence stable (4.0 only).
    func roundTripJCard(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard.parseJCard(first.serializeJCard())
        assertSameProperties(first.properties, second.properties, byComponents: true)
    }

    /// text -> xCard -> text: property sequence stable (4.0 only).
    func roundTripXCard(_ text: String) throws {
        let first = try VCard(text: text)
        let second = try VCard.parseXCard(first.serializeXCard())
        assertSameProperties(first.properties, second.properties, byComponents: true)
    }

    /// 4.0 -> 3.0 text -> 4.0: the property sequence must survive the
    /// version conversion. The conversion legitimately rewrites `VERSION`
    /// and the `PREF` parameter (a 4.0 `PREF=n` becomes a 3.0 `TYPE=PREF`
    /// label), so the oracle compares everything else and normalizes those
    /// two differences.
    func roundTripVersion(_ text: String) throws {
        let first = try VCard(text: text)
        let as30 = first.serialize(version: .v3_0)
        let back = try VCard(text: as30)
        assertSameProperties(first.properties, back.properties,
                             normalizeVersion: true, byComponents: true)
    }
}
