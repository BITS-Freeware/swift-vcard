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
        for line in rawLines {
            let startsWithFold: Bool
            if let first = line.unicodeScalars.first {
                startsWithFold = first == " " || first == "\t"
            } else {
                startsWithFold = false
            }
            // In 2.1 a line ending in "=" is a quoted-printable soft break:
            // the next line continues it even without a leading space.
            let isContinuation: Bool
            if !hasBuffer {
                isContinuation = false
            } else if startsWithFold {
                isContinuation = true
            } else {
                isContinuation = version == .v2_1 && buffer.hasSuffix("=")
                    && Self.isQuotedPrintableLine(buffer)
            }
            if !hasBuffer {
                buffer = line
                hasBuffer = true
                continue
            }
            if isContinuation {
                var continuation = line
                if startsWithFold {
                    continuation.unicodeScalars.removeFirst()
                }
                if version == .v2_1, buffer.hasSuffix("="), Self.isQuotedPrintableLine(buffer) {
                    buffer = String(buffer.dropLast())
                }
                buffer += continuation
            } else {
                result.append(buffer)
                buffer = line
            }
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
        let propertyPart = String(line[..<separator])
        let valuePart = String(line[line.index(after: separator)...])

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

    /// Index of the ":" that starts the value, or nil.
    private func findValueSeparator(_ line: String, version: VCardVersion) -> String.Index? {
        var inQuotes = false
        var index = line.startIndex
        while index < line.endIndex {
            let ch = line[index]
            if version.quotedParameterValues && ch == "\"" {
                inQuotes.toggle()
            } else if ch == ":" && !inQuotes {
                return index
            }
            index = line.index(after: index)
        }
        return nil
    }

    private func parsePropertyPart(_ part: String, version: VCardVersion) -> (String?, String, [Parameter]) {
        // Split off the parameters at the first ";" that is not inside a
        // quoted parameter value.
        var namePart = part
        var paramsPart = ""
        var inQuotes = false
        var i = part.startIndex
        var cut: String.Index?
        while i < part.endIndex {
            let ch = part[i]
            if version.quotedParameterValues && ch == "\"" {
                inQuotes.toggle()
            } else if ch == ";" && !inQuotes {
                cut = i
                break
            }
            i = part.index(after: i)
        }
        if let cut {
            namePart = String(part[..<cut])
            paramsPart = String(part[part.index(after: cut)...])
        }

        // Split group from name at the first ".".
        var group: String?
        var name = namePart
        if let dot = namePart.firstIndex(of: ".") {
            group = String(namePart[..<dot])
            name = String(namePart[namePart.index(after: dot)...])
        }
        name = name.uppercased()

        let parameters = parseParameters(paramsPart, version: version)
        return (group, name, parameters)
    }

    private func parseParameters(_ part: String, version: VCardVersion) -> [Parameter] {
        guard !part.isEmpty else { return [] }
        var parameters: [Parameter] = []
        var inQuotes = false
        var current = ""
        var i = part.startIndex
        func flush() {
            let token = current
            current = ""
            guard !token.isEmpty else { return }
            if let eq = token.firstIndex(of: "=") {
                let pname = String(token[..<eq]).uppercased()
                let pvalue = String(token[token.index(after: eq)...])
                parameters.append(Parameter(name: pname, value: unquote(pvalue, version: version)))
            } else {
                parameters.append(Parameter(name: token.uppercased(), value: nil))
            }
        }
        while i < part.endIndex {
            let ch = part[i]
            if version.quotedParameterValues && ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
            } else if ch == ";" && !inQuotes {
                flush()
            } else {
                current.append(ch)
            }
            i = part.index(after: i)
        }
        flush()
        return parameters
    }

    /// Removes surrounding double quotes from a parameter value (3.0/4.0) and
    /// decodes RFC 6868 caret escapes.
    private func unquote(_ value: String, version: VCardVersion) -> String {
        guard version.quotedParameterValues else { return value }
        var inner = value
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            inner = String(value.dropFirst().dropLast())
        }
        return ParameterEscaping.decode(inner)
    }

    // MARK: - Value decoding

    /// Whether a content line (everything before the value is enough) carries
    /// the 2.1 quoted-printable encoding, as `ENCODING=QUOTED-PRINTABLE` or
    /// the bare `QUOTED-PRINTABLE` parameter. Only such lines use `=` soft
    /// line breaks.
    static func isQuotedPrintableLine(_ line: String) -> Bool {
        guard let colon = line.firstIndex(of: ":") else { return false }
        let head = line[..<colon].uppercased()
        return head.contains("QUOTED-PRINTABLE")
    }

    static func isQuotedPrintableParameter(_ parameter: Parameter) -> Bool {
        let name = parameter.name.uppercased()
        if name == "ENCODING" {
            return parameter.value?.uppercased() == "QUOTED-PRINTABLE"
        }
        return name == "QUOTED-PRINTABLE" && parameter.value == nil
    }

    /// Decodes a 2.1 quoted-printable value using its CHARSET parameter.
    private func decodeQuotedPrintable(_ value: String, charset: [Parameter]) -> String {
        // Decode =XX hex sequences into bytes.
        var bytes = [UInt8]()
        var i = value.startIndex
        while i < value.endIndex {
            let ch = value[i]
            if ch == "=" {
                let a = value.index(after: i)
                let b = value.index(after: a)
                if a < value.endIndex, b < value.endIndex,
                   let hi = hexValue(value[a]), let lo = hexValue(value[b]) {
                    bytes.append(UInt8(hi << 4 | lo))
                    i = value.index(after: b)
                    continue
                }
            }
            // Append the UTF-8 encoding of the character.
            for b in String(ch).utf8 { bytes.append(b) }
            i = value.index(after: i)
        }
        let encoding = charsetEncoding(charset)
        return String(data: Data(bytes), encoding: encoding) ?? String(decoding: bytes, as: UTF8.self)
    }

    private func hexValue(_ c: Character) -> Int? {
        switch c {
        case "0"..."9": return Int(c.asciiValue! - 48)
        case "a"..."f": return Int(c.asciiValue! - 97 + 10)
        case "A"..."F": return Int(c.asciiValue! - 65 + 10)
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
