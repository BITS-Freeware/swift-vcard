import XCTest
@testable import VCard

/// Seeded property checks: random structured and text values must survive
/// writing and reading in every text version, and through jCard and xCard.
/// The generator is a small deterministic PRNG, so a failure names its seed.
final class PropertyRoundTripTests: XCTestCase {

    /// SplitMix64: tiny, deterministic, independent of the platform.
    struct Rng {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    }

    /// Pieces that stress escaping: separators, backslashes, newlines, quotes,
    /// carets, equals signs, spaces, accents, an emoji and a combining mark.
    private static let pieces = [
        "a", "B", "7", "x", " ", ";", ",", "\\", "\n", ":", "\"", "^", "=", "n",
        "\u{00E9}", "\u{1F600}", "\t", "'", "\u{0301}", "@", ".", "-", "/",
    ]

    private func text(_ rng: inout Rng, maxLength: Int = 8) -> String {
        var s = ""
        for _ in 0..<rng.below(maxLength + 1) {
            s += Self.pieces[rng.below(Self.pieces.count)]
        }
        return s
    }

    /// A non-empty list item that survives the list splitter (no edge spaces).
    private func item(_ rng: inout Rng) -> String {
        var s = text(&rng, maxLength: 6)
        s = s.trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? "i" : s
    }

    private func items(_ rng: inout Rng) -> [String] {
        (0..<rng.below(3)).map { _ in item(&rng) }
    }

    private func properties(_ rng: inout Rng, version: VCardVersion) -> [VCardProperty] {
        var result: [VCardProperty] = []
        let name = VCardName(family: text(&rng), given: text(&rng), additional: items(&rng),
                        honorific: items(&rng), suffix: items(&rng))
        result.append(VCardProperty(group: nil, name: "N", parameters: [], value: name.value))
        let adr = VCardAddress(pobox: text(&rng), extended: text(&rng), street: text(&rng),
                          locality: text(&rng), region: text(&rng), postalCode: text(&rng),
                          country: text(&rng))
        result.append(VCardProperty(group: nil, name: "ADR",
                               parameters: [VCardParameter(name: "TYPE", value: "home")], value: adr.value))
        let org = VCardText.join((0..<(1 + rng.below(3))).map { _ in text(&rng) }, separator: ";")
        result.append(VCardProperty(group: nil, name: "ORG", parameters: [], value: org))
        let cats = VCardText.join((0..<(1 + rng.below(3))).map { _ in item(&rng) }, separator: ",")
        result.append(VCardProperty(group: nil, name: "CATEGORIES", parameters: [], value: cats))
        let nick = VCardText.join((0..<(1 + rng.below(3))).map { _ in item(&rng) }, separator: ",")
        result.append(VCardProperty(group: nil, name: "NICKNAME", parameters: [], value: nick))
        if version != .v2_1 {
            let gender = VCardText.join([["M", "F", "O", ""][rng.below(4)], text(&rng)], separator: ";")
            result.append(VCardProperty(group: nil, name: "GENDER", parameters: [], value: gender))
        }
        result.append(VCardProperty(group: nil, name: "NOTE", parameters: [], value: text(&rng, maxLength: 40)))
        result.append(VCardProperty(group: nil, name: "FN", parameters: [], value: text(&rng)))
        return result
    }

    private func card(_ props: [VCardProperty], version: VCardVersion) -> VCard {
        VCard(properties: [VCardProperty(group: nil, name: "VERSION", parameters: [],
                                    value: version.versionString)] + props)
    }

    private func body(_ vcard: VCard) -> [VCardProperty] {
        vcard.properties.filter { $0.name != "VERSION" }
    }

    func testTextRoundTripAllVersions() throws {
        for version in [VCardVersion.v2_1, .v3_0, .v4_0] {
            for seed in 1...150 {
                var rng = Rng(state: UInt64(seed))
                let props = properties(&rng, version: version)
                let original = card(props, version: version)
                let text = original.serialize(version: version)
                let parsed = try VCard(text: text)
                if version == .v2_1 {
                    // 2.1 writing adds ENCODING/CHARSET parameters; compare the data.
                    XCTAssertEqual(body(parsed).map(\.name), props.map(\.name), "seed \(seed)")
                    // 2.1 has no lists inside a component, and a component
                    // that ends in a backslash gets a space after it.
                    let expected = props.map { property -> [String] in
                        guard property.components.count > 1, property.name != "CATEGORIES", property.name != "NICKNAME"
                        else { return property.components }
                        let last = property.components.count - 1
                        return property.components.enumerated().map {
                            $0.offset < last && $0.element.unicodeScalars.last == "\\" ? $0.element + " " : $0.element
                        }
                    }
                    XCTAssertEqual(body(parsed).map(\.components), expected,
                                   "version \(version) seed \(seed)\n\(text)")
                } else {
                    XCTAssertEqual(body(parsed), props, "version \(version) seed \(seed)\n\(text)")
                }
                // Stable: writing what was read gives the same bytes.
                XCTAssertEqual(parsed.serialize(version: version), text,
                               "unstable output, version \(version) seed \(seed)")
            }
        }
    }

    func testStructuredValuesSurviveJCardAndXCard() throws {
        for seed in 1...150 {
            var rng = Rng(state: UInt64(seed) &+ 1000)
            let props = properties(&rng, version: .v4_0)
            let original = card(props, version: .v4_0)
            let viaJ = try VCard.parseJCard(original.serializeJCard())
            let viaX = try VCard.parseXCard(original.serializeXCard())
            for (label, other) in [("jCard", viaJ), ("xCard", viaX)] {
                let got = body(other).filter { $0.name != "VERSION" }
                XCTAssertEqual(got.map(\.name), props.map(\.name), "\(label) seed \(seed)")
                for (a, b) in zip(got, props) {
                    XCTAssertEqual(a.value, b.value, "\(label) \(b.name) seed \(seed)")
                }
            }
        }
    }

    func testParameterValuesRoundTrip() throws {
        for seed in 1...150 {
            var rng = Rng(state: UInt64(seed) &+ 5000)
            let value = text(&rng, maxLength: 12)
            for version in [VCardVersion.v3_0, .v4_0] {
                let props = [VCardProperty(group: nil, name: "NOTE",
                                      parameters: [VCardParameter(name: "X-LABEL", value: value)],
                                      value: "v")]
                let text = card(props, version: version).serialize(version: version)
                let parsed = try VCard(text: text)
                XCTAssertEqual(body(parsed), props, "version \(version) seed \(seed)\n\(text)")
            }
        }
    }
}
