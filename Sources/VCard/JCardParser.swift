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
    /// The default limit on how deeply the JSON may nest.
    public static let defaultMaxDepth = 256

    /// Parses a jCard JSON string into a `VCard`.
    ///
    /// - Parameter maxDepth: the deepest array/object nesting accepted; deeper
    ///   input throws before it is handed to the JSON reader.
    /// - Throws: `VCardError.invalidFormat` for malformed or ill-typed jCard
    ///   (a number that does not fit its type, a non-string text value, ...).
    public static func parse(_ json: String, maxDepth: Int = defaultMaxDepth) throws -> VCard {
        guard let data = json.data(using: .utf8) else {
            throw VCardError.invalidFormat("jCard is not valid UTF-8")
        }
        try checkDepth(data, maxDepth: maxDepth)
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
            guard let params = array[1] as? [String: Any] else {
                throw VCardError.invalidFormat("jCard parameters of \(name) are not an object")
            }
            guard let type = array[2] as? String else {
                throw VCardError.invalidFormat("jCard property type is not a string")
            }
            result.append(try parseProperty(name: name, params: params, type: type,
                                            values: Array(array[3...])))
        }
        return VCard(properties: result)
    }

    /// Rejects input whose brackets nest deeper than `maxDepth`, without
    /// recursing. Brackets inside strings do not count.
    private static func checkDepth(_ data: Data, maxDepth: Int) throws {
        var depth = 0
        var inString = false
        var escaped = false
        for byte in data {
            if inString {
                if escaped { escaped = false }
                else if byte == 0x5C { escaped = true }
                else if byte == 0x22 { inString = false }
                continue
            }
            switch byte {
            case 0x22: inString = true
            case 0x5B, 0x7B:
                depth += 1
                if depth > maxDepth {
                    throw VCardError.invalidFormat("jCard is nested deeper than \(maxDepth) levels")
                }
            case 0x5D, 0x7D: depth -= 1
            default: break
            }
        }
    }

    // MARK: - Property

    private static func parseProperty(name: String, params: [String: Any],
                                      type: String, values: [Any]) throws -> Property {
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
            parameters.append(Parameter(name: "PREF", value: try parameterString(pref, key: "pref")))
        }
        // Every other parameter (sorted so the output does not depend on
        // dictionary order).
        for key in params.keys.sorted() where key != "type" && key != "pref" {
            parameters.append(Parameter(name: key.uppercased(),
                                        value: try parameterString(params[key]!, key: key)))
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
        let basicValue = try parseValue(values, propertyName: propertyName,
                                        representation: representation)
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

    /// A parameter value: a string, a number, or an array of strings (joined
    /// with commas). Anything else is an error.
    private static func parameterString(_ value: Any, key: String) throws -> String {
        if let string = value as? String { return string }
        if let array = value as? [Any] {
            let strings = array.compactMap { $0 as? String }
            if strings.count == array.count { return strings.joined(separator: ",") }
        } else if value is NSNumber {
            return "\(value)"
        }
        throw VCardError.invalidFormat("jCard parameter \(key) is not a string")
    }

    // MARK: - Value

    /// A JSON number as an `Int`, only when it is a whole number that `Int`
    /// holds exactly. Reads the number's text instead of casting: on Linux,
    /// Foundation casts a number below `Int.min` to a wrong value, and a JSON
    /// `true` casts to 1. A number written with a fraction or exponent
    /// (`1.0`, `1E2`) is accepted when its value is a whole number up to
    /// 2^53, where a `Double` is exact.
    private static func exactInteger(_ value: Any) -> Int? {
        guard let number = value as? NSNumber,
              String(cString: number.objCType) != "c" else { return nil }
        let text = number.stringValue
        if let int = Int(text) { return int }
        guard let double = Double(text), double == double.rounded(),
              abs(double) <= 9_007_199_254_740_992 else { return nil }
        return Int(double)
    }

    /// `values` holds the elements after the type: one for ordinary
    /// properties, one per list item for `CATEGORIES`/`NICKNAME`.
    private static func parseValue(_ values: [Any], propertyName: String,
                                   representation: ValueRepresentation) throws -> String {
        let value = values[0]
        switch representation {
        case .structuredName:
            return try parseStructuredName(value)
        case .structuredAddress:
            return try parseStructuredAddress(value)
        case .telPi:
            return try parseTelPi(value)
        case .vCalAddress:
            return try parseJoined(value, separator: ";", what: "cal-address")
        case .carD:
            return try parseJoined(value, separator: ";", what: "car-d")
        case .boolean:
            guard let bool = value as? Bool else {
                throw VCardError.invalidFormat("jCard boolean value is not true or false")
            }
            return bool ? "true" : "false"
        case .integer:
            guard let int = exactInteger(value) else {
                throw VCardError.invalidFormat("jCard integer value is not an integer in range")
            }
            return String(int)
        case .float:
            guard let double = value as? Double, double.isFinite else {
                throw VCardError.invalidFormat("jCard float value is not a finite number")
            }
            return String(double)
        default:
            // text, uri, base64, date, dateTime, dateTimeStamp, time
            if let separator = VCardText.componentSeparator(of: propertyName), representation == .text {
                return try parseTextComponents(values, separator: separator)
            }
            guard let string = value as? String else {
                throw VCardError.invalidFormat("jCard value of \(propertyName.lowercased()) is not a string")
            }
            return ValueFormat.toBasic(string, representation: representation)
        }
    }

    /// `ORG`/`GENDER` (a string or an array of component strings) and
    /// `CATEGORIES`/`NICKNAME` (one string per item): every component is
    /// escaped on its own and joined with the property's separator.
    private static func parseTextComponents(_ values: [Any], separator: Character) throws -> String {
        var items: [String] = []
        for value in values {
            if let string = value as? String {
                items.append(string)
            } else if let array = value as? [Any] {
                for element in array { items.append(try textMember(element)) }
            } else {
                throw VCardError.invalidFormat("jCard structured value member is not a string")
            }
        }
        return VCardText.join(items, separator: separator)
    }

    /// Parses a structured `N` value (an array of 5 elements) back to the
    /// raw vCard string, escaping each component.
    private static func parseStructuredName(_ value: Any) throws -> String {
        if let string = value as? String { return string }
        guard let array = value as? [Any], array.count == 5 else {
            throw VCardError.invalidFormat("jCard N value is not an array of 5 components")
        }
        return try [
            VCardText.escape(textMember(array[0])),
            VCardText.escape(textMember(array[1])),
            joinList(array[2]),
            joinList(array[3]),
            joinList(array[4]),
        ].joined(separator: ";")
    }

    /// Parses a structured `ADR` value (an array of 7 elements) back to the
    /// raw vCard string, escaping each component.
    private static func parseStructuredAddress(_ value: Any) throws -> String {
        if let string = value as? String { return string }
        guard let array = value as? [Any], array.count == 7 else {
            throw VCardError.invalidFormat("jCard ADR value is not an array of 7 components")
        }
        return try array.map { try joinList($0) }.joined(separator: ";")
    }

    /// Parses a `TEL` value with `VALUE=tel-pi` (an array of 2 elements:
    /// tel and params) back to the raw vCard string.
    private static func parseTelPi(_ value: Any) throws -> String {
        if let string = value as? String { return string }
        guard let array = value as? [Any], array.count == 2 else {
            throw VCardError.invalidFormat("jCard tel-pi value is not an array of 2 strings")
        }
        let tel = try textMember(array[0])
        let params = try textMember(array[1])
        return params.isEmpty ? tel : "\(tel);\(params)"
    }

    /// Parses an array of strings (`CAL-ADDRESS`, `CAR-D`) back to the raw
    /// vCard string.
    private static func parseJoined(_ value: Any, separator: String, what: String) throws -> String {
        if let string = value as? String { return string }
        guard let array = value as? [Any] else {
            throw VCardError.invalidFormat("jCard \(what) value is not an array of strings")
        }
        return try array.map { try textMember($0) }.joined(separator: separator)
    }

    /// Joins a list component (a string or an array of strings) with
    /// commas, escaping each item.
    private static func joinList(_ value: Any) throws -> String {
        if let array = value as? [Any] {
            return try array.map { VCardText.escape(try textMember($0)) }.joined(separator: ",")
        }
        return VCardText.escape(try textMember(value))
    }

    /// A string member of an array value; null is an empty string, anything
    /// else that is not a string is an error.
    private static func textMember(_ value: Any) throws -> String {
        if let string = value as? String { return string }
        if value is NSNull { return "" }
        throw VCardError.invalidFormat("jCard array member is not a string")
    }
}

/// Errors thrown by the jCard and xCard parsers and by the serializers.
public enum VCardError: Error, Equatable {
    /// The input is not well-formed jCard or xCard.
    case invalidFormat(String)
    /// The card holds text that the target version cannot represent, and
    /// the serializer is in `.strict` mode.
    case unrepresentable(String)
}
