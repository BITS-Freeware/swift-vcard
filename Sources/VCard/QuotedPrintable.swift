import Foundation

/// The quoted-printable encoding and the charsets of vCard 2.1.
enum QuotedPrintable {
    /// Whether a parameter says that the value is quoted-printable, as
    /// `ENCODING=QUOTED-PRINTABLE` or as the bare label.
    static func isDeclared(by parameter: VCardParameter) -> Bool {
        if parameter.name == "ENCODING" { return parameter.value?.uppercased() == "QUOTED-PRINTABLE" }
        return parameter.name == "QUOTED-PRINTABLE" && parameter.value == nil
    }

    /// Decodes a value to text. Bytes that are not in the charset are read as
    /// UTF-8, which is what most writers of a wrong or missing `CHARSET` use.
    static func decode(_ value: String, charset: String?) -> String {
        let input = Array(value.utf8)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(input.count)
        var i = 0
        while i < input.count {
            if input[i] == 0x3D, i + 2 < input.count, let high = hexDigit(input[i + 1]), let low = hexDigit(input[i + 2]) {
                bytes.append(high << 4 | low)
                i += 3
            } else {
                bytes.append(input[i])
                i += 1
            }
        }
        if bytes.allSatisfy({ $0 < 0x80 }), charset == nil { return String(decoding: bytes, as: UTF8.self) }
        guard let encoding = encoding(charset), encoding != .ascii, encoding != .utf8 else {
            return String(decoding: bytes, as: UTF8.self)
        }
        return String(data: Data(bytes), encoding: encoding) ?? String(decoding: bytes, as: UTF8.self)
    }

    /// Encodes a text, or returns `nil` when the charset can't hold it.
    static func encode(_ value: String, charset: String?) -> String? {
        guard let encoding = encoding(charset), let data = value.data(using: encoding) else { return nil }
        let bytes = [UInt8](data)
        let digits = Array("0123456789ABCDEF".utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        for (i, byte) in bytes.enumerated() {
            // A space at the end would be lost on the way.
            if (0x21...0x7E).contains(byte) && byte != 0x3D || byte == 0x20 && i < bytes.count - 1 {
                out.append(byte)
            } else {
                out += [0x3D, digits[Int(byte >> 4)], digits[Int(byte & 15)]]
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Breaks a quoted-printable line with `=` soft line breaks, never inside
    /// an `=XX` escape. White-space folding would corrupt such a value,
    /// because a continuation line is read back without its first white
    /// space character and a line ending in `=` would be read as a soft
    /// break. A space that would start a continuation line is written as `=20`.
    static func fold(head: String, value: String) -> String {
        let limit = 75
        let bytes = Array(value.utf8)
        var out = Array(head.utf8)
        var lineLength = out.count
        var i = 0
        while i < bytes.count {
            let isEscape = bytes[i] == 0x3D && i + 2 < bytes.count
            var token = bytes[i..<(isEscape ? i + 3 : i + 1)]
            i = token.endIndex
            // Leave room for the "=" that ends a broken line.
            if lineLength + token.count > limit - 1 {
                out += [0x3D, 0x0D, 0x0A]
                lineLength = 0
            }
            if lineLength == 0, token.first == 0x20 { token = [0x3D, 0x32, 0x30] }
            out += token
            lineLength += token.count
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func hexDigit(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }

    /// The encoding of a charset name, or `nil` for one that is not known.
    /// Without a name it is US-ASCII.
    private static func encoding(_ charset: String?) -> String.Encoding? {
        switch charset?.uppercased() {
        case nil, "US-ASCII", "ASCII": return .ascii
        case "UTF-8", "UTF8": return .utf8
        case "ISO-8859-1", "LATIN1", "LATIN-1": return .isoLatin1
        case "ISO-8859-2", "LATIN2", "LATIN-2": return .isoLatin2
        case "WINDOWS-1250", "CP1250": return .windowsCP1250
        case "WINDOWS-1251", "CP1251": return .windowsCP1251
        case "WINDOWS-1252", "CP1252": return .windowsCP1252
        case "WINDOWS-1253", "CP1253": return .windowsCP1253
        case "WINDOWS-1254", "CP1254": return .windowsCP1254
        case "SHIFT_JIS", "SHIFT-JIS", "SJIS": return .shiftJIS
        case "EUC-JP": return .japaneseEUC
        case "ISO-2022-JP": return .iso2022JP
        default: return nil
        }
    }
}
