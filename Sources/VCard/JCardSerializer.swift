/// Writes a `VCard` as jCard (RFC 7095): `["vcard", [property, ...]]`, where
/// each property is `[name, parameters, type, value, ...]`.
///
/// jCard is a form of vCard 4.0, so a card of another version is converted
/// first. `VERSION` is always the first property.
public enum JCardSerializer {
    /// Serializes a card to compact JSON.
    public static func serialize(_ vcard: VCard) -> String {
        var out = "[\"vcard\",[[\"version\",{},\"text\",\"4.0\"]"
        for property in vcard.properties where property.name != "VERSION" {
            out += ","
            write(TypedProperty(property.converted(from: vcard.version, to: .v4_0)), to: &out)
        }
        out += "]]"
        return out
    }

    private static func write(_ property: TypedProperty, to out: inout String) {
        out += "["
        writeString(property.name.lowercased(), to: &out)
        out += ",{"
        var parameters = property.parameters
        if let group = property.group {
            parameters.removeAll { $0.name == "GROUP" }
            parameters.insert(("GROUP", [group]), at: 0)
        }
        for (i, parameter) in parameters.enumerated() {
            if i > 0 { out += "," }
            writeString(parameter.name.lowercased(), to: &out)
            out += ":"
            writeItems(parameter.values, to: &out)
        }
        out += "},"
        writeString(property.type, to: &out)
        switch property.content {
        case .values(let values):
            let type = VCardValueType(property.type)
            for value in values {
                out += ","
                write(value, type: type, to: &out)
            }
        case .structured(let components) where components.count == 1:
            out += ","
            writeItems(components[0], to: &out)
        case .structured(let components):
            out += ",["
            for (i, component) in components.enumerated() {
                if i > 0 { out += "," }
                writeItems(component, to: &out)
            }
            out += "]"
        }
        out += "]"
    }

    /// One string on its own, several as an array.
    private static func writeItems(_ items: [String], to out: inout String) {
        if items.count == 1 { return writeString(items[0], to: &out) }
        out += "["
        for (i, item) in items.enumerated() {
            if i > 0 { out += "," }
            writeString(item, to: &out)
        }
        out += "]"
    }

    private static func write(_ value: String, type: VCardValueType, to out: inout String) {
        switch type {
        case .boolean where ["true", "false"].contains(value.lowercased()):
            out += value.lowercased()
        case .integer, .float:
            // A value that is not a number stays a string, so that it isn't lost.
            if let number = jsonNumber(value, allowsFraction: type == .float) {
                out += number
            } else {
                writeString(value, to: &out)
            }
        default:
            writeString(DateFormat.extended(value, type: type), to: &out)
        }
    }

    /// The JSON number for a vCard one, which may have a plus sign and zeros
    /// at the start. It keeps every digit.
    static func jsonNumber(_ value: String, allowsFraction: Bool) -> String? {
        var digits = value[...]
        let negative = digits.first == "-"
        if negative || digits.first == "+" { digits = digits.dropFirst() }
        let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || (parts.count == 2 && allowsFraction),
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (0x30...0x39).contains($0) } }) else { return nil }
        let whole = parts[0].drop { $0 == "0" }
        return (negative ? "-" : "") + (whole.isEmpty ? "0" : whole) + (parts.count == 2 ? "." + parts[1] : "")
    }

    private static func writeString(_ value: String, to out: inout String) {
        out += "\""
        if value.utf8.contains(where: { $0 < 0x20 || $0 == 0x22 || $0 == 0x5C }) {
            var escaped: [UInt8] = []
            escaped.reserveCapacity(value.utf8.count + 16)
            for byte in value.utf8 {
                switch byte {
                case 0x22: escaped += [0x5C, 0x22]
                case 0x5C: escaped += [0x5C, 0x5C]
                case 0x0A: escaped += [0x5C, 0x6E]
                case 0x0D: escaped += [0x5C, 0x72]
                case 0x09: escaped += [0x5C, 0x74]
                case 0..<0x20: escaped += Array((byte < 0x10 ? "\\u000" : "\\u00").utf8) + Array(String(byte, radix: 16).utf8)
                default: escaped.append(byte)
                }
            }
            out += String(decoding: escaped, as: UTF8.self)
        } else {
            out += value
        }
        out += "\""
    }
}
