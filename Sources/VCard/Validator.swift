/// A single validation finding for a vCard.
public struct VCardValidationIssue: Sendable, Equatable {
    /// How serious the finding is.
    public enum Severity: Sendable, Equatable, CustomStringConvertible {
        case warning
        case error

        public var description: String {
            switch self {
            case .warning: return "warning"
            case .error: return "error"
            }
        }
    }

    public let severity: Severity
    /// A stable, machine-readable identifier for the rule.
    public let code: String
    /// A human-readable explanation.
    public let message: String
    /// The property the finding is about, if any.
    public let propertyName: String?

    public init(severity: Severity, code: String, message: String,
                propertyName: String? = nil) {
        self.severity = severity
        self.code = code
        self.message = message
        self.propertyName = propertyName
    }
}

/// Checks a vCard against the rules of its version that do not need more than
/// the card: which properties it must have, how often each may be there, and
/// the shape of dates, times, and a few other values.
///
/// The findings are in a fixed order: the properties that must be there, then
/// the ones that are there too often, then the values in the order of the card.
public enum VCardValidator {
    /// Returns all validation findings for a vCard.
    public static func validate(_ vcard: VCard) -> [VCardValidationIssue] {
        requiredIssues(vcard) + (vcard.version == .v4_0 ? repeatedIssues(vcard) : []) + valueIssues(vcard)
    }

    // MARK: - Cardinality

    private static func requiredIssues(_ vcard: VCard) -> [VCardValidationIssue] {
        var issues: [VCardValidationIssue] = []
        func has(_ name: String) -> Bool { vcard.properties.contains { $0.name == name } }
        func require(_ name: String, code: String) {
            guard !has(name) else { return }
            issues.append(VCardValidationIssue(severity: .error, code: code, message: "\(name) property is missing",
                                          propertyName: name))
        }
        require("VERSION", code: "missing-version")
        let versions = vcard.properties.filter { $0.name == "VERSION" }.count
        if versions > 1 {
            issues.append(VCardValidationIssue(
                severity: .error, code: "duplicate-version",
                message: "VERSION property appears \(versions) times; it must appear exactly once",
                propertyName: "VERSION"))
        }
        // RFC 6350 section 6.2.1, RFC 2426 sections 3.1.1 and 3.1.2, and
        // vCard 2.1, where only N is required.
        if vcard.version != .v2_1 { require("FN", code: "missing-fn") }
        if vcard.version != .v4_0 { require("N", code: "missing-n") }
        return issues
    }

    /// The properties with the cardinality `*1`: RFC 6350 section 6, RFC 6474,
    /// and RFC 9554.
    private static let atMostOne = [
        "ANNIVERSARY", "BDAY", "BIRTHPLACE", "CREATED", "DEATHDATE", "DEATHPLACE", "GENDER", "KIND",
        "LANGUAGE", "N", "PRODID", "REV", "UID",
    ]

    private static func repeatedIssues(_ vcard: VCard) -> [VCardValidationIssue] {
        atMostOne.compactMap { name in
            let properties = vcard.properties.filter { $0.name == name }
            // Properties with the same ALTID are forms of one, and count as
            // one (section 5.4).
            let altids = properties.compactMap(\.altid)
            let count = properties.count - altids.count + Set(altids).count
            guard count > 1 else { return nil }
            return VCardValidationIssue(severity: .error, code: "duplicate-property",
                                   message: "\(name) appears \(count) times; it must appear at most once",
                                   propertyName: name)
        }
    }

    // MARK: - Values

    private static func valueIssues(_ vcard: VCard) -> [VCardValidationIssue] {
        let version = vcard.version
        let isGroup = vcard.properties.contains { $0.name == "KIND" && $0.value.lowercased() == "group" }
        var issues: [VCardValidationIssue] = []
        for property in vcard.properties {
            func report(_ code: String, _ message: String) {
                issues.append(VCardValidationIssue(severity: .error, code: code, message: message, propertyName: property.name))
            }
            if let expected = malformedDateType(property, version: version) {
                report("malformed-date", "\(property.name) value \"\(property.value)\" is not a valid \(expected)")
            }
            guard version == .v4_0 else { continue }
            if let pref = property.parameterValue("PREF"), !(Int(pref).map { (1...100).contains($0) } ?? false) {
                report("malformed-pref", "\(property.name) has PREF \"\(pref)\"; it must be a number from 1 to 100")
            }
            if property.name == "GENDER", let sex = property.components.first, !["", "M", "F", "O", "N", "U"].contains(sex) {
                report("malformed-gender", "GENDER has the sex \"\(sex)\"; it must be M, F, O, N, U, or empty")
            }
            if property.name == "MEMBER", !isGroup {
                report("member-without-group", "MEMBER is only for a card whose KIND is group")
            }
        }
        return issues
    }

    /// The name of the date or time type that the value should have and does
    /// not, or `nil` when the value is fine.
    private static func malformedDateType(_ property: VCardProperty, version: VCardVersion) -> String? {
        var type = property.valueType.map { VCardValueType($0) } ?? VCardValueType.defaultType(for: property.name)
        if version != .v4_0 {
            // In 3.0 and 2.1 a time zone is an offset unless it says that it
            // is a text, and a revision can be a date.
            if property.name == "TZ", property.valueType == nil { type = .utcOffset }
            if property.name == "REV" { type = .dateAndOrTime }
        }
        guard let type, let isValid = DateFormat.check(for: type) else { return nil }
        // The older versions also have the extended format.
        let value = version == .v4_0 ? property.value : DateFormat.basic(property.value, type: type)
        let isFine = value.split(separator: ",", omittingEmptySubsequences: false).allSatisfy(isValid)
        return isFine ? nil : type.identifier
    }
}
