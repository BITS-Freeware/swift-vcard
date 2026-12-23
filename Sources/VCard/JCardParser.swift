import Foundation

/// Reads jCard (RFC 7095) JSON into a `VCard` of version 4.0.
public enum JCardParser {
    /// The default limit on how deeply the JSON may nest.
    public static let defaultMaxDepth = 256

    /// Parses a jCard JSON string into a `VCard`.
    ///
    /// - Parameter maxDepth: the deepest array and object nesting accepted;
    ///   deeper input throws before it is handed to the JSON reader.
    /// - Throws: `VCardError.invalidFormat` for text that is not JSON, not a
    ///   jCard, or has a value that does not fit its type.
    public static func parse(_ json: String, maxDepth: Int = defaultMaxDepth) throws -> VCard {
        let data = Data(json.utf8)
        try checkDepth(data, maxDepth: maxDepth)
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw VCardError.invalidFormat("jCard is not valid JSON")
        }
        guard let root = object as? [Any], root.count >= 2, root[0] as? String == "vcard" else {
            throw VCardError.invalidFormat("jCard root is not a vcard array")
        }
        guard let items = root[1] as? [Any] else {
            throw VCardError.invalidFormat("jCard properties is not an array")
        }
        var properties = try items.map(property)
        // The types and the date formats of a jCard are those of 4.0.
        properties.removeAll { $0.name == "VERSION" }
        properties.insert(VCardProperty(group: nil, name: "VERSION", parameters: [], value: "4.0"), at: 0)
        return VCard(properties: properties)
    }

    /// Rejects input whose brackets nest deeper than `maxDepth`, without
    /// recursing. Brackets inside strings do not count.
    private static func checkDepth(_ data: Data, maxDepth: Int) throws {
        var depth = 0
        var inString = false
        var escaped = false
        for byte in data {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == 0x5C {
                    escaped = true
                } else if byte == 0x22 {
                    inString = false
                }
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

    private static func property(_ item: Any) throws -> VCardProperty {
        guard let array = item as? [Any], array.count >= 4 else {
            throw VCardError.invalidFormat("jCard property is not an array of 4 or more elements")
        }
        guard let name = array[0] as? String, !name.isEmpty else {
            throw VCardError.invalidFormat("jCard property name is not a string")
        }
        guard let parameters = array[1] as? [String: Any] else {
            throw VCardError.invalidFormat("jCard parameters of \(name) are not an object")
        }
        guard let type = array[2] as? String else {
            throw VCardError.invalidFormat("jCard type of \(name) is not a string")
        }

        var typed = TypedProperty(group: nil, name: name.uppercased(), parameters: [], type: type,
                                  content: .values([]))
        // An object has no order, so the parameters get a fixed one.
        for key in parameters.keys.sorted() {
            let values = try parameterValues(parameters[key]!, key: key)
            switch key.lowercased() {
            case "group": typed.group = values.first.flatMap { $0.isEmpty ? nil : $0 }
            case "value": break  // the type is what counts
            case let key: typed.parameters.append((key.uppercased(), values))
            }
        }
        let values = array[3...]
        if values.count == 1, let components = values.first as? [Any] {
            typed.content = .structured(try components.map { component in
                try (component as? [Any] ?? [component]).map { try text($0, type: type, name: name) }
            })
        } else {
            typed.content = .values(try values.map { try text($0, type: type, name: name) })
        }
        return VCardProperty(typed)
    }

    private static func parameterValues(_ value: Any, key: String) throws -> [String] {
        let items = value as? [Any] ?? [value]
        return try items.map { item in
            if let string = item as? String { return string }
            if let number = item as? NSNumber { return isBoolean(number) ? "\(number.boolValue)" : number.stringValue }
            throw VCardError.invalidFormat("jCard parameter \(key) is not a string")
        }
    }

    // MARK: - Values

    /// The vCard text of one JSON value.
    private static func text(_ value: Any, type: String, name: String) throws -> String {
        if let string = value as? String {
            return DateFormat.basic(string, type: VCardValueType(type))
        }
        // An empty component of a structured value.
        if value is NSNull, VCardValueType(type) == .text { return "" }
        if let number = value as? NSNumber {
            switch VCardValueType(type) {
            case .boolean where isBoolean(number):
                return number.boolValue ? "true" : "false"
            case .integer where !isBoolean(number):
                if let integer = exactInteger(number) { return integer }
            case .float where !isBoolean(number):
                if let float = plainDecimal(number) { return float }
            default:
                break
            }
        }
        throw VCardError.invalidFormat("jCard value of \(name) does not fit its type, \(type)")
    }

    private static func isBoolean(_ number: NSNumber) -> Bool {
        String(cString: number.objCType) == "c"
    }

    /// A whole number that fits 64 bits, as RFC 6350 has it, also when it has a fraction or an exponent (`1.0` or
    /// `1E2`) and is no larger than 2^53, where a `Double` is exact. Reads the
    /// text of the number, because Foundation on Linux casts a number below
    /// `Int.min` to a wrong value.
    private static func exactInteger(_ number: NSNumber) -> String? {
        let text = number.stringValue
        if let integer = Int64(text) { return String(integer) }
        guard let double = Double(text), double == double.rounded(),
              abs(double) <= 9_007_199_254_740_992 else { return nil }
        return String(Int(double))
    }

    /// A vCard float has no exponent.
    private static func plainDecimal(_ number: NSNumber) -> String? {
        let text = number.stringValue
        guard Double(text)?.isFinite == true else { return nil }
        guard text.lowercased().contains("e") else { return text }
        guard let decimal = Decimal(string: text), !decimal.isNaN else { return nil }
        return "\(decimal)"
    }
}

/// Errors thrown by the jCard and xCard parsers.
public enum VCardError: Error, Equatable {
    case invalidFormat(String)
}
