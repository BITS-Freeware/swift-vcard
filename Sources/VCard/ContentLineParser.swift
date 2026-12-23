/// Parses raw vCard text into unfolded, unescaped content lines.
public struct ContentLineParser: Sendable {
    public init() {}

    /// Parses raw text into content lines.
    ///
    /// - Parameter text: the raw document, using CRLF, LF or CR line breaks.
    /// - Parameter version: the vCard version, which controls how parameter
    ///   quotes and value encodings are handled.
    /// - Throws: `ContentLineError` if a line cannot be parsed.
    public func parse(_ text: String, version: VCardVersion) throws -> [ContentLine] {
        try parse(lines: Self.lines(of: text), version: version)
    }

    func parse(lines: [String], version: VCardVersion) throws -> [ContentLine] {
        try unfold(lines, version: version).filter { !$0.isEmpty }.map { try parseLine($0, version: version) }
    }

    // MARK: - Lines

    /// Splits text into lines on CR, LF or CRLF. A byte order mark at the
    /// start is not part of the first line.
    static func lines(of text: String) -> [String] {
        let bytes = text.utf8
        var lines: [String] = []
        var start = bytes.startIndex
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { start = bytes.index(start, offsetBy: 3) }
        var index = start
        while index < bytes.endIndex {
            let byte = bytes[index]
            let next = bytes.index(after: index)
            guard byte == 0x0A || byte == 0x0D else {
                index = next
                continue
            }
            lines.append(String(text[start..<index]))
            index = byte == 0x0D && next < bytes.endIndex && bytes[next] == 0x0A ? bytes.index(after: next) : next
            start = index
        }
        if start < bytes.endIndex { lines.append(String(text[start...])) }
        return lines
    }

    /// Whether a raw line continues the line before it (a fold).
    static func isFolded(_ line: String) -> Bool {
        line.utf8.first == 0x20 || line.utf8.first == 0x09
    }

    /// Joins continuation lines.
    ///
    /// A line starting with a single space or tab continues the previous
    /// line (the white-space character is removed). In 2.1 a line ending in
    /// `=` is a quoted-printable soft break: the `=` is removed and the next
    /// line is joined without adding a space.
    private func unfold(_ rawLines: [String], version: VCardVersion) -> [String] {
        var result: [String] = []
        // The bytes of the line so far. (Appending to `String.unicodeScalars`
        // copies the string.)
        var buffer: [UInt8]?
        // Whether the buffered line is a quoted-printable one. Decided once
        // the first ":" of the line is in the buffer, so that joining many
        // continuation lines never rescans the whole buffer.
        var isQP = false
        var hasColon = false
        func add(_ bytes: some Sequence<UInt8>) {
            buffer?.append(contentsOf: bytes)
            guard version == .v2_1, !hasColon, bytes.contains(0x3A) else { return }
            hasColon = true
            isQP = isQuotedPrintableLine(String(decoding: buffer ?? [], as: UTF8.self))
        }
        func finish() {
            if let line = buffer { result.append(String(decoding: line, as: UTF8.self)) }
        }

        for line in rawLines {
            let isFolded = Self.isFolded(line)
            // The line after a soft break continues it even without a
            // leading space.
            let isSoftBreak = isQP && buffer?.last == 0x3D
            if isSoftBreak { buffer?.removeLast() }
            if buffer == nil || !(isFolded || isSoftBreak) {
                finish()
                (buffer, isQP, hasColon) = ([], false, false)
                add(line.utf8)
            } else {
                add(line.utf8.dropFirst(isFolded ? 1 : 0))
            }
        }
        // A soft break with nothing after it (the end of the input) just ends
        // the value.
        if isQP, buffer?.last == 0x3D { buffer?.removeLast() }
        finish()
        return result
    }

    /// Whether a line has the quoted-printable encoding, from its parsed
    /// parameters, so that a value or a name that only has the text in it
    /// does not count. Only such lines use `=` soft line breaks.
    private func isQuotedPrintableLine(_ line: String) -> Bool {
        guard let colon = line.unicodeScalars.firstIndex(of: ":") else { return false }
        return parseHead(line.unicodeScalars[..<colon], version: .v2_1).parameters
            .contains(where: QuotedPrintable.isDeclared)
    }

    // MARK: - Single line

    private func parseLine(_ line: String, version: VCardVersion) throws -> ContentLine {
        // The ":" that ends the head. In 3.0/4.0 one inside a quoted
        // parameter value is not a separator.
        let scalars = line.unicodeScalars
        guard let colon = Self.firstIndex(of: ":", in: scalars[...], quotes: version.quotedParameterValues) else {
            throw ContentLineError.missingValueSeparator(line: line)
        }
        let head = parseHead(scalars[..<colon], version: version)
        let text = String(scalars[scalars.index(after: colon)...])
        let value = Self.modelValue(of: text, name: head.name.uppercased(), parameters: head.parameters, version: version)
        return ContentLine(group: head.group, name: head.name, parameters: head.parameters, value: value)
    }

    /// The value that the model holds for the text after the `:`.
    private static func modelValue(
        of text: String, name: String, parameters: [VCardParameter], version: VCardVersion
    ) -> String {
        if let encoding = parameters.value(named: "ENCODING")?.uppercased(), encoding == "B" || encoding == "BASE64" {
            return withoutSpaces(text)
        }
        let valueParameter = parameters.value(named: "VALUE")
        let form = ValueForm(propertyName: name, valueParameter: valueParameter)
        if version == .v2_1 {
            if parameters.contains(where: { $0.name == "BASE64" && $0.value == nil }) { return withoutSpaces(text) }
            let isEncoded = parameters.contains(where: QuotedPrintable.isDeclared)
            let decoded = isEncoded ? QuotedPrintable.decode(text, charset: parameters.value(named: "CHARSET")) : text
            return form == .structured ? VCardText.componentsFromV21(decoded) : decoded
        }
        let type = valueParameter.map { VCardValueType($0) } ?? VCardValueType.defaultType(for: name)
        return type == .uri ? VCardText.unescapeURI(text) : form.modelValue(ofLine: text)
    }

    /// Some writers fold base64 with more than one space, or end it with a
    /// line of only spaces.
    private static func withoutSpaces(_ text: String) -> String {
        guard text.utf8.contains(where: { $0 == 0x20 || $0 == 0x09 }) else { return text }
        return String(decoding: text.utf8.filter { $0 != 0x20 && $0 != 0x09 }, as: UTF8.self)
    }

    /// The first occurrence outside double quotes. Scans unicode scalars, so
    /// a separator followed by a combining mark still counts.
    private static func firstIndex(
        of separator: Unicode.Scalar, in text: Substring.UnicodeScalarView, quotes: Bool
    ) -> String.Index? {
        var inQuotes = false
        return text.firstIndex { scalar in
            if quotes, scalar == "\"" { inQuotes.toggle() }
            return scalar == separator && !inQuotes
        }
    }

    /// Parses `[group.]name[;parameter...]`.
    private func parseHead(
        _ head: Substring.UnicodeScalarView, version: VCardVersion
    ) -> (group: String?, name: String, parameters: [VCardParameter]) {
        let quotes = version.quotedParameterValues
        var parts: [Substring.UnicodeScalarView] = []
        var rest = head
        while let end = Self.firstIndex(of: ";", in: rest, quotes: quotes) {
            parts.append(rest[..<end])
            rest = rest[rest.index(after: end)...]
        }
        parts.append(rest)

        var name = parts[0]
        var group: String?
        if let dot = name.firstIndex(of: ".") {
            group = String(name[..<dot])
            name = name[name.index(after: dot)...]
        }
        let parameters = parts.dropFirst().filter { !$0.isEmpty }.map { part -> VCardParameter in
            guard let equals = part.firstIndex(of: "=") else { return VCardParameter(name: String(part), value: nil) }
            let name = String(part[..<equals]).uppercased()
            var value = String(part[part.index(after: equals)...])
            if quotes {
                // A list may have quotes around each of its items.
                value = String(String.UnicodeScalarView(value.unicodeScalars.filter { $0 != "\"" }))
                value = ParameterEscaping.decode(value)
                // The examples of RFC 6350 write the line breaks of a label
                // like this. Nothing else in a parameter has a backslash
                // escape.
                if name == "LABEL" { value = VCardText.unescapeLineBreaks(value) }
            }
            return VCardParameter(name: name, value: value)
        }
        return (group, String(name), Array(parameters))
    }
}

/// Errors raised while parsing content lines.
public enum ContentLineError: Error, Equatable {
    case missingValueSeparator(line: String)
}
