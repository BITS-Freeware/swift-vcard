/// The shapes of dates and times in RFC 6350 section 4.3, in the basic format.
extension DateFormat {
    /// The check for the values of a type, or `nil` for one that is not a date
    /// or a time.
    static func check(for type: VCardValueType) -> ((Substring) -> Bool)? {
        switch type {
        case .date: return isDate
        case .time: return { isTime($0) }
        case .dateTime: return isDateTime
        case .dateAndOrTime:
            return { $0.first == "T" ? isTime($0.dropFirst()) : isDateTime($0) || isDate($0) }
        case .timestamp: return isTimestamp
        case .utcOffset: return isOffset
        default: return nil
        }
    }

    /// `yyyymmdd`, `yyyy`, `yyyy-mm`, `--mmdd`, `--mm`, or `---dd`.
    private static func isDate(_ text: Substring) -> Bool {
        if isWholeDate(text) || isShape(text, digits: 4) { return true }
        if text.hasPrefix("--") { return isShape(text.dropFirst(2), digits: 2) && isIn(1...12, text.dropFirst(2)) }
        return text.utf8.count == 7 && isShape(text.prefix(4), digits: 4) && text.dropFirst(4).first == "-"
            && isIn(1...12, text.suffix(2))
    }

    /// A date that a time can follow: `yyyymmdd`, `--mmdd`, or `---dd`.
    private static func isWholeDate(_ text: Substring) -> Bool {
        if text.hasPrefix("---") { return isIn(1...31, text.dropFirst(3)) }
        let year: Int?
        let rest: Substring
        if text.hasPrefix("--") {
            (year, rest) = (nil, text.dropFirst(2))
        } else {
            guard isShape(text, digits: 8) else { return false }
            (year, rest) = (Int(text.prefix(4)), text.dropFirst(4))
        }
        guard isShape(rest, digits: 4), let month = Int(rest.prefix(2)), let day = Int(rest.suffix(2)),
              (1...12).contains(month) else { return false }
        // Without a year, February can have 29 days.
        let isLeap = year.map { $0.isMultiple(of: 4) && (!$0.isMultiple(of: 100) || $0.isMultiple(of: 400)) } ?? true
        let days = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...days[month - 1]).contains(day)
    }

    /// `hh`, `hhmm`, or `hhmmss`, or without its first parts, `-mm`, `-mmss`,
    /// or `--ss`; then a zone.
    private static func isTime(_ text: Substring, truncated: Bool = true) -> Bool {
        let (clock, zone) = splitZone(text)
        guard zone.isEmpty || zone == "Z" || isOffset(zone) else { return false }
        let dashes = clock.prefix { $0 == "-" }.count
        guard dashes == 0 || (truncated && dashes <= 2) else { return false }
        let digits = clock.dropFirst(dashes)
        let count = digits.utf8.count
        guard count >= 2, count.isMultiple(of: 2), count / 2 + dashes <= 3, isShape(digits, digits: count) else { return false }
        // A second of 60 is a leap second.
        let ranges = [0...23, 0...59, 0...60].dropFirst(dashes)
        return zip(ranges, stride(from: 0, to: count, by: 2)).allSatisfy { range, i in
            isIn(range, digits.dropFirst(i).prefix(2))
        }
    }

    private static func isDateTime(_ text: Substring) -> Bool {
        guard let t = text.firstIndex(of: "T") else { return false }
        return isWholeDate(text[..<t]) && isTime(text[text.index(after: t)...], truncated: false)
    }

    private static func isTimestamp(_ text: Substring) -> Bool {
        isDateTime(text) && isShape(text.prefix(8), digits: 8) && isShape(text.dropFirst(9).prefix(6), digits: 6)
    }

    /// `+hh`, `+hhmm`, or the same with a minus.
    static func isOffset(_ text: Substring) -> Bool {
        guard text.first == "+" || text.first == "-" else { return false }
        let digits = text.dropFirst()
        guard isShape(digits, digits: 2) || isShape(digits, digits: 4) else { return false }
        return isIn(0...23, digits.prefix(2)) && (digits.count == 2 || isIn(0...59, digits.suffix(2)))
    }

    private static func isIn(_ range: ClosedRange<Int>, _ digits: Substring) -> Bool {
        isShape(digits, digits: 2) && Int(digits).map(range.contains) == true
    }
}
