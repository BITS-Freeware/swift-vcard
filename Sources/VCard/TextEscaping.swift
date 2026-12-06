/// Backslash escaping shared by the content-line layer and the structured
/// value types (RFC 6350 section 3.4, RFC 2426 section 5).
///
/// Structured properties (`N`, `ADR`, `ORG`, ...) cannot be unescaped as a
/// whole: an escaped separator (`\;`, `\,`) belongs to its component, an
/// unescaped one separates components. The content-line layer therefore keeps
/// the raw escaped text for those properties (`isStructuredProperty`), and the
/// helpers here split on unescaped separators first and unescape each
/// component afterwards.
enum VCardText {
    /// Property names whose value is kept in its escaped (raw) form because
    /// it holds several components: the semicolon-structured `N`, `ADR`,
    /// `ORG`, `GENDER` and 3.0 `GEO`, and the comma-separated lists
    /// `CATEGORIES` and `NICKNAME`.
    static func isStructuredProperty(_ name: String) -> Bool {
        switch name.uppercased() {
        case "N", "ADR", "ORG", "GENDER", "GEO", "CATEGORIES", "NICKNAME":
            return true
        default:
            return false
        }
    }

    /// The separator that splits a structured property into components, or
    /// nil when the property is not split (`GEO` is kept as one string).
    static func componentSeparator(of name: String) -> Character? {
        switch name.uppercased() {
        case "N", "ADR", "ORG", "GENDER": return ";"
        case "CATEGORIES", "NICKNAME": return ","
        default: return nil
        }
    }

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
        var result = String.UnicodeScalarView()
        var afterCR = false
        for scalar in value.unicodeScalars {
            defer { afterCR = scalar == "\r" }
            switch scalar {
            case "\\": result.append(contentsOf: "\\\\".unicodeScalars)
            case "\r": result.append(contentsOf: "\\n".unicodeScalars)
            case "\n" where afterCR: break
            case "\n": result.append(contentsOf: "\\n".unicodeScalars)
            case ",": result.append(contentsOf: "\\,".unicodeScalars)
            case ";": result.append(contentsOf: "\\;".unicodeScalars)
            default: result.append(scalar)
            }
        }
        return String(result)
    }

    /// Escapes only the line breaks in an already-escaped (raw) value, such
    /// as a structured property's stored text, so that writing it cannot
    /// add a content line. Existing backslash escapes are left alone.
    static func escapeLineBreaks(_ raw: String) -> String {
        var result = String.UnicodeScalarView()
        var afterCR = false
        for scalar in raw.unicodeScalars {
            defer { afterCR = scalar == "\r" }
            switch scalar {
            case "\r": result.append(contentsOf: "\\n".unicodeScalars)
            case "\n" where afterCR: break
            case "\n": result.append(contentsOf: "\\n".unicodeScalars)
            default: result.append(scalar)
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
}

/// The separator of a text-list property that jCard and xCard shape as
/// components (`ORG`, `GENDER`) or as repeated items (`CATEGORIES`,
/// `NICKNAME`), or nil for every other property (including these properties
/// when their `VALUE` parameter says they are not text).
func textListSeparator(of property: Property) -> Character? {
    guard jcardRepresentation(of: property) == .text else { return nil }
    switch property.name.uppercased() {
    case "ORG", "GENDER", "CATEGORIES", "NICKNAME":
        return VCardText.componentSeparator(of: property.name)
    default:
        return nil
    }
}
