import Foundation

/// Parses xCard (RFC 6351) XML into a `VCard`.
///
/// The input is an XML document with a `<vCard>` root element. Each child
/// element is a property: the element name is the (uppercased) property
/// name, and the attributes become parameters. `type` becomes a `TYPE`
/// parameter (comma-joined labels), `pref` becomes `PREF`, `value` becomes
/// `VALUE`, and every other attribute uses its uppercased name.
///
/// The value is the element's text content, converted from the extended
/// format back to the vCard basic format. Structured `N` and `ADR` values
/// are read from their child elements.
///
/// The XML is parsed with a small hand-rolled parser for the constrained
/// xCard subset (no DTD, no CDATA, no mixed content beyond element/text).
/// This avoids `XMLParser`, whose delegate dispatch is unreliable in some
/// toolchains, and behaves identically on macOS and Linux.

public enum XCardParser {
    /// The default limit on how deeply elements may nest.
    public static let defaultMaxDepth = 256

    /// Parses an xCard XML string into a `VCard`.
    ///
    /// - Parameter maxDepth: the deepest element nesting accepted (the root
    ///   is level 1); deeper input throws instead of exhausting the stack.
    /// - Throws: `VCardError.invalidFormat` for malformed, truncated or too
    ///   deeply nested XML.
    public static func parse(_ xml: String, maxDepth: Int = defaultMaxDepth) throws -> VCard {
        var reader = XMLReader(xml, maxDepth: maxDepth)
        let root = try reader.parseDocument()
        guard root.name == "vCard" else {
            throw VCardError.invalidFormat("xCard root element is <\(root.name)>, expected <vCard>")
        }
        var properties: [Property] = []
        for child in root.children {
            properties.append(buildProperty(name: child.name,
                                            attributes: child.attributes,
                                            text: child.text,
                                            children: child.children))
        }
        return VCard(properties: properties)
    }

    // MARK: - Property

    private static func buildProperty(name: String, attributes: [String: String],
                                      text: String, children: [XMLElement]) -> Property {
        let propertyName = name.uppercased()
        var parameters: [Parameter] = []
        if let type = attributes["type"], !type.isEmpty {
            parameters.append(Parameter(name: "TYPE", value: type))
        }
        if let pref = attributes["pref"], !pref.isEmpty {
            parameters.append(Parameter(name: "PREF", value: pref))
        }
        if let value = attributes["value"], !value.isEmpty {
            parameters.append(Parameter(name: "VALUE", value: value))
        }
        for (key, value) in attributes.sorted(by: { $0.key < $1.key }) {
            if key == "type" || key == "pref" || key == "value" { continue }
            parameters.append(Parameter(name: key.uppercased(), value: value))
        }

        let typeIdentifier = attributes["value"]
            ?? defaultValueType(for: propertyName).valueString
        let representation = representationFor(name: propertyName,
                                               typeIdentifier: typeIdentifier)
        let value: String
        switch representation {
        case .structuredName:
            value = buildName(children)
        case .structuredAddress:
            value = buildAddress(children)
        default:
            if let separator = VCardText.componentSeparator(of: propertyName), representation == .text {
                let items = children.filter { $0.name == "text" }.map { $0.text }
                value = VCardText.join(items.isEmpty ? [text] : items, separator: separator)
            } else {
                value = ValueFormat.toBasic(text, representation: representation)
            }
        }
        return Property(group: nil, name: propertyName,
                        parameters: parameters, value: value)
    }

    private static func buildName(_ children: [XMLElement]) -> String {
        ["FAMILY", "GIVEN", "ADDITIONAL", "HONORIFIC", "SUFFIX"]
            .map { join(children, $0) }.joined(separator: ";")
    }

    private static func buildAddress(_ children: [XMLElement]) -> String {
        ["POBOX", "EXTENDED", "STREET", "LOCALITY", "REGION",
         "POSTALCODE", "COUNTRY"].map { join(children, $0) }
            .joined(separator: ";")
    }

    /// Joins the (possibly repeated) child-element values with commas,
    /// escaping each value.
    private static func join(_ children: [XMLElement], _ tag: String) -> String {
        let values = children.filter { $0.name == tag }.map { $0.text }
        return VCardText.join(values, separator: ",")
    }
}

// MARK: - Element tree

/// A parsed XML element: its name, attributes, direct text content, and
/// child elements.
private struct XMLElement {
    let name: String
    let attributes: [String: String]
    let children: [XMLElement]
    let text: String
}

// MARK: - Reader

/// A small hand-rolled XML reader for the constrained xCard subset.
///
/// It handles an optional XML declaration, the root element, nested
/// elements, attributes (double- or single-quoted), self-closing tags,
/// comments, processing instructions, and character references in text.
/// It does not handle DTDs, CDATA, or namespaces beyond skipping them.
private struct XMLReader {
    /// Unicode scalars, not characters: a markup character followed by a
    /// combining mark is still that markup character.
    let chars: [Unicode.Scalar]
    let maxDepth: Int
    var pos = 0
    var depth = 0

    init(_ s: String, maxDepth: Int) {
        self.chars = Array(s.unicodeScalars)
        self.maxDepth = maxDepth
    }

    // MARK: - Document

    mutating func parseDocument() throws -> XMLElement {
        skipProlog()
        guard pos < chars.count, chars[pos] == "<" else {
            throw VCardError.invalidFormat("xCard: expected an element")
        }
        return try parseElement()
    }

    private mutating func skipProlog() {
        while pos < chars.count {
            let c = chars[pos]
            if Self.isSpace(c) { pos += 1; continue }
            if hasPrefix("<?") {
                if let end = findSequence("?>", from: pos) { pos = end + 2; continue }
                break
            }
            if hasPrefix("<!--") {
                if let end = findSequence("-->", from: pos) { pos = end + 3; continue }
                break
            }
            break
        }
    }

    // MARK: - Element

    /// Parses one element. `pos` must be at the opening `<`.
    /// Returns the element; `pos` is left just past the closing `>`.
    mutating func parseElement() throws -> XMLElement {
        depth += 1
        defer { depth -= 1 }
        guard depth <= maxDepth else {
            throw VCardError.invalidFormat("xCard: elements are nested deeper than \(maxDepth) levels")
        }
        pos += 1 // skip '<'
        let name = try parseName()
        let attributes = try parseAttributes()
        guard pos < chars.count else {
            throw VCardError.invalidFormat("xCard: unexpected end of input in <\(name)>")
        }
        if chars[pos] == "/" {
            pos += 1
            try expect(">")
            return XMLElement(name: name, attributes: attributes, children: [], text: "")
        }
        try expect(">")
        var children: [XMLElement] = []
        var text = ""
        while pos < chars.count {
            if hasPrefix("</") {
                pos += 2
                let endName = try parseName()
                try expect(">")
                if endName != name {
                    throw VCardError.invalidFormat("xCard: mismatched end tag </\(endName)> for <\(name)>")
                }
                return XMLElement(name: name, attributes: attributes,
                                  children: children, text: text)
            }
            if hasPrefix("<?") {
                if let end = findSequence("?>", from: pos) { pos = end + 2; continue }
                throw VCardError.invalidFormat("xCard: unterminated processing instruction")
            }
            if hasPrefix("<!--") {
                if let end = findSequence("-->", from: pos) { pos = end + 3; continue }
                throw VCardError.invalidFormat("xCard: unterminated comment")
            }
            if chars[pos] == "<" {
                children.append(try parseElement())
                continue
            }
            // Text content up to the next '<'.
            let start = pos
            while pos < chars.count && chars[pos] != "<" { pos += 1 }
            text += decodeEntities(Self.string(chars[start..<pos]))
        }
        throw VCardError.invalidFormat("xCard: missing end tag for <\(name)>")
    }

    // MARK: - Name and attributes

    private mutating func parseName() throws -> String {
        let start = pos
        while pos < chars.count {
            let c = chars[pos]
            if c == ">" || c == "/" || c == "=" || Self.isSpace(c) { break }
            pos += 1
        }
        let name = Self.string(chars[start..<pos])
        guard !name.isEmpty else {
            throw VCardError.invalidFormat("xCard: empty element name")
        }
        return name
    }

    private mutating func parseAttributes() throws -> [String: String] {
        var attributes: [String: String] = [:]
        while pos < chars.count {
            while pos < chars.count && Self.isSpace(chars[pos]) { pos += 1 }
            if pos < chars.count && (chars[pos] == ">" || chars[pos] == "/") { break }
            let name = try parseName()
            while pos < chars.count && Self.isSpace(chars[pos]) { pos += 1 }
            guard pos < chars.count, chars[pos] == "=" else {
                throw VCardError.invalidFormat("xCard: expected '=' after attribute \(name)")
            }
            pos += 1
            while pos < chars.count && Self.isSpace(chars[pos]) { pos += 1 }
            attributes[name] = try parseQuotedValue()
        }
        return attributes
    }

    private mutating func parseQuotedValue() throws -> String {
        guard pos < chars.count else {
            throw VCardError.invalidFormat("xCard: expected a quoted attribute value")
        }
        let quote = chars[pos]
        guard quote == "\"" || quote == "'" else {
            throw VCardError.invalidFormat("xCard: attribute value must be quoted")
        }
        pos += 1
        let start = pos
        while pos < chars.count && chars[pos] != quote { pos += 1 }
        guard pos < chars.count else {
            throw VCardError.invalidFormat("xCard: unterminated attribute value")
        }
        let value = decodeEntities(Self.string(chars[start..<pos]))
        pos += 1 // skip closing quote
        return value
    }

    // MARK: - Helpers

    private static func isSpace(_ c: Unicode.Scalar) -> Bool {
        c == " " || c == "\t" || c == "\n" || c == "\r"
    }

    private static func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    private func hasPrefix(_ p: String) -> Bool {
        let pChars = Array(p.unicodeScalars)
        guard pos + pChars.count <= chars.count else { return false }
        for i in 0..<pChars.count where chars[pos + i] != pChars[i] { return false }
        return true
    }

    private func findSequence(_ s: String, from start: Int) -> Int? {
        let sChars = Array(s.unicodeScalars)
        var i = start
        while i + sChars.count <= chars.count {
            var ok = true
            for j in 0..<sChars.count where chars[i + j] != sChars[j] { ok = false; break }
            if ok { return i }
            i += 1
        }
        return nil
    }

    private mutating func expect(_ c: Unicode.Scalar) throws {
        guard pos < chars.count, chars[pos] == c else {
            throw VCardError.invalidFormat("xCard: expected '\(c)'")
        }
        pos += 1
    }

    // MARK: - Entities

    private func decodeEntities(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < scalars.count {
            if scalars[i] == "&", let semi = scalars[i...].firstIndex(of: ";") {
                let entity = Self.string(scalars[(i + 1)..<semi])
                if let decoded = decodeEntity(entity) {
                    out.append(contentsOf: decoded.unicodeScalars)
                    i = semi + 1
                    continue
                }
            }
            out.append(scalars[i])
            i += 1
        }
        return String(out)
    }

    private func decodeEntity(_ e: String) -> String? {
        switch e {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        default:
            if e.hasPrefix("#x") || e.hasPrefix("#X") {
                let hex = String(e.dropFirst(2))
                if let v = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(v) {
                    return String(scalar)
                }
            } else if e.hasPrefix("#") {
                if let v = UInt32(e.dropFirst()), let scalar = Unicode.Scalar(v) {
                    return String(scalar)
                }
            }
            return nil
        }
    }
}
