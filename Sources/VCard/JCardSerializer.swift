import Foundation

/// Serializes a `VCard` to jCard (RFC 7095) JSON.
///
/// The output is a JSON array: `["vcard", [ <property>, ... ]]`. Each
/// property is a four-element array: `[name, params, type, value]`.
///
/// - The name is the lowercased property name (group prefix dropped).
/// - The params object maps lowercased parameter names to values. `TYPE`
///   becomes `"type"` (a string for a single label, an array for several);
///   `PREF` becomes `"pref"` (always a string); every other parameter uses
///   its lowercased name. The `VALUE` parameter is omitted (it is the type
///   identifier).
/// - The type is the type identifier (`typeIdentifier(of:)`).
/// - The value is converted to the extended format and shaped by the value
///   representation.

public enum JCardSerializer {
    /// Serializes the vCard to a jCard JSON string.
    public static func serialize(_ vcard: VCard) -> String {
        let properties = vcard.properties.map { serializeProperty($0) }
        let doc: [Any] = ["vcard", properties]
        return encode(doc)
    }

    // MARK: - Property

    private static func serializeProperty(_ property: Property) -> [Any] {
        let name = property.name.lowercased()
        let params = serializeParameters(property)
        let type = typeIdentifier(of: property)
        let value = serializeValue(property)
        return [name, params, type, value]
    }

    private static func serializeParameters(_ property: Property) -> [String: Any] {
        var params: [String: Any] = [:]
        // TYPE: collect all labels.
        let types = property.types
        if !types.isEmpty {
            params["type"] = types.count == 1 ? types[0] : types
        }
        // PREF: always a string.
        if let pref = property.pref {
            params["pref"] = String(pref)
        }
        // Every other parameter (not VALUE, TYPE, PREF).
        for parameter in property.parameters {
            let upper = parameter.name.uppercased()
            if upper == "VALUE" || upper == "TYPE" || upper == "PREF" { continue }
            params[parameter.name.lowercased()] = parameter.value ?? ""
        }
        return params
    }

    // MARK: - Value

    private static func serializeValue(_ property: Property) -> Any {
        let representation = jcardRepresentation(of: property)
        switch representation {
        case .structuredName:
            guard let name = property.structuredName else {
                return property.value
            }
            return [
                name.family,
                name.given,
                component(name.additional),
                component(name.honorific),
                component(name.suffix),
            ]
        case .structuredAddress:
            guard let address = property.structuredAddress else {
                return property.value
            }
            return [
                component([address.pobox]),
                component([address.extended]),
                component([address.street]),
                component([address.locality]),
                component([address.region]),
                component([address.postalCode]),
                component([address.country]),
            ]
        case .telPi:
            return serializeTelPi(property.value)
        case .vCalAddress:
            return serializeCalAddress(property.value)
        case .carD:
            return serializeCarD(property.value)
        case .boolean:
            return property.value.lowercased() == "true"
        case .integer:
            return Int(property.value) ?? 0
        case .float:
            return Double(property.value) ?? 0
        default:
            // text, uri, base64, date, dateTime, dateTimeStamp, time
            return ValueFormat.toExtended(property.value, representation: representation)
        }
    }

    /// A single structured component: an empty list is `""`, one value is a
    /// string, several values is an array.
    private static func component(_ values: [String]) -> Any {
        switch values.count {
        case 0: return ""
        case 1: return values[0]
        default: return values
        }
    }

    /// A `TEL` value with `VALUE=tel-pi` is `tel;params`. The params are
    /// semicolon-separated `key=value` pairs.
    private static func serializeTelPi(_ value: String) -> [Any] {
        guard let semi = value.firstIndex(of: ";") else {
            return [value, ""]
        }
        let tel = String(value[..<semi])
        let params = String(value[value.index(after: semi)...])
        return [tel, params]
    }

    /// A `CAL-ADDRESS` value is a semicolon-separated list of components.
    private static func serializeCalAddress(_ value: String) -> [String] {
        value.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
    }

    /// A `CAR-D` value is a semicolon-separated list of components.
    private static func serializeCarD(_ value: String) -> [String] {
        value.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
    }

    // MARK: - JSON encoding

    private static func encode(_ value: Any) -> String {
        let data = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        return String(data: data, encoding: .utf8) ?? "null"
    }
}
