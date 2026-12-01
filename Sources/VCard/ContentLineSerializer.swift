import Foundation

/// Serializes content lines back to raw vCard text.
public struct ContentLineSerializer: Sendable {
    public init() {}

    /// Serializes content lines to raw text.
    ///
    /// - Parameter lines: the content lines to write.
    /// - Parameter version: the vCard version to write.
    /// - Returns: the raw text using CRLF line breaks.
    public func serialize(_ lines: [ContentLine], version: VCardVersion) -> String {
        var out = ""
        for line in lines {
            out += serializeLine(line, version: version)
            out += "\r\n"
        }
        return out
    }

    private func serializeLine(_ line: ContentLine, version: VCardVersion) -> String {
        var head = line.fullName
        if !line.parameters.isEmpty {
            head += parametersString(line.parameters, version: version)
        }
        let value = version == .v2_1
            ? encodeQuotedPrintable(line.value, charset: line.parameters)
            : escape30(line.value)
        return fold(head + ":" + value)
    }

    /// Splits a line longer than 75 octets into folded lines.
    ///
    /// A continuation line begins with a single space. The split is done on
    /// octet boundaries so multi-byte characters are never broken.
    private func fold(_ line: String) -> String {
        let limit = 75
        var out = ""
        var current = ""
        var currentOctets = 0
        var first = true
        for character in line {
            let octets = character.unicodeScalars.reduce(0) { $0 + $1.utf8.count }
            // A continuation line starts with one space, so the budget for
            // content is one octet smaller.
            let budget = first ? limit : limit - 1
            if !current.isEmpty, currentOctets + octets > budget {
                out += current + "\r\n "
                current = ""
                currentOctets = 0
                first = false
            }
            current.unicodeScalars.append(contentsOf: character.unicodeScalars)
            currentOctets += octets
        }
        if !current.isEmpty { out += current }
        return out
    }

    private func parametersString(_ parameters: [Parameter], version: VCardVersion) -> String {
        var s = ""
        for p in parameters {
            s += ";"
            if let value = p.value {
                s += p.name + "="
                if version.quotedParameterValues {
                    s += "\"" + value + "\""
                } else {
                    s += value
                }
            } else {
                s += p.name
            }
        }
        return s
    }

    /// Adds 3.0/4.0 backslash escapes.
    private func escape30(_ value: String) -> String {
        var result = ""
        for ch in value {
            switch ch {
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case ",": result += "\\,"
            case ";": result += "\\;"
            default: result.append(ch)
            }
        }
        return result
    }

    /// Encodes a 2.1 value as quoted-printable using its CHARSET parameter.
    private func encodeQuotedPrintable(_ value: String, charset: [Parameter]) -> String {
        let encoding = charsetEncoding(charset)
        let bytes = Array(value.data(using: encoding) ?? Data())
        var out = ""
        for b in bytes {
            if b == 61 { // "="
                out += "=3D"
            } else if b >= 33 && b <= 126, b != 61 {
                out.unicodeScalars.append(UnicodeScalar(b))
            } else {
                out += String(format: "=%02X", b)
            }
        }
        return out
    }

    private func charsetEncoding(_ parameters: [Parameter]) -> String.Encoding {
        guard let name = parameters.first(where: { $0.name == "CHARSET" })?.value else {
            return .ascii
        }
        switch name.uppercased() {
        case "US-ASCII", "ASCII": return .ascii
        case "UTF-8": return .utf8
        case "ISO-8859-1", "LATIN1", "LATIN-1": return .isoLatin1
        default: return .utf8
        }
    }
}
