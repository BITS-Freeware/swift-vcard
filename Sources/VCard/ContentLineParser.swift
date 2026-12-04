import Foundation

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
        let rawLines = splitLines(text)
        let unfolded = unfold(rawLines, version: version)
        var result: [ContentLine] = []
        for line in unfolded where !line.isEmpty {
            result.append(try parseLine(line, version: version))
        }
        return result
    }

    // MARK: - Line splitting

    private func splitLines(_ text: String) -> [String] {
        var lines: [String] = []
        var current = ""
        var sawCR = false
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\r":
                lines.append(current)
                current = ""
                sawCR = true
            case "\n":
                if sawCR {
                    // The "\r" of a CRLF pair already emitted the line.
                    sawCR = false
                } else {
                    lines.append(current)
                    current = ""
                }
            default:
                current.unicodeScalars.append(scalar)
                sawCR = false
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    // MARK: - Unfolding

    /// Joins continuation lines.
    ///
    /// A line starting with a single space or tab continues the previous
    /// line (the white-space character is removed). In 2.1 a line ending in
    /// `=` is a quoted-printable soft break: the `=` is removed and the next
    /// line is joined without adding a space.
    private func unfold(_ rawLines: [String], version: VCardVersion) -> [String] {
        var result: [String] = []
        var buffer = ""
        var hasBuffer = false
        // Whether the buffered line is a quoted-printable one. Decided once
        // the first ":" of the line is in the buffer, so that joining many
        // continuation lines never rescans the whole buffer.
        var bufferIsQP = false
        var bufferHasColon = false
        func start(_ line: String) {
            buffer = line
            hasBuffer = true
            bufferHasColon = line.unicodeScalars.contains(":")
            bufferIsQP = bufferHasColon && Self.isQuotedPrintableLine(line)
        }
        for line in rawLines {
            guard hasBuffer else { start(line); continue }
            let startsWithFold: Bool
            if let first = line.unicodeScalars.first {
                startsWithFold = first == " " || first == "\t"
            } else {
                startsWithFold = false
            }
            // In 2.1 a line ending in "=" is a quoted-printable soft break:
            // the next line continues it even without a leading space.
            let softBreak = version == .v2_1 && bufferIsQP && buffer.hasSuffix("=")
            guard startsWithFold || softBreak else {
                result.append(buffer)
                start(line)
                continue
            }
            var continuation = line
            if startsWithFold {
                continuation.unicodeScalars.removeFirst()
            }
            if softBreak {
                buffer.removeLast()
            }
            buffer += continuation
            if !bufferHasColon, continuation.unicodeScalars.contains(":") {
                bufferHasColon = true
                bufferIsQP = Self.isQuotedPrintableLine(buffer)
            }
        }
        // A soft break with nothing after it (the end of the input) just ends
        // the value.
        if hasBuffer, version == .v2_1, bufferIsQP, buffer.hasSuffix("=") {
            buffer.removeLast()
        }
        if hasBuffer { result.append(buffer) }
        return result
    }

    // MARK: - Single line

    private func parseLine(_ line: String, version: VCardVersion) throws -> ContentLine {
        // Find the ":" that separates the property part from the value. In
        // 3.0/4.0 a ":" inside a quoted parameter value is not a separator.
        let separator = findValueSeparator(line, version: version)
        guard let separator else {
            throw ContentLineError.missingValueSeparator(line: line)
        }
        let propertyPart = String(line.unicodeScalars[..<separator])
        let valuePart = String(line.unicodeScalars[line.unicodeScalars.index(after: separator)...])

        // Split the property part into group, name and parameters.
        let (group, name, parameters) = parsePropertyPart(propertyPart, version: version)

        // Unescape / decode the value. Structured properties keep their
        // backslash escapes so the components can be split first.
        let unescaped: String
        if version == .v2_1 {
            let isQP = parameters.contains(where: Self.isQuotedPrintableParameter)
            unescaped = isQP ? decodeQuotedPrintable(valuePart, charset: parameters) : valuePart
        } else if VCardText.isStructuredProperty(name) {
            unescaped = valuePart
        } else {
            unescaped = VCardText.unescape(valuePart)
        }

        return ContentLine(group: group, name: name, parameters: parameters, value: unescaped)
    }

    /// Index of the ":" that starts the value, or nil. Scans unicode scalars,
    /// so a ":" or quote followed by a combining mark still counts.
    private func findValueSeparator(_ line: String, version: VCardVersion) -> String.Index? {
        var inQuotes = false
        var index = line.unicodeScalars.startIndex
        while index < line.unicodeScalars.endIndex {
            let scalar = line.unicodeScalars[index]
            if version.quotedParameterValues && scalar == "\"" {
                inQuotes.toggle()
            } else if scalar == ":" && !inQuotes {
                return index
            }
            index = line.unicodeScalars.index(after: index)
        }
        return nil
    }

    private func parsePropertyPart(_ part: String, version: VCardVersion) -> (String?, String, [Parameter]) {
        // Split off the parameters at the first ";" that is not inside a
        // quoted parameter value.
        var namePart = part
        var paramsPart = ""
        var inQuotes = false
        let scalars = part.unicodeScalars
        var i = scalars.startIndex
        var cut: String.Index?
        while i < scalars.endIndex {
            let scalar = scalars[i]
            if version.quotedParameterValues && scalar == "\"" {
                inQuotes.toggle()
            } else if scalar == ";" && !inQuotes {
                cut = i
                break
            }
            i = scalars.index(after: i)
        }
        if let cut {
            namePart = String(part.unicodeScalars[..<cut])
            paramsPart = String(part.unicodeScalars[part.unicodeScalars.index(after: cut)...])
        }

        // Split group from name at the first ".".
        var group: String?
        var name = namePart
        if let dot = namePart.unicodeScalars.firstIndex(of: ".") {
            group = String(namePart.unicodeScalars[..<dot])
            name = String(namePart.unicodeScalars[namePart.unicodeScalars.index(after: dot)...])
        }
        name = name.uppercased()

        let parameters = parseParameters(paramsPart, version: version)
        return (group, name, parameters)
    }

    private func parseParameters(_ part: String, version: VCardVersion) -> [Parameter] {
        guard !part.isEmpty else { return [] }
        var parameters: [Parameter] = []
        var inQuotes = false
        var current = String.UnicodeScalarView()
        func flush() {
            let token = String(current)
            current = String.UnicodeScalarView()
            guard !token.isEmpty else { return }
            let scalars = token.unicodeScalars
            if let eq = scalars.firstIndex(of: "=") {
                let pname = String(scalars[..<eq]).uppercased()
                let pvalue = String(scalars[scalars.index(after: eq)...])
                parameters.append(Parameter(name: pname, value: unquote(pvalue, version: version)))
            } else {
                parameters.append(Parameter(name: token.uppercased(), value: nil))
            }
        }
        for scalar in part.unicodeScalars {
            if version.quotedParameterValues && scalar == "\"" {
                inQuotes.toggle()
                current.append(scalar)
            } else if scalar == ";" && !inQuotes {
                flush()
            } else {
                current.append(scalar)
            }
        }
        flush()
        return parameters
    }

    /// Removes surrounding double quotes from a parameter value (3.0/4.0) and
    /// decodes RFC 6868 caret escapes.
    private func unquote(_ value: String, version: VCardVersion) -> String {
        guard version.quotedParameterValues else { return value }
        var inner = value
        let scalars = value.unicodeScalars
        if scalars.count >= 2, scalars.first == "\"", scalars.last == "\"" {
            inner = String(String.UnicodeScalarView(scalars.dropFirst().dropLast()))
        }
        return ParameterEscaping.decode(inner)
    }

    // MARK: - Value decoding

    /// Whether a content line (everything before the value is enough) carries
    /// the 2.1 quoted-printable encoding, as `ENCODING=QUOTED-PRINTABLE` or
    /// the bare `QUOTED-PRINTABLE` parameter. Only such lines use `=` soft
    /// line breaks.
    /// The parameters are parsed as they are for decoding, so a parameter
    /// value or name that merely contains the text does not count.
    static func isQuotedPrintableLine(_ line: String) -> Bool {
        guard let colon = line.unicodeScalars.firstIndex(of: ":") else { return false }
        let head = String(line.unicodeScalars[..<colon])
        return ContentLineParser().parsePropertyPart(head, version: .v2_1).2
            .contains(where: isQuotedPrintableParameter)
    }

    static func isQuotedPrintableParameter(_ parameter: Parameter) -> Bool {
        let name = parameter.name.uppercased()
        if name == "ENCODING" {
            return parameter.value?.uppercased() == "QUOTED-PRINTABLE"
        }
        return name == "QUOTED-PRINTABLE" && parameter.value == nil
    }

    /// Decodes a 2.1 quoted-printable value using its CHARSET parameter.
    /// Works on the UTF-8 bytes, so an "=" next to a combining mark or a
    /// non-ASCII character is handled byte by byte.
    private func decodeQuotedPrintable(_ value: String, charset: [Parameter]) -> String {
        let input = Array(value.utf8)
        var bytes = [UInt8]()
        bytes.reserveCapacity(input.count)
        var i = 0
        while i < input.count {
            if input[i] == 0x3D, i + 2 < input.count,
               let hi = hexValue(input[i + 1]), let lo = hexValue(input[i + 2]) {
                bytes.append(UInt8(hi << 4 | lo))
                i += 3
                continue
            }
            bytes.append(input[i])
            i += 1
        }
        let encoding = charsetEncoding(charset)
        return String(data: Data(bytes), encoding: encoding) ?? String(decoding: bytes, as: UTF8.self)
    }

    private func hexValue(_ c: UInt8) -> Int? {
        switch c {
        case 0x30...0x39: return Int(c - 0x30)
        case 0x61...0x66: return Int(c - 0x61 + 10)
        case 0x41...0x46: return Int(c - 0x41 + 10)
        default: return nil
        }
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

/// Errors raised while parsing content lines.
public enum ContentLineError: Error, Equatable {
    case missingValueSeparator(line: String)
}
