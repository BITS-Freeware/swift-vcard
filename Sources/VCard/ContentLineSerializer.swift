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
    /// A text value is escaped here. Every other value is written as it is
    /// stored, because the parser keeps it as it is written (see
    /// `VCardProperty.value`).
    ///
    /// For 2.1, a value is quoted-printable encoded when it needs it (or
    /// already declares `ENCODING=QUOTED-PRINTABLE`); in that case the
    /// `ENCODING` parameter is added when missing, and `CHARSET=UTF-8` is
    /// added when the value is not US-ASCII and no usable charset was given.
    ///
    /// No text can add a line or change the structure of one. What a version
    /// has no way to write is left out or replaced: a control character in a
    /// value is left out, a character that can't be in a name becomes a `-`,
    /// and in a 2.1 parameter value a `;`, `:` or line break becomes a space.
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
    /// - Throws: `VCardSerializationError.unrepresentable`.
    public func serializeStrict(_ lines: [ContentLine], version: VCardVersion) throws -> String {
        for line in lines {
            for name in [line.group, line.name].compactMap({ $0 }) + line.parameters.map(\.name)
            where NameText.safe(name) != name || name.isEmpty {
                throw VCardSerializationError.unrepresentable("\"\(name)\" can't be a name in a vCard")
            }
            for parameter in line.parameters {
                guard let value = parameter.value else { continue }
                if version == .v2_1, value.unicodeScalars.contains(where: { ";:\r\n".unicodeScalars.contains($0) }) {
                    throw VCardSerializationError.unrepresentable(
                        "\(line.fullName) parameter \(parameter.name) has a ';', ':' or line break, "
                            + "which vCard 2.1 cannot write")
                }
                if NameText.hasControlCharacter(value) {
                    throw VCardSerializationError.unrepresentable(
                        "\(line.fullName) parameter \(parameter.name) has a control character")
                }
            }
            // Quoted-printable text can have any character.
            if version != .v2_1, NameText.hasControlCharacter(line.value) {
                throw VCardSerializationError.unrepresentable("\(line.fullName) has a control character")
            }
        }
        return serialize(lines, version: version)
    }

    private func serializeLine(_ line: ContentLine, version: VCardVersion) -> String {
        var head = line.group.map { NameText.safe($0) + "." } ?? ""
        head += NameText.safe(line.name)
        let form = ValueForm(propertyName: line.name, valueParameter: line.parameterValue("VALUE"))
        guard version == .v2_1 else {
            let value = form == .text ? VCardText.escape(line.value) : VCardText.escapeLineBreaks(line.value)
            head += parametersString(line.parameters, version: version)
            return fold(head + ":" + NameText.withoutControlCharacters(value))
        }
        let text = form == .structured ? VCardText.componentsToV21(line.value) : line.value
        let (value, parameters) = encodeV21(text, parameters: line.parameters)
        head += parametersString(parameters, version: version) + ":"
        if parameters.contains(where: QuotedPrintable.isDeclared) { return QuotedPrintable.fold(head: head, value: value) }
        return fold(head + value)
    }

    /// Splits a line longer than 75 octets into folded lines.
    ///
    /// A continuation line begins with a single space. The split is done on
    /// unicode scalar boundaries, so multi-byte characters are never broken
    /// and a grapheme cluster longer than the limit can still be folded.
    private func fold(_ line: String) -> String {
        guard line.utf8.count > 75 else { return line }
        let bytes = Array(line.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + bytes.count / 70 * 3 + 3)
        var start = 0
        while start < bytes.count {
            // The space of a continuation line counts too.
            var end = min(start + (start == 0 ? 75 : 74), bytes.count)
            while end < bytes.count, bytes[end] & 0xC0 == 0x80 { end -= 1 }
            if start > 0 { out += [0x0D, 0x0A, 0x20] }
            out += bytes[start..<end]
            start = end
        }
        return String(decoding: out, as: UTF8.self)
    }

    private func parametersString(_ parameters: [VCardParameter], version: VCardVersion) -> String {
        var out = ""
        for parameter in parameters {
            out += ";" + NameText.safe(parameter.name)
            guard let value = parameter.value else { continue }
            out += "="
            if version.quotedParameterValues {
                let encoded = NameText.withoutControlCharacters(ParameterEscaping.encode(value))
                let needsQuotes = ParameterEscaping.needsQuotes(value, parameterName: parameter.name)
                out += needsQuotes ? "\"" + encoded + "\"" : encoded
            } else {
                out += NameText.withoutControlCharacters(Self.parameterValueV21(value))
            }
        }
        return out
    }

    /// A 2.1 parameter value. 2.1 has no way to quote or escape one, so a
    /// `;` or `:` (which would end the value) and a line break (which would
    /// end the line) are written as a space; a CR before a LF is dropped.
    private static func parameterValueV21(_ value: String) -> String {
        var out = String.UnicodeScalarView()
        var afterCR = false
        for scalar in value.unicodeScalars {
            defer { afterCR = scalar == "\r" }
            switch scalar {
            case "\n" where afterCR: continue
            case ";", ":", "\r", "\n": out.append(" ")
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    /// Encodes a 2.1 value, returning the text to write and the parameters
    /// to write with it.
    private func encodeV21(_ value: String, parameters: [VCardParameter]) -> (String, [VCardParameter]) {
        let isEncoded = parameters.contains(where: QuotedPrintable.isDeclared)
        if !isEncoded {
            let isBase64 = parameters.contains { $0.name == "ENCODING" || $0.name == "BASE64" }
            let isPlain = value.utf8.allSatisfy { (0x20...0x7E).contains($0) && $0 != 0x3D } && value.utf8.last != 0x20
            // White-space folding would put a space into a long text, for
            // readers that keep the one at the start of a line, so a long
            // text gets the soft line breaks of quoted-printable.
            if isBase64 { return (NameText.withoutControlCharacters(VCardText.escapeLineBreaks(value)), parameters) }
            if isPlain, value.utf8.count <= 60 { return (value, parameters) }
        }
        var parameters = parameters
        if !isEncoded { parameters.append(VCardParameter(name: "ENCODING", value: "QUOTED-PRINTABLE")) }
        if let encoded = QuotedPrintable.encode(value, charset: parameters.value(named: "CHARSET")) {
            return (encoded, parameters)
        }
        // The declared charset cannot hold the value, or is not known.
        parameters.removeAll { $0.name == "CHARSET" }
        parameters.insert(VCardParameter(name: "CHARSET", value: "UTF-8"), at: max(parameters.count - 1, 0))
        return (QuotedPrintable.encode(value, charset: "UTF-8") ?? "", parameters)
    }
}

/// The characters that a line can have in it.
enum NameText {
    /// A group, property, or parameter name with a `-` for every character
    /// that would end the name or can't be in one.
    static func safe(_ name: String) -> String {
        guard !name.utf8.allSatisfy(isSafe) else { return name }
        return String(decoding: name.unicodeScalars.map { $0.isASCII && isSafe(UInt8($0.value)) ? UInt8($0.value) : 0x2D },
                      as: UTF8.self)
    }

    private static func isSafe(_ byte: UInt8) -> Bool {
        (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
            || byte == 0x2D || byte == 0x5F
    }

    /// Whether there is a control character other than a tab or a line break.
    static func hasControlCharacter(_ text: String) -> Bool {
        text.utf8.contains { ($0 < 0x20 && $0 != 0x09 && $0 != 0x0A && $0 != 0x0D) || $0 == 0x7F }
    }

    static func withoutControlCharacters(_ text: String) -> String {
        guard hasControlCharacter(text) else { return text }
        return String(decoding: text.utf8.filter { $0 >= 0x20 && $0 != 0x7F || $0 == 0x09 || $0 == 0x0A || $0 == 0x0D },
                      as: UTF8.self)
    }
}
