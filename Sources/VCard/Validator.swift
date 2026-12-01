import Foundation

/// A single validation finding for a vCard.
public struct ValidationIssue: Sendable, Equatable {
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

/// Validates a vCard against the RFC 6350 rules that are practical to check
/// statically: property cardinality, the recommended `FN` property, and the
/// shape of date/time values.
///
/// Findings are returned in a stable order (cardinality, then `FN`, then
/// dates) so tests can compare them directly.
public enum Validator {
    /// Returns all validation findings for a vCard.
    public static func validate(_ vcard: VCard) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        issues += cardinalityIssues(vcard)
        issues += missingFNIssue(vcard)
        issues += dateIssues(vcard)
        return issues
    }

    // MARK: - Cardinality

    /// Properties that must appear at most once (RFC 6350 Section 6.2).
    private static let atMostOne: Set<String> = [
        "UID", "N", "FN", "ORG", "BDAY", "ANNIVERSARY", "ADR",
        "PHOTO", "SOUND", "LOGO", "NOTE", "REV", "TZ", "LANG",
        "TITLE", "ROLE"
    ]

    private static func cardinalityIssues(_ vcard: VCard) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        var counts: [String: Int] = [:]
        for property in vcard.properties {
            counts[property.name, default: 0] += 1
        }
        // VERSION must appear exactly once.
        let versionCount = counts["VERSION", default: 0]
        if versionCount == 0 {
            issues.append(ValidationIssue(
                severity: .error, code: "missing-version",
                message: "VERSION property is missing",
                propertyName: "VERSION"))
        } else if versionCount > 1 {
            issues.append(ValidationIssue(
                severity: .error, code: "duplicate-version",
                message: "VERSION property appears \(versionCount) times; it must appear exactly once",
                propertyName: "VERSION"))
        }
        // The at-most-one properties must not appear more than once.
        for name in atMostOne.sorted() {
            let count = counts[name, default: 0]
            if count > 1 {
                issues.append(ValidationIssue(
                    severity: .error, code: "duplicate-property",
                    message: "\(name) appears \(count) times; it must appear at most once",
                    propertyName: name))
            }
        }
        return issues
    }

    // MARK: - FN

    /// `FN` is optional but recommended (RFC 6350 Section 6.3.2). A vCard
    /// without one gets a warning.
    private static func missingFNIssue(_ vcard: VCard) -> [ValidationIssue] {
        let hasFN = vcard.properties.contains { $0.name == "FN" }
        guard !hasFN else { return [] }
        return [ValidationIssue(
            severity: .warning, code: "missing-fn",
            message: "FN property is missing; a friendly name is recommended",
            propertyName: "FN")]
    }

    // MARK: - Dates

    /// Checks the shape of date/time values for the properties whose value
    /// type is date-based.
    private static func dateIssues(_ vcard: VCard) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        for property in vcard.properties {
            let name = property.name.uppercased()
            switch name {
            case "BDAY", "ANNIVERSARY":
                if !isValidDateAndOrTime(property.value) {
                    issues.append(ValidationIssue(
                        severity: .error, code: "malformed-date",
                        message: "\(name) value \"\(property.value)\" is not a valid date-and-or-time",
                        propertyName: name))
                }
            case "REV":
                if !isValidDateTimeStamp(property.value) {
                    issues.append(ValidationIssue(
                        severity: .error, code: "malformed-date",
                        message: "REV value \"\(property.value)\" is not a valid date-time-stamp",
                        propertyName: name))
                }
            case "TZ":
                if !isValidUtcOffset(property.value) {
                    issues.append(ValidationIssue(
                        severity: .error, code: "malformed-date",
                        message: "TZ value \"\(property.value)\" is not a valid utc-offset",
                        propertyName: name))
                }
            default:
                break
            }
        }
        return issues
    }
}

// MARK: - Date shape checks
//
// These validate the vCard *basic* format (the form stored in the model):
// dates as `YYYYMMDD` or `--MMDD`, times as `HHMM`/`HHMMSS` with an
// optional zone, and date-times as date + `T` + time.

/// A date-and-or-time value: a date, a time, or a date followed by a time.
func isValidDateAndOrTime(_ value: String) -> Bool {
    if value.isEmpty { return false }
    if let tIndex = value.firstIndex(of: "T") {
        let datePart = String(value[..<tIndex])
        let timePart = String(value[value.index(after: tIndex)...])
        return isValidDate(datePart) && isValidTime(timePart)
    }
    // No T: either a plain date or a plain time.
    return isValidDate(value) || isValidTime(value)
}

/// A date-time-stamp value: a date-time with a `Z` zone (RFC 3339).
func isValidDateTimeStamp(_ value: String) -> Bool {
    guard let tIndex = value.firstIndex(of: "T") else { return false }
    let datePart = String(value[..<tIndex])
    let timePart = String(value[value.index(after: tIndex)...])
    guard isValidDate(datePart), isValidTime(timePart) else { return false }
    // The zone must be present and be `Z` or a numeric offset.
    guard let zone = trailingZone(of: timePart), !zone.isEmpty else { return false }
    return zone == "Z" || isNumericOffset(zone)
}

/// A utc-offset value: `+HHMM`, `-HHMM`, `+HH` or `-HH`.
func isValidUtcOffset(_ value: String) -> Bool {
    isNumericOffset(value)
}

/// A date: `YYYYMMDD` (8 digits) or `--MMDD` (two dashes + 4 digits).
private func isValidDate(_ value: String) -> Bool {
    if value.count == 8, isAllDigits(value) {
        // YYYY MM DD
        return field(value, at: 4, in: 1...12) && field(value, at: 6, in: 1...31)
    }
    if value.hasPrefix("--"), value.count == 6,
       isAllDigits(String(value.dropFirst(2))) {
        // -- MM DD
        return field(value, at: 2, in: 1...12) && field(value, at: 4, in: 1...31)
    }
    return false
}

/// A time: `HHMM` or `HHMMSS`, with an optional trailing zone.
private func isValidTime(_ value: String) -> Bool {
    let (timePart, zone) = splitTrailingZone(value)
    guard zone.isEmpty || zone == "Z" || isNumericOffset(zone) else { return false }
    if timePart.count == 4, isAllDigits(timePart) {
        // HH MM
        return field(timePart, at: 0, in: 0...23) && field(timePart, at: 2, in: 0...59)
    }
    if timePart.count == 6, isAllDigits(timePart) {
        // HH MM SS
        return field(timePart, at: 0, in: 0...23)
            && field(timePart, at: 2, in: 0...59)
            && field(timePart, at: 4, in: 0...59)
    }
    return false
}

// MARK: - Helpers

/// True when every character is an ASCII digit.
private func isAllDigits(_ value: String) -> Bool {
    !value.isEmpty && value.allSatisfy { $0.isASCII && $0.isNumber }
}

/// True when the value is a numeric zone offset: `+HHMM` or `-HHMM`.
/// (RFC 6350 `utc-offset` / `time-zone` require exactly four digits.)
private func isNumericOffset(_ value: String) -> Bool {
    guard let first = value.first, first == "+" || first == "-" else { return false }
    let digits = String(value.dropFirst())
    return digits.count == 4 && isAllDigits(digits)
}

/// Splits a time value into its numeric part and a trailing zone (`Z`,
/// `+HHMM`, `-HHMM`, `+HH` or `-HH`).
private func splitTrailingZone(_ value: String) -> (String, String) {
    if value.hasSuffix("Z") {
        return (String(value.dropLast()), "Z")
    }
    guard let last = value.last, last.isNumber else { return (value, "") }
    var index = value.index(before: value.endIndex)
    while index > value.startIndex {
        let c = value[index]
        if c == "+" || c == "-" {
            let offset = String(value[index...])
            let digits = String(offset.dropFirst())
            if (digits.count == 2 || digits.count == 4) && isAllDigits(digits) {
                return (String(value[..<index]), offset)
            }
            break
        }
        index = value.index(before: index)
    }
    return (value, "")
}

/// Returns the trailing zone of a time value, or `nil` when there is none.
private func trailingZone(of value: String) -> String? {
    let (_, zone) = splitTrailingZone(value)
    return zone.isEmpty ? nil : zone
}

/// Reads the two-digit field starting at `offset` in a packed numeric
/// value and checks it is within `range`.
private func field(_ value: String, at offset: Int, in range: ClosedRange<Int>) -> Bool {
    let start = value.index(value.startIndex, offsetBy: offset)
    guard value.index(start, offsetBy: 2, limitedBy: value.endIndex) != nil else {
        return false
    }
    let end = value.index(start, offsetBy: 2)
    guard let fieldValue = Int(value[start..<end]) else { return false }
    return range.contains(fieldValue)
}
