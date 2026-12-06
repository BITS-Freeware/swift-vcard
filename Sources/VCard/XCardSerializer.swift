import Foundation

/// Serializes a `VCard` to xCard (RFC 6351) XML.
///
/// The output is an XML document with a `<vCard>` root element in the
/// `urn:ietf:params:xml:ns:vcard-4.0` namespace. Each property is an
/// element named after the (uppercased) property name. Parameters become
/// attributes: `TYPE` becomes `type` (comma-joined labels), `PREF` becomes
/// `pref`, `VALUE` becomes `value`, and every other parameter uses its
/// lowercased name.
///
/// The value is the element's text content, converted to the extended
/// format. Structured `N` and `ADR` values use child elements instead of
/// text content.

public enum XCardSerializer {
    /// Serializes the vCard to an xCard XML string.
    public static func serialize(_ vcard: VCard) -> String {
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        out += "<vCard xmlns=\"urn:ietf:params:xml:ns:vcard-4.0\">\n"
        for property in vcard.properties {
            out += "  " + serializeProperty(property) + "\n"
        }
        out += "</vCard>\n"
        return out
    }

    // MARK: - Property

    private static func serializeProperty(_ property: Property) -> String {
        let name = property.name.uppercased()
        let attrs = serializeAttributes(property)
        let representation = jcardRepresentation(of: property)
        switch representation {
        case .structuredName:
            return serializeName(name, property: property, attrs: attrs)
        case .structuredAddress:
            return serializeAddress(name, property: property, attrs: attrs)
        default:
            if let separator = textListSeparator(of: property) {
                let parts = VCardText.components(property.value, separator: separator)
                if parts.count == 1 {
                    return "<\(name)\(attrs)>\(escape(parts[0]))</\(name)>"
                }
                let items = parts.map { "<text>\(escape($0))</text>" }.joined()
                return "<\(name)\(attrs)>\(items)</\(name)>"
            }
            let value = ValueFormat.toExtended(property.value, representation: representation)
            return "<\(name)\(attrs)>\(escape(value))</\(name)>"
        }
    }

    private static func serializeAttributes(_ property: Property) -> String {
        var parts: [String] = []
        let types = property.types
        if !types.isEmpty {
            parts.append("type=\"\(escapeAttribute(types.joined(separator: ",")))\"")
        }
        if let pref = property.pref {
            parts.append("pref=\"\(pref)\"")
        }
        if let value = property.valueType {
            parts.append("value=\"\(escapeAttribute(value))\"")
        }
        for parameter in property.parameters {
            let upper = parameter.name.uppercased()
            if upper == "VALUE" || upper == "TYPE" || upper == "PREF" { continue }
            parts.append("\(parameter.name.lowercased())=\"\(escapeAttribute(parameter.value ?? ""))\"")
        }
        return parts.isEmpty ? "" : " " + parts.joined(separator: " ")
    }

    // MARK: - Structured values

    private static func serializeName(_ name: String, property: Property, attrs: String) -> String {
        guard let n = property.structuredName else {
            return "<\(name)\(attrs)>\(escape(property.value))</\(name)>"
        }
        var out = "<\(name)\(attrs)>\n"
        out += "    <FAMILY>\(escape(n.family))</FAMILY>\n"
        out += "    <GIVEN>\(escape(n.given))</GIVEN>\n"
        out += "    " + repeated("ADDITIONAL", n.additional) + "\n"
        out += "    " + repeated("HONORIFIC", n.honorific) + "\n"
        for suffix in n.suffix {
            out += "    <SUFFIX>\(escape(suffix))</SUFFIX>\n"
        }
        out += "  </\(name)>"
        return out
    }

    private static func serializeAddress(_ name: String, property: Property, attrs: String) -> String {
        guard let a = property.structuredAddress else {
            return "<\(name)\(attrs)>\(escape(property.value))</\(name)>"
        }
        var out = "<\(name)\(attrs)>\n"
        out += "    <POBOX>\(escape(a.pobox))</POBOX>\n"
        out += "    <EXTENDED>\(escape(a.extended))</EXTENDED>\n"
        out += "    <STREET>\(escape(a.street))</STREET>\n"
        out += "    <LOCALITY>\(escape(a.locality))</LOCALITY>\n"
        out += "    <REGION>\(escape(a.region))</REGION>\n"
        out += "    <POSTALCODE>\(escape(a.postalCode))</POSTALCODE>\n"
        out += "    <COUNTRY>\(escape(a.country))</COUNTRY>\n"
        out += "  </\(name)>"
        return out
    }

    /// Repeats an element once per value: `[]` is nothing, one value is a
    /// single element, several values repeat the element.
    private static func repeated(_ tag: String, _ values: [String]) -> String {
        values.map { "<\(tag)>\(escape($0))</\(tag)>" }.joined()
    }

    // MARK: - XML escaping

    private static func escape(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in s.unicodeScalars {
            switch scalar {
            case "&": out.append(contentsOf: "&amp;".unicodeScalars)
            case "<": out.append(contentsOf: "&lt;".unicodeScalars)
            case ">": out.append(contentsOf: "&gt;".unicodeScalars)
            case "\r": out.append(contentsOf: "&#13;".unicodeScalars)
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    /// Escapes an attribute value: the text escapes, plus the quote and the
    /// white space an XML reader would normalize away.
    private static func escapeAttribute(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in escape(s).unicodeScalars {
            switch scalar {
            case "\"": out.append(contentsOf: "&quot;".unicodeScalars)
            case "\n": out.append(contentsOf: "&#10;".unicodeScalars)
            case "\t": out.append(contentsOf: "&#9;".unicodeScalars)
            default: out.append(scalar)
            }
        }
        return String(out)
    }
}
