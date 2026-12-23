/// The type of a property's value (RFC 6350 section 4).
public enum VCardValueType: Sendable, Hashable {
    case text
    case uri
    case date
    case time
    case dateTime
    case dateAndOrTime
    case timestamp
    case boolean
    case integer
    case float
    case utcOffset
    case languageTag
    /// Any other `VALUE`, by its lowercase name.
    case other(String)

    /// The type that a `VALUE` parameter (in any case) names.
    public init(_ identifier: String) {
        switch identifier.lowercased() {
        case "text": self = .text
        case "uri": self = .uri
        case "date": self = .date
        case "time": self = .time
        case "date-time": self = .dateTime
        case "date-and-or-time": self = .dateAndOrTime
        case "timestamp": self = .timestamp
        case "boolean": self = .boolean
        case "integer": self = .integer
        case "float": self = .float
        case "utc-offset": self = .utcOffset
        case "language-tag": self = .languageTag
        case let name: self = .other(name)
        }
    }

    /// The lowercase name of the type, as jCard and xCard write it.
    public var identifier: String {
        switch self {
        case .text: return "text"
        case .uri: return "uri"
        case .date: return "date"
        case .time: return "time"
        case .dateTime: return "date-time"
        case .dateAndOrTime: return "date-and-or-time"
        case .timestamp: return "timestamp"
        case .boolean: return "boolean"
        case .integer: return "integer"
        case .float: return "float"
        case .utcOffset: return "utc-offset"
        case .languageTag: return "language-tag"
        case .other(let name): return name
        }
    }

    /// The type that the values of a property have without a `VALUE`
    /// parameter, or `nil` for a property that no vCard RFC defines.
    ///
    /// Covers RFC 6350 and its extensions (RFC 6474, 6715, 8605, and 9554),
    /// and the text properties that only 3.0 and 2.1 have.
    public static func defaultType(for propertyName: String) -> VCardValueType? {
        switch propertyName.uppercased() {
        case "ADR", "CATEGORIES", "CLIENTPIDMAP", "EMAIL", "FN", "GENDER", "KIND", "N", "NICKNAME",
             "NOTE", "ORG", "PRODID", "ROLE", "TEL", "TITLE", "TZ", "VERSION", "XML",
             "BIRTHPLACE", "DEATHPLACE", "EXPERTISE", "HOBBY", "INTEREST", "GRAMGENDER", "PRONOUNS",
             "AGENT", "CLASS", "LABEL", "MAILER", "NAME", "PROFILE", "SORT-STRING":
            return .text
        case "CALADRURI", "CALURI", "FBURL", "GEO", "IMPP", "KEY", "LOGO", "MEMBER", "PHOTO",
             "RELATED", "SOUND", "SOURCE", "UID", "URL",
             "CONTACT-URI", "ORG-DIRECTORY", "SOCIALPROFILE":
            return .uri
        case "ANNIVERSARY", "BDAY", "DEATHDATE":
            return .dateAndOrTime
        case "CREATED", "REV":
            return .timestamp
        case "LANG", "LANGUAGE":
            return .languageTag
        default:
            return nil
        }
    }
}

/// How `VCardProperty.value` holds a property's value.
enum ValueForm: Equatable {
    /// One text, without its backslash escapes.
    case text
    /// Text components with a separator between them (`;`, and `,` inside a
    /// component), as written, with their backslash escapes.
    case structured
    /// A list of texts with commas between them, as written, with their
    /// backslash escapes.
    case list
    /// Anything else, as written. No escaping applies.
    case raw

    init(propertyName: String, valueParameter: String?) {
        let known = VCardValueType.defaultType(for: propertyName)
        let type = valueParameter.map { VCardValueType($0) } ?? known
        guard known != nil, type == .text else {
            // For a property that this library doesn't know, a text may be a
            // list or have components, so it stays as written too.
            self = .raw
            return
        }
        switch propertyName.uppercased() {
        case "N", "ADR", "ORG", "GENDER": self = .structured
        case "CATEGORIES", "NICKNAME": self = .list
        case "CLIENTPIDMAP": self = .raw
        default: self = .text
        }
    }
}

extension Array where Element == VCardParameter {
    /// The value of the first parameter with this (uppercase) name.
    func value(named name: String) -> String? {
        first { $0.name.uppercased() == name }?.value
    }
}
