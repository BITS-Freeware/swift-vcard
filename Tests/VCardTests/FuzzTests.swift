import XCTest
@testable import VCard

/// Seeded mutation fuzzing of every parser. A trap kills the test process,
/// so a failure is narrowed down by seed (`VCARD_FUZZ_START`, `VCARD_FUZZ_CASES`).
final class FuzzTests: XCTestCase {
    private struct Rng {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
    }

    private static let seeds: [String] = {
        let t21 = "BEGIN:VCARD\r\nVERSION:2.1\r\nN:Smith;John;;;\r\nFN:John\r\n"
            + "NOTE;ENCODING=QUOTED-PRINTABLE;CHARSET=UTF-8:caf=C3=A9 =\r\nmore=3D\r\n"
            + "PHOTO;ENCODING=BASE64;TYPE=JPEG:QUJDQQ==\r\n \r\nTEL:555\r\nEND:VCARD\r\n"
        let t30 = "BEGIN:VCARD\r\nVERSION:3.0\r\nN:Smith\\;Jones;John;A\\,B,C;Dr.;\r\n"
            + "FN:John\r\nADR;TYPE=HOME,\"W;K\":;;1 Main\\; St;City;ST;123;US\r\n"
            + "ORG:Acme\\, Inc.;R&D\r\nCATEGORIES:a,b\\,c\r\nNICKNAME:x,y\r\nGEO:37.38;-122.08\r\n"
            + "NOTE;X-A=\"^'q^n\":line\\nbreak\r\nBDAY:19850412\r\nEND:VCARD\r\n"
        let t40 = "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:Alice\r\nN:Alice;;;;\r\nGENDER:F;text\r\n"
            + "GEO:geo:37.38,-122.08\r\nTEL;VALUE=uri;PREF=1:tel:+1-555\r\nREV:20240101T000000Z\r\n"
            + "ANNIVERSARY:--0203\r\nX-NUM;VALUE=integer:12\r\nEND:VCARD\r\n"
        var all = [t21, t30, t40]
        for text in [t30, t40] {
            if let card = try? VCard(text: text) {
                all.append(card.serializeJCard())
                all.append(card.serializeXCard())
            }
        }
        all.append("[\"vcard\",[[\"x-i\",{},\"integer\",1],[\"x-f\",{},\"float\",1.5],[\"x-b\",{},\"boolean\",true]]]")
        return all
    }()

    private static let oddPieces = [
        "\u{FEFF}", "\u{0301}", "\u{0663}", "\u{FF11}", "\u{2028}", "\u{0000}", "\u{200D}",
        "\u{1F468}\u{200D}\u{1F469}", "\u{FFFD}", "9999999999999999999999", "1e999", "-0",
        "\\", "\"", "=", ";", ":", "<", "&#x110000;", "&#xD800;", "&#0;", "[", "{", "]",
    ]

    private func mutate(_ input: String, _ rng: inout Rng) -> String {
        var bytes = Array(input.utf8)
        for _ in 0..<(1 + rng.below(4)) {
            switch rng.below(7) {
            case 0 where !bytes.isEmpty:
                bytes[rng.below(bytes.count)] ^= UInt8(1 << rng.below(8))
            case 1 where !bytes.isEmpty:
                bytes.removeSubrange(rng.below(bytes.count)...)
            case 2 where bytes.count > 2:
                let a = rng.below(bytes.count), b = rng.below(bytes.count)
                let chunk = Array(bytes[min(a, b)...max(a, b)])
                bytes.insert(contentsOf: chunk + chunk, at: rng.below(bytes.count))
            case 3:
                let piece = Array(Self.oddPieces[rng.below(Self.oddPieces.count)].utf8)
                bytes.insert(contentsOf: piece, at: rng.below(bytes.count + 1))
            case 4:
                let open = ["<a>", "[", "{\"a\":"][rng.below(3)]
                let depth = [10, 300, 5000][rng.below(3)]
                bytes.insert(contentsOf: Array(String(repeating: open, count: depth).utf8),
                             at: rng.below(bytes.count + 1))
            case 5 where !bytes.isEmpty:
                bytes.remove(at: rng.below(bytes.count))
            default:
                bytes.insert(UInt8(rng.below(256)), at: rng.below(bytes.count + 1))
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func exercise(_ card: VCard) {
        _ = card.validate()
        for version in [VCardVersion.v2_1, .v3_0, .v4_0] {
            // Strict mode may refuse a card that 2.1 cannot represent;
            // lenient mode must always write something.
            _ = try? card.serialize(version: version)
            if let text = try? card.serialize(version: version, mode: .lenient) {
                _ = try? VCard(text: text)
            } else {
                XCTFail("lenient serialization threw")
            }
        }
        _ = card.serializeJCard()
        _ = card.serializeXCard()
        for property in card.properties {
            _ = property.structuredName
            _ = property.structuredAddress
            _ = property.types
        }
    }

    func testMutatedInputsNeverTrap() {
        let env = ProcessInfo.processInfo.environment
        let start = Int(env["VCARD_FUZZ_START"] ?? "") ?? 0
        let cases = Int(env["VCARD_FUZZ_CASES"] ?? "") ?? 200
        for seed in start..<(start + cases) {
            var rng = Rng(state: UInt64(seed) &* 7919 &+ 13)
            let input = mutate(Self.seeds[rng.below(Self.seeds.count)], &rng)
            if env["VCARD_FUZZ_TRACE"] != nil { print("fuzz seed \(seed)") }
            if let card = try? VCard(text: input) { exercise(card) }
            _ = try? VCard.parseAll(text: input)
            if let card = try? VCard.parseJCard(input) { exercise(card) }
            if let card = try? VCard.parseXCard(input) { exercise(card) }
        }
    }
}
