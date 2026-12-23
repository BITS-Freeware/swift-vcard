/// Backslash escaping shared by the content-line layer and the structured
/// value types (RFC 6350 section 3.4, RFC 2426 section 5).
///
/// Structured properties (`N`, `ADR`, `ORG`, ...) cannot be unescaped as a
/// whole: an escaped separator (`\;`, `\,`) belongs to its component, an
/// unescaped one separates components. The content-line layer therefore keeps
/// the raw escaped text for those properties (`ValueForm`), and the helpers
/// here split on unescaped separators first and unescape each
/// component afterwards.
enum VCardText {
    /// Splits `raw` on every occurrence of `separator` that is not preceded
    /// by a backslash escape. The pieces keep their escapes. Works on unicode
    /// scalars so a backslash followed by a combining mark is still an escape.
    static func splitUnescaped(_ raw: String, on separator: Character) -> [String] {
        let sep = separator.unicodeScalars.first!
        var parts: [String] = []
        var current = String.UnicodeScalarView()
        var escaped = false
        for scalar in raw.unicodeScalars {
            if escaped {
                current.append(scalar)
                escaped = false
            } else if scalar == "\\" {
                current.append(scalar)
                escaped = true
            } else if scalar == sep {
                parts.append(String(current))
                current = String.UnicodeScalarView()
            } else {
                current.append(scalar)
            }
        }
        parts.append(String(current))
        return parts
    }

    /// Removes backslash escapes. Unknown escapes are kept literally.
    static func unescape(_ value: String) -> String {
        var result = String.UnicodeScalarView()
        var escaped = false
        for scalar in value.unicodeScalars {
            if escaped {
                switch scalar {
                case "n", "N": result.append("\n")
                case ",", ";", "\\": result.append(scalar)
                default: result.append("\\"); result.append(scalar)
                }
                escaped = false
            } else if scalar == "\\" {
                escaped = true
            } else {
                result.append(scalar)
            }
        }
        if escaped { result.append("\\") }
        return String(result)
    }

    /// Adds backslash escapes for one text component. A line break (CRLF,
    /// LF or a lone CR) becomes `\n`, so it can never start a new line.
    static func escape(_ value: String) -> String {
        escape(value, separators: true)
    }

    /// Escapes only the line breaks in an already-escaped (raw) value, such
    /// as a structured property's stored text, so that writing it cannot
    /// add a content line. Existing backslash escapes are left alone.
    static func escapeLineBreaks(_ raw: String) -> String {
        escape(raw, separators: false)
    }

    private static func escape(_ value: String, separators: Bool) -> String {
        func isSpecial(_ byte: UInt8) -> Bool {
            byte == 0x0A || byte == 0x0D || separators && (byte == 0x5C || byte == 0x2C || byte == 0x3B)
        }
        guard value.utf8.contains(where: isSpecial) else { return value }
        // Bytes, because `append(contentsOf:)` of a `UnicodeScalarView`
        // copies it.
        var result: [UInt8] = []
        result.reserveCapacity(value.utf8.count + 16)
        var afterCR = false
        for byte in value.utf8 {
            defer { afterCR = byte == 0x0D }
            if byte == 0x0A, afterCR { continue }
            if isSpecial(byte) { result.append(0x5C) }
            result.append(byte == 0x0A || byte == 0x0D ? 0x6E : byte)
        }
        return String(decoding: result, as: UTF8.self)
    }

    /// Turns `\n` into a line break and leaves every other backslash.
    static func unescapeLineBreaks(_ value: String) -> String {
        guard value.utf8.contains(0x5C) else { return value }
        var result = String.UnicodeScalarView()
        for scalar in value.unicodeScalars {
            if scalar == "n" || scalar == "N", result.last == "\\" {
                result.removeLast()
                result.append("\n")
            } else {
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// Splits a raw structured value into unescaped components.
    static func components(_ raw: String, separator: Character) -> [String] {
        splitUnescaped(raw, on: separator).map(unescape)
    }

    /// Joins components, escaping each one, into a raw structured value.
    static func join(_ components: [String], separator: Character) -> String {
        components.map(escape).joined(separator: String(separator))
    }

    /// Reads a URI. It has no escapes, but some writers (0.1.0 of this library
    /// too) escape it like a text, and a URI never holds a backslash itself.
    static func unescapeURI(_ value: String) -> String {
        guard value.utf8.contains(0x5C) else { return value }
        var result = String.UnicodeScalarView()
        var escaped = false
        for scalar in value.unicodeScalars {
            if escaped {
                if !",;:\\".unicodeScalars.contains(scalar) { result.append("\\") }
                result.append(scalar)
                escaped = false
            } else if scalar == "\\" {
                escaped = true
            } else {
                result.append(scalar)
            }
        }
        if escaped { result.append("\\") }
        return String(result)
    }

    /// The comma-separated items of a parameter value, such as `TYPE` labels.
    static func labels(_ value: String) -> [String] {
        value.split(separator: ",", omittingEmptySubsequences: false)
            .map { String($0.drop { $0 == " " }.reversed().drop { $0 == " " }.reversed()) }
    }

    // MARK: - 2.1

    /// Turns the components of a 2.1 value into the escaped form of the later
    /// versions. In 2.1 a backslash escapes only a semicolon, and a comma has
    /// no meaning.
    static func componentsFromV21(_ value: String) -> String {
        var components: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in value.unicodeScalars {
            if scalar == ";", current.last == "\\" {
                current.removeLast()
                current.append(scalar)
            } else if scalar == ";" {
                components.append(escape(String(current)))
                current = String.UnicodeScalarView()
            } else {
                current.append(scalar)
            }
        }
        components.append(escape(String(current)))
        return components.joined(separator: ";")
    }

    /// The reverse of `componentsFromV21`. The items of a list inside a
    /// component keep their commas. A backslash at the end of a component
    /// gets a space after it, or it would escape the separator.
    static func componentsToV21(_ value: String) -> String {
        let components = splitUnescaped(value, on: ";").map(unescape)
        var out = String.UnicodeScalarView()
        for (i, component) in components.enumerated() {
            if i > 0 {
                if out.last == "\\" { out.append(" ") }
                out.append(";")
            }
            for scalar in component.unicodeScalars {
                if scalar == ";" { out.append("\\") }
                out.append(scalar)
            }
        }
        return String(out)
    }
}
