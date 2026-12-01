import Foundation

/// Converts vCard basic-format values to ISO 8601 extended format (for
/// jCard and xCard serialization) and back (for parsing).
///
/// The conversion is driven by the value representation. Only date, time,
/// date-time, date-and-or-time, date-time-stamp and utc-offset values are
/// reformatted; every other representation is passed through unchanged.

enum ValueFormat {
    /// Converts a model value (vCard basic format) to the extended format
    /// used by jCard and xCard.
    static func toExtended(_ value: String, representation: ValueRepresentation) -> String {
        switch representation {
        case .date:
            return convertDate(value)
        case .time:
            return convertTime(value)
        case .dateTime, .dateTimeStamp:
            return convertDateTime(value)
        default:
            return value
        }
    }

    /// Converts an extended-format value (from jCard or xCard) back to the
    /// vCard basic format stored in the model.
    static func toBasic(_ value: String, representation: ValueRepresentation) -> String {
        switch representation {
        case .date:
            return unconvertDate(value)
        case .time:
            return unconvertTime(value)
        case .dateTime, .dateTimeStamp:
            return unconvertDateTime(value)
        default:
            return value
        }
    }

    // MARK: - Date

    /// `19850412` -> `1985-04-12`, `--0203` -> `--02-03`. Reduced and
    /// already-extended forms pass through.
    static func convertDate(_ value: String) -> String {
        // Complete: YYYYMMDD
        if value.count == 8, isDigits(value, 8) {
            return "\(value.prefix(4))-\(value.dropFirst(4).prefix(2))-\(value.suffix(2))"
        }
        // Truncated: --MMDD
        if value.hasPrefix("--"), value.count == 6, isDigits(String(value.dropFirst(2)), 4) {
            return "--\(String(value.dropFirst(2)).prefix(2))-\(value.suffix(2))"
        }
        return value
    }

    /// `1985-04-12` -> `19850412`, `--02-03` -> `--0203`.
    static func unconvertDate(_ value: String) -> String {
        // Complete: YYYY-MM-DD
        if value.count == 10, isDigits(value.replacingOccurrences(of: "-", with: ""), 8) {
            return value.replacingOccurrences(of: "-", with: "")
        }
        // Truncated: --MM-DD
        if value.hasPrefix("--"), value.count == 8,
           isDigits(String(value.dropFirst(2)).replacingOccurrences(of: "-", with: ""), 4) {
            return "--" + String(value.dropFirst(2)).replacingOccurrences(of: "-", with: "")
        }
        return value
    }

    // MARK: - Time

    /// `1430` -> `14:30`, `143000` -> `14:30:00`, `1430-0500` ->
    /// `14:30:00-05:00`. Reduced and truncated forms pass through.
    static func convertTime(_ value: String) -> String {
        let (timePart, zone) = splitZone(value)
        var converted = convertTimePart(timePart)
        converted += convertZone(zone)
        return converted
    }

    /// `14:30` -> `1430`, `14:30:00` -> `143000`, `14:30:00-05:00` ->
    /// `143000-0500`.
    static func unconvertTime(_ value: String) -> String {
        let (timePart, zone) = splitZone(value)
        var converted = unconvertTimePart(timePart)
        converted += unconvertZone(zone)
        return converted
    }

    /// Converts the numeric part of a time value (no zone).
    private static func convertTimePart(_ part: String) -> String {
        // Complete: HHMMSS
        if part.count == 6, isDigits(part, 6) {
            return "\(part.prefix(2)):\(part.dropFirst(2).prefix(2)):\(part.suffix(2))"
        }
        // Reduced: HHMM
        if part.count == 4, isDigits(part, 4) {
            return "\(part.prefix(2)):\(part.suffix(2))"
        }
        return part
    }

    private static func unconvertTimePart(_ part: String) -> String {
        // Complete: HH:MM:SS
        if part.count == 8, isDigits(part.replacingOccurrences(of: ":", with: ""), 6) {
            return part.replacingOccurrences(of: ":", with: "")
        }
        // Reduced: HH:MM
        if part.count == 5, isDigits(part.replacingOccurrences(of: ":", with: ""), 4) {
            return part.replacingOccurrences(of: ":", with: "")
        }
        return part
    }

    // MARK: - Date-time

    /// `20090808T1430-0500` -> `2009-08-08T14:30:00-05:00`. A date-only
    /// value (no `T`) is converted as a date.
    static func convertDateTime(_ value: String) -> String {
        guard let tIndex = value.firstIndex(of: "T") else {
            return convertDate(value)
        }
        let datePart = String(value[..<tIndex])
        let timePart = String(value[value.index(after: tIndex)...])
        return convertDate(datePart) + "T" + convertTime(timePart)
    }

    /// `2009-08-08T14:30:00-05:00` -> `20090808T143000-0500`.
    static func unconvertDateTime(_ value: String) -> String {
        guard let tIndex = value.firstIndex(of: "T") else {
            return unconvertDate(value)
        }
        let datePart = String(value[..<tIndex])
        let timePart = String(value[value.index(after: tIndex)...])
        return unconvertDate(datePart) + "T" + unconvertTime(timePart)
    }

    // MARK: - UTC offset

    /// `-0500` -> `-05:00`, `+05` -> `+05`.
    static func convertUtcOffset(_ value: String) -> String {
        convertZone(value)
    }

    /// `-05:00` -> `-0500`, `+05` -> `+05`.
    static func unconvertUtcOffset(_ value: String) -> String {
        unconvertZone(value)
    }

    // MARK: - Zone helpers

    /// Splits a time value into its numeric part and zone designator.
    /// The zone is a trailing `Z`, `+HHMM`, `+HH`, `-HHMM` or `-HH`.
    private static func splitZone(_ value: String) -> (String, String) {
        guard let last = value.last else { return (value, "") }
        // Trailing Z
        if last == "Z" {
            return (String(value.dropLast()), "Z")
        }
        // Trailing +/- offset: sign followed by 2 or 4 digits.
        if last.isNumber {
            // Find the sign that starts the zone: the last + or - that is
            // followed only by digits to the end.
            var index = value.index(before: value.endIndex)
            while index > value.startIndex {
                let c = value[index]
                if c == "+" || c == "-" {
                    let offset = String(value[index...])
                    let digits = offset.dropFirst()
                    if (digits.count == 2 || digits.count == 4), digits.allSatisfy(\.isNumber) {
                        return (String(value[..<index]), offset)
                    }
                    break
                }
                index = value.index(before: index)
            }
        }
        return (value, "")
    }

    /// `+0500` -> `+05:00`, `-0500` -> `-05:00`. `+05`, `-05`, `Z` pass
    /// through.
    private static func convertZone(_ zone: String) -> String {
        guard zone.count >= 4, zone.first == "+" || zone.first == "-" else {
            return zone
        }
        let sign = zone.prefix(1)
        let digits = zone.dropFirst()
        if digits.count == 4, digits.allSatisfy(\.isNumber) {
            return "\(sign)\(digits.prefix(2)):\(digits.suffix(2))"
        }
        return zone
    }

    /// `+05:00` -> `+0500`, `-05:00` -> `-0500`.
    private static func unconvertZone(_ zone: String) -> String {
        guard zone.count >= 5, zone.first == "+" || zone.first == "-" else {
            return zone
        }
        return zone.replacingOccurrences(of: ":", with: "")
    }

    // MARK: - Digit checks

    /// True when `value` has exactly `count` characters and all are digits.
    private static func isDigits(_ value: String, _ count: Int) -> Bool {
        value.count == count && value.allSatisfy(\.isNumber)
    }
}
