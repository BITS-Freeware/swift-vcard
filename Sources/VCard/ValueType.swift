import Foundation

/// The value type of a vCard property, per RFC 6350 Section 6.1.
///
/// The type is read from the `VALUE` parameter when present, or from a
/// property-name default otherwise. `unknown` is used for `X-` properties
/// and unrecognized types; it behaves like `text`.
public enum ValueType: Sendable, Equatable, Hashable {
    case text
    case structuredText
    case date
    case dateTime
    case dateAndOrTime
    case time
    case dateTimeStamp
    case uri
    case uriOrTel
    case telPi
    case telUri
    case uriOrTelPi
    case boolean
    case integer
    case float
    case languageTag
    case calAddress
    case carD
    case base64
    case utcOffset
    case unknown

    /// Parses a `VALUE` parameter value or type identifier (case-insensitive).
    public init?(valueString: String) {
        switch valueString.uppercased() {
        case "TEXT": self = .text
        case "STRUCTURED-TEXT": self = .structuredText
        case "DATE": self = .date
        case "DATE-TIME": self = .dateTime
        case "DATE-AND-OR-TIME": self = .dateAndOrTime
        case "TIME": self = .time
        case "DATE-TIME-STAMP", "TIMESTAMP": self = .dateTimeStamp
        case "URI": self = .uri
        case "URI-OR-TEL": self = .uriOrTel
        case "TEL-PI": self = .telPi
        case "TEL-URI": self = .telUri
        case "URI-OR-TEL-PI": self = .uriOrTelPi
        case "BOOLEAN": self = .boolean
        case "INTEGER": self = .integer
        case "FLOAT": self = .float
        case "LANGUAGE-TAG": self = .languageTag
        case "CAL-ADDRESS": self = .calAddress
        case "CAR-D": self = .carD
        case "BASE64": self = .base64
        case "UTC-OFFSET": self = .utcOffset
        default: return nil
        }
    }

    /// The `VALUE` parameter value / type identifier for this type.
    public var valueString: String {
        switch self {
        case .text: return "TEXT"
        case .structuredText: return "STRUCTURED-TEXT"
        case .date: return "DATE"
        case .dateTime: return "DATE-TIME"
        case .dateAndOrTime: return "DATE-AND-OR-TIME"
        case .time: return "TIME"
        case .dateTimeStamp: return "DATE-TIME-STAMP"
        case .uri: return "URI"
        case .uriOrTel: return "URI-OR-TEL"
        case .telPi: return "TEL-PI"
        case .telUri: return "TEL-URI"
        case .uriOrTelPi: return "URI-OR-TEL-PI"
        case .boolean: return "BOOLEAN"
        case .integer: return "INTEGER"
        case .float: return "FLOAT"
        case .languageTag: return "LANGUAGE-TAG"
        case .calAddress: return "CAL-ADDRESS"
        case .carD: return "CAR-D"
        case .base64: return "BASE64"
        case .utcOffset: return "UTC-OFFSET"
        case .unknown: return "TEXT"
        }
    }
}

/// The shape a value takes in jCard (JSON) and xCard (XML).
///
/// Derived from `ValueType` plus the property name. `text` is the safe
/// default for unknown types.
public enum ValueRepresentation: Sendable, Equatable {
    case text
    case structuredName
    case structuredAddress
    case structuredOrg
    case telPi
    case base64
    case date
    case dateTime
    case dateTimeStamp
    case time
    case boolean
    case integer
    case float
    case uri
    case vCalAddress
    case carD

    /// Derives the representation from a value type and property name.
    init(valueType: ValueType, propertyName: String) {
        switch valueType {
        case .structuredText:
            switch propertyName.uppercased() {
            case "N": self = .structuredName
            case "ADR": self = .structuredAddress
            default: self = .text
            }
        case .telPi:
            self = .telPi
        case .base64:
            self = .base64
        case .date:
            self = .date
        case .dateTime:
            self = .dateTime
        case .dateTimeStamp:
            self = .dateTimeStamp
        case .time:
            self = .time
        case .boolean:
            self = .boolean
        case .integer:
            self = .integer
        case .float:
            self = .float
        case .uri, .uriOrTel, .telUri, .uriOrTelPi:
            self = .uri
        case .calAddress:
            self = .vCalAddress
        case .carD:
            self = .carD
        case .text, .languageTag, .dateAndOrTime, .utcOffset, .unknown:
            self = .text
        }
    }
}

/// The default value type for a property name, per RFC 6350 Section 6.1.
///
/// Note: for structured-text properties (N, ADR, ORG) the default is
/// `structuredText`; the jCard/xCard type identifier for these is
/// "text" (handled by `typeIdentifier`). Properties not in the table
/// default to `text`.
public func defaultValueType(for propertyName: String) -> ValueType {
    switch propertyName.uppercased() {
    case "N", "ADR", "ORG": return .structuredText
    case "TEL": return .telPi
    case "EMAIL": return .text
    case "IMPP": return .uri
    case "URL": return .uri
    case "GEO": return .uri
    case "KEY": return .uri
    case "SOURCE": return .uri
    case "PHOTO": return .uri
    case "LOGO": return .uri
    case "SOUND": return .uri
    case "MEMBER": return .uri
    case "RELATED": return .uri
    case "UID": return .uri
    case "FBURL": return .uri
    case "CALADRURI": return .uri
    case "CALURI": return .uri
    case "BDAY": return .dateAndOrTime
    case "ANNIVERSARY": return .dateAndOrTime
    case "REV": return .dateTimeStamp
    case "LANG": return .languageTag
    case "TZ": return .utcOffset
    default: return .text
    }
}

/// Determines the value type of a property: from the `VALUE` parameter when
/// present, otherwise from the property-name default.
public func valueType(of property: Property) -> ValueType {
    if let valueString = property.valueType,
       let type = ValueType(valueString: valueString) {
        return type
    }
    return defaultValueType(for: property.name)
}

/// Determines the value representation of a property.
public func valueRepresentation(of property: Property) -> ValueRepresentation {
    ValueRepresentation(valueType: valueType(of: property),
                        propertyName: property.name)
}

/// The value representation for a property given its name and type
/// identifier (as seen in jCard/xCard). N and ADR are always structured,
/// regardless of the type identifier (which is "text" for them, per
/// RFC 7095 Appendix B). Every other property derives its representation
/// from the type identifier.
public func representationFor(name propertyName: String, typeIdentifier: String) -> ValueRepresentation {
    switch propertyName.uppercased() {
    case "N": return .structuredName
    case "ADR": return .structuredAddress
    default:
        let type = ValueType(valueString: typeIdentifier) ?? .unknown
        return ValueRepresentation(valueType: type, propertyName: propertyName)
    }
}

/// The jCard value representation for a property. TEL with `VALUE=tel-pi`
/// is a tel-pi array; every other property uses the standard representation
/// (which for TEL with `VALUE=uri` is `.uri`, a plain string).
public func jcardRepresentation(of property: Property) -> ValueRepresentation {
    if property.name.uppercased() == "TEL",
       let valueString = property.valueType,
       valueString.uppercased() == "TEL-PI" {
        return .telPi
    }
    return valueRepresentation(of: property)
}

/// The jCard/xCard type identifier for a property: the `VALUE` parameter
/// value when present, else the property-name default. Structured-text
/// properties (N, ADR, ORG) use "text" (matching RFC 7095 Appendix B).
public func typeIdentifier(of property: Property) -> String {
    if let valueString = property.valueType {
        return valueString.lowercased()
    }
    let name = property.name.uppercased()
    switch name {
    case "N", "ADR", "ORG": return "text"
    case "TZ": return "utc-offset"
    default:
        return defaultValueType(for: name).valueString.lowercased()
    }
}

/// The property-name default type identifier used by `typeIdentifier(of:)`
/// when a property has no `VALUE` parameter. This is the exact inverse
/// helper the jCard and xCard parsers use to decide whether to reconstruct
/// a `VALUE` parameter: a `VALUE` parameter is present in the original vCard
/// iff the type identifier differs from this default.
public func typeIdentifierDefault(for propertyName: String) -> String {
    let name = propertyName.uppercased()
    switch name {
    case "N", "ADR", "ORG": return "text"
    case "TZ": return "utc-offset"
    default:
        return defaultValueType(for: name).valueString.lowercased()
    }
}
