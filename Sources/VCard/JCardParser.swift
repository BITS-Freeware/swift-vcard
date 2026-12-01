import Foundation

/// Parses jCard (RFC 7095) JSON into a `VCard`.
///
/// The input is a JSON array: `["vcard", [ <property>, ... ]]`. Each
/// property is a four-element array: `[name, params, type, value]`.
///
/// - The name is lowercased; the property name is uppercased.
/// - The params object is converted to vCard parameters. `"type"` becomes
///   one or more `TYPE` parameters (a single label becomes one `TYPE`
///   parameter, several become one `TYPE` parameter with comma-joined
///   values); `"pref"` becomes a `PREF` parameter; every other key becomes
///   a parameter with its uppercased name.
/// - The type is the type identifier. If it differs from the property-name
///   default, a `VALUE` parameter is added (unless the type is `"unknown"`,
///   in which case no `VALUE` parameter is added).
/// - The value is converted from the extended format back to the vCard
///   basic format and shaped by the value representation.

public enum JCardParser {
    /// Parses a jCard JSON string into a `VCard`.
    public static func parse(_ json: String) throws -> VCard {
        guard let data = json.data(using: .utf8) else {
            throw VCardError.invalidFormat("jCard is not valid UTF-8")
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw VCardError.invalidFormat("jCard root is not an array")
        }
        guard root.count >= 2, root[0] as? String == "vcard" else {
            throw VCardError.invalidFormat("jCard root is not a vcard array")
        }
        guard let properties = root[1] as? [Any] else {
            throw VCardError.invalidFormat("jCard properties is not an array")
        }
        var result: [Property] = []
        for property in properties {
            guard let array = property as? [Any], array.count >= 4 else {
                throw VCardError.invalidFormat("jCard property is not a 4-element array")
            }
            guard let name = array[0] as? String else {
                throw VCardError.invalidFormat("jCard property name is not a string")
            }
            let params = array[1] as? [String: Any] ?? [:]
            guard let type = array[2] as? String else {
                throw VCardError.invalidFormat("jCard property type is not a string")
            }
            let value = array[3]
            result.append(parseProperty(name: name, params: params, type: type, value: value))
        }
        return VCard(properties: result)
    }

    // MARK: - Property

    private static func parseProperty(name: String, params: [String: Any],
                                      type: String, value: Any) -> Property {
        let propertyName = name.uppercased()
        var parameters: [Parameter] = []

        // TYPE: one or more TYPE parameters.
        if let typeValue = params["type"] {
            let labels = typeLabels(from: typeValue)
            if !labels.isEmpty {
                parameters.append(Parameter(name: "TYPE", value: labels.joined(separator: ",")))
            }
        }
        // PREF: a PREF parameter.
        if let pref = params["pref"] {
            let prefString = pref is String ? (pref as! String) : "\(pref)"
            parameters.append(Parameter(name: "PREF", value: prefString))
        }
        // Every other parameter.
        for (key, value) in params {
            if key == "type" || key == "pref" { continue }
            let valueString = value is String ? (value as! String) : "\(value)"
            parameters.append(Parameter(name: key.uppercased(), value: valueString))
        }

        // VALUE parameter: the exact inverse of the serializer's
        // `typeIdentifier(of:)`. The serializer emits the lowercased VALUE
        // parameter value when present, else a property-name default
        // ("text" for N/ADR/ORG, "utc-offset" for TZ, else the default
        // value type's lowercased value string). Reconstruct a VALUE
        // parameter only when the type identifier differs from that
        // property-name default, and use the lowercased type identifier as
        // its value so the original case is preserved.
        if type != "unknown", type != typeIdentifierDefault(for: propertyName) {
            parameters.append(Parameter(name: "VALUE", value: type.lowercased()))
        }

        // Value: convert from extended format back to basic format.
        let representation = representationFor(name: propertyName, typeIdentifier: type)
        let basicValue = parseValue(value, representation: representation)
        return Property(group: nil, name: propertyName, parameters: parameters, value: basicValue)
    }

    /// Extracts type labels from a jCard `"type"` parameter value.
    private static func typeLabels(from value: Any) -> [String] {
        if let string = value as? String {
            return [string]
        }
        if let array = value as? [Any] {
            return array.compactMap { $0 as? String }
        }
        return []
    }

    // MARK: - Value

    private static func parseValue(_ value: Any, representation: ValueRepresentation) -> String {
        switch representation {
        case .structuredName:
            return parseStructuredName(value)
        case .structuredAddress:
            return parseStructuredAddress(value)
        case .telPi:
            return parseTelPi(value)
        case .vCalAddress:
            return parseCalAddress(value)
        case .carD:
            return parseCarD(value)
        case .boolean:
            return (value as? Bool).map { $0 ? "true" : "false" } ?? "false"
        case .integer:
            if let int = value as? Int { return String(int) }
            if let num = value as? NSNumber { return String(num.intValue) }
            return "\(value)"
        case .float:
            if let double = value as? Double { return String(double) }
            if let num = value as? NSNumber { return String(num.doubleValue) }
            return "\(value)"
        default:
            // text, uri, base64, date, dateTime, dateTimeStamp, time
            guard let string = value as? String else {
                return "\(value)"
            }
            return ValueFormat.toBasic(string, representation: representation)
        }
    }

    /// Parses a structured `N` value (an array of 5 elements) back to the
    /// raw vCard string.
    private static func parseStructuredName(_ value: Any) -> String {
        guard let array = value as? [Any], array.count == 5 else {
            return (value as? String) ?? "\(value)"
        }
        let family = stringOrEmpty(array[0])
        let given = stringOrEmpty(array[1])
        let additional = joinList(array[2])
        let honorific = joinList(array[3])
        let suffix = joinList(array[4])
        return [family, given, additional, honorific, suffix].joined(separator: ";")
    }

    /// Parses a structured `ADR` value (an array of 7 elements) back to the
    /// raw vCard string.
    private static func parseStructuredAddress(_ value: Any) -> String {
        guard let array = value as? [Any], array.count == 7 else {
            return (value as? String) ?? "\(value)"
        }
        let components = (0..<7).map { stringOrEmpty(array[$0]) }
        return components.joined(separator: ";")
    }

    /// Parses a `TEL` value with `VALUE=tel-pi` (an array of 2 elements:
    /// tel and params) back to the raw vCard string.
    private static func parseTelPi(_ value: Any) -> String {
        guard let array = value as? [Any], array.count == 2 else {
            return (value as? String) ?? "\(value)"
        }
        let tel = stringOrEmpty(array[0])
        let params = stringOrEmpty(array[1])
        return params.isEmpty ? tel : "\(tel);\(params)"
    }

    /// Parses a `CAL-ADDRESS` value (an array of strings) back to the raw
    /// vCard string.
    private static func parseCalAddress(_ value: Any) -> String {
        guard let array = value as? [Any] else {
            return (value as? String) ?? "\(value)"
        }
        return array.map { stringOrEmpty($0) }.joined(separator: ";")
    }

    /// Parses a `CAR-D` value (an array of strings) back to the raw vCard
    /// string.
    private static func parseCarD(_ value: Any) -> String {
        guard let array = value as? [Any] else {
            return (value as? String) ?? "\(value)"
        }
        return array.map { stringOrEmpty($0) }.joined(separator: ";")
    }

    /// Joins a list component (a string or an array of strings) with commas.
    private static func joinList(_ value: Any) -> String {
        if let string = value as? String { return string }
        if let array = value as? [Any] {
            return array.map { stringOrEmpty($0) }.joined(separator: ",")
        }
        return ""
    }

    /// Converts a JSON value to a string, treating nil as "".
    private static func stringOrEmpty(_ value: Any) -> String {
        if let string = value as? String { return string }
        if value is NSNull { return "" }
        return "\(value)"
    }
}

/// Errors thrown by the jCard and xCard parsers.
public enum VCardError: Error, Equatable {
    case invalidFormat(String)
}
