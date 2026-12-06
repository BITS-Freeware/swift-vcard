import Foundation

/// Thrown by the strict serializers when a card holds text that the target
/// vCard version cannot represent.
public enum VCardSerializationError: Error, Equatable {
    case unrepresentable(String)
}

/// Serializes content lines back to raw vCard text.
public struct ContentLineSerializer: Sendable {
    public init() {}

    /// Serializes content lines to raw text.
    ///
    /// Values of the structured properties (`N`, `ADR`, `ORG`, `GENDER`,
    /// `GEO`, `CATEGORIES`, `NICKNAME`) are written as stored, because the
    /// parser keeps them in escaped form. Every other 3.0/4.0 value is
    /// escaped here.
    ///
    /// For 2.1, a value is quoted-printable encoded when it needs it (or
    /// already declares `ENCODING=QUOTED-PRINTABLE`); in that case the
    /// `ENCODING` parameter is added when missing, and `CHARSET=UTF-8` is
    /// added when the value is not US-ASCII and no usable charset was given.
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

    /// Serializes content lines to raw text like `serialize(_:version:)`,
    /// but throws instead of changing text that `version` cannot represent.
    ///
    /// Today that is only a vCard 2.1 parameter value holding `;`, `:` or a
    /// line break: 2.1 cannot quote or escape one, so `serialize(_:version:)`
    /// writes those characters as spaces.
    ///
    /// - Throws: `VCardSerializationError.unrepresentable`.
    public func serializeStrict(_ lines: [ContentLine], version: VCardVersion) throws -> String {
        if version == .v2_1 {
            for line in lines {
                for p in line.parameters {
                    if let value = p.value, value.unicodeScalars.contains(where: Self.isUnrepresentableIn21) {
                        throw VCardSerializationError.unrepresentable(
                            "\(line.fullName) parameter \(p.name) has a ';', ':' or line break, "
                                + "which vCard 2.1 cannot write")
                    }
                }
            }
        }
        return serialize(lines, version: version)
    }

    private static func isUnrepresentableIn21(_ scalar: Unicode.Scalar) -> Bool {
        scalar == ";" || scalar == ":" || scalar == "\r" || scalar == "\n"
    }

    private func serializeLine(_ line: ContentLine, version: VCardVersion) -> String {
        var parameters = line.parameters
        let value: String
        if version == .v2_1 {
            (value, parameters) = encodeValue21(line.value, parameters: parameters)
        } else if VCardText.isStructuredProperty(line.name) {
            value = VCardText.escapeLineBreaks(line.value)
        } else {
            value = VCardText.escape(line.value)
        }
        var head = line.fullName
        if !parameters.isEmpty {
            head += parametersString(parameters, version: version)
        }
        if version == .v2_1, parameters.contains(where: ContentLineParser.isQuotedPrintableParameter) {
            return foldQuotedPrintable(head: head + ":", value: value)
        }
        return fold(head + ":" + value)
    }

    /// Breaks a quoted-printable line with `=` soft line breaks, never inside
    /// an `=XX` escape. White-space folding would corrupt such a value,
    /// because a continuation line is read back without its first white
    /// space character and a line ending in `=` would be read as a soft
    /// break. A space that would start a continuation line is written as `=20`.
    private func foldQuotedPrintable(head: String, value: String) -> String {
        let limit = 75
        var out = head
        var lineLength = head.utf8.count
        var tokens: [String] = []
        var rest = Substring(value)
        while let first = rest.first {
            if first == "=", rest.count >= 3 {
                tokens.append(String(rest.prefix(3)))
                rest = rest.dropFirst(3)
            } else {
                tokens.append(String(first))
                rest = rest.dropFirst()
            }
        }
        for var token in tokens {
            // Leave room for the "=" that ends a broken line.
            if lineLength + token.utf8.count > limit - 1 {
                out += "=\r\n"
                lineLength = 0
            }
            if lineLength == 0, token == " " || token == "\t" {
                token = token == " " ? "=20" : "=09"
            }
            out += token
            lineLength += token.utf8.count
        }
        return out
    }

    /// Splits a line longer than 75 octets into folded lines.
    ///
    /// A continuation line begins with a single space. The split is done on
    /// unicode scalar boundaries, so multi-byte characters are never broken
    /// and a grapheme cluster longer than the limit can still be folded.
    private func fold(_ line: String) -> String {
        let limit = 75
        var out = ""
        var current = String.UnicodeScalarView()
        var currentOctets = 0
        var first = true
        for scalar in line.unicodeScalars {
            let octets = scalar.utf8.count
            // A continuation line starts with one space, so the budget for
            // content is one octet smaller.
            let budget = first ? limit : limit - 1
            if !current.isEmpty, currentOctets + octets > budget {
                out += String(current) + "\r\n "
                current = String.UnicodeScalarView()
                currentOctets = 0
                first = false
            }
            current.append(scalar)
            currentOctets += octets
        }
        if !current.isEmpty { out += String(current) }
        return out
    }

    private func parametersString(_ parameters: [Parameter], version: VCardVersion) -> String {
        var s = ""
        for p in parameters {
            s += ";"
            guard let value = p.value else {
                s += p.name
                continue
            }
            s += p.name + "="
            if version.quotedParameterValues {
                let encoded = ParameterEscaping.encode(value)
                if ParameterEscaping.needsQuotes(value, parameterName: p.name) {
                    s += "\"" + encoded + "\""
                } else {
                    s += encoded
                }
            } else {
                s += Self.parameterValue21(value)
            }
        }
        return s
    }

    /// A 2.1 parameter value. 2.1 has no way to quote or escape one, so a
    /// `;` or `:` (which would end the value) and a line break (which would
    /// end the line) are written as a space; a CR before a LF is dropped.
    /// `serializeStrict` throws instead.
    private static func parameterValue21(_ value: String) -> String {
        var out = String.UnicodeScalarView()
        var scalars = value.unicodeScalars.makeIterator()
        var pending = scalars.next()
        while let scalar = pending {
            pending = scalars.next()
            switch scalar {
            case "\r" where pending == "\n": continue
            case ";", ":", "\r", "\n": out.append(" ")
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    // MARK: - 2.1 values

    /// Encodes a 2.1 value, returning the text to write and the parameters
    /// to write with it.
    private func encodeValue21(_ value: String, parameters: [Parameter]) -> (String, [Parameter]) {
        var parameters = parameters
        let declaresOtherEncoding = parameters.contains { p in
            p.name.uppercased() == "ENCODING" && !Self.isQuotedPrintable(p)
        }
        if declaresOtherEncoding { return (value, parameters) }
        let declaresQP = parameters.contains(where: Self.isQuotedPrintable)
        let needsQP = value.unicodeScalars.contains { $0.value < 0x20 || $0.value > 0x7E || $0 == "=" }
            || value.hasSuffix(" ")
        guard declaresQP || needsQP else { return (value, parameters) }

        var encoding = charsetEncoding(parameters)
        if value.data(using: encoding) == nil {
            // The declared charset cannot hold the value: switch to UTF-8.
            encoding = .utf8
            parameters.removeAll { $0.name.uppercased() == "CHARSET" }
            parameters.append(Parameter(name: "CHARSET", value: "UTF-8"))
        }
        if !declaresQP {
            parameters.append(Parameter(name: "ENCODING", value: "QUOTED-PRINTABLE"))
        }
        return (quotedPrintable(value, encoding: encoding), parameters)
    }

    private static func isQuotedPrintable(_ parameter: Parameter) -> Bool {
        ContentLineParser.isQuotedPrintableParameter(parameter)
    }

    /// Encodes a value as quoted-printable bytes in the given encoding.
    private func quotedPrintable(_ value: String, encoding: String.Encoding) -> String {
        let bytes = Array(value.data(using: encoding) ?? Data())
        var out = ""
        for b in bytes {
            if b >= 33 && b <= 126 && b != 61 {
                out.unicodeScalars.append(UnicodeScalar(b))
            } else if b == 32 {
                out += " "
            } else {
                out += String(format: "=%02X", b)
            }
        }
        // A trailing space would be lost on transport: encode it.
        if out.hasSuffix(" ") {
            out = String(out.dropLast()) + "=20"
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
