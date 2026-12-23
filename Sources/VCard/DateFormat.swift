/// Converts dates and times between the basic format of vCard and xCard
/// (`19850412T232050-0500`) and the extended format of jCard
/// (`1985-04-12T23:20:50-05:00`), as RFC 7095 section 3.5 shows. A text in no
/// known shape stays as it is.
enum DateFormat {
    static func extended(_ value: String, type: VCardValueType) -> String {
        convert(value, type: type, date: extendedDate, time: extendedTime, zone: extendedZone)
    }

    static func basic(_ value: String, type: VCardValueType) -> String {
        convert(value, type: type, date: basicDate, time: { $0.filter { $0 != ":" } }, zone: { $0.filter { $0 != ":" } })
    }

    private static func convert(
        _ value: String, type: VCardValueType,
        date: (Substring) -> String, time: (Substring) -> String, zone: (Substring) -> String
    ) -> String {
        func timeWithZone(_ text: Substring) -> String {
            let (clock, offset) = splitZone(text)
            guard isShape(clock, "0123456789:-") else { return String(text) }
            return time(clock) + zone(offset)
        }
        switch type {
        case .date:
            return date(value[...])
        case .time:
            return timeWithZone(value[...])
        case .utcOffset:
            return zone(value[...])
        case .dateTime, .dateAndOrTime, .timestamp:
            guard let t = value.firstIndex(of: "T") else { return date(value[...]) }
            return date(value[..<t]) + "T" + timeWithZone(value[value.index(after: t)...])
        default:
            return value
        }
    }

    // MARK: - Parts

    private static func extendedDate(_ text: Substring) -> String {
        if isShape(text, digits: 8) {
            return "\(text.prefix(4))-\(text.dropFirst(4).prefix(2))-\(text.suffix(2))"
        }
        if text.hasPrefix("--"), isShape(text.dropFirst(2), digits: 4) {
            return "\(text.prefix(4))-\(text.suffix(2))"
        }
        return String(text)
    }

    private static func basicDate(_ text: Substring) -> String {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        // YYYY-MM-DD, but not the reduced YYYY-MM, which has no basic format.
        if parts.count == 3, isShape(parts[0], digits: 4), isShape(parts[1], digits: 2), isShape(parts[2], digits: 2) {
            return parts.joined()
        }
        // --MM-DD
        if parts.count == 4, parts[0].isEmpty, parts[1].isEmpty,
           isShape(parts[2], digits: 2), isShape(parts[3], digits: 2) {
            return "--" + parts[2] + parts[3]
        }
        return String(text)
    }

    private static func extendedTime(_ text: Substring) -> String {
        // hhmmss, hhmm, or -mmss
        let dashes = text.prefix { $0 == "-" }
        let digits = text.dropFirst(dashes.count)
        guard isShape(digits, digits: 6) || isShape(digits, digits: 4) else { return String(text) }
        var out = String(dashes)
        for (i, digit) in digits.enumerated() {
            if i > 0, i.isMultiple(of: 2) { out.append(":") }
            out.append(digit)
        }
        return out
    }

    private static func extendedZone(_ text: Substring) -> String {
        guard text.count == 5, isShape(text.dropFirst(), digits: 4) else { return String(text) }
        return "\(text.prefix(3)):\(text.suffix(2))"
    }

    /// Splits a time from the `Z` or the offset after it. The dashes at the
    /// start of a truncated time (`-2050`) are not an offset.
    static func splitZone(_ text: Substring) -> (Substring, Substring) {
        if text.hasSuffix("Z") { return (text.dropLast(), text.suffix(1)) }
        guard let sign = text.lastIndex(where: { $0 == "+" || $0 == "-" }), sign > text.startIndex,
              isShape(text[text.index(before: sign)...].prefix(1), digits: 1) else { return (text, "") }
        return (text[..<sign], text[sign...])
    }

    // MARK: - Shapes

    static func isShape(_ text: Substring, digits count: Int) -> Bool {
        text.utf8.count == count && text.utf8.allSatisfy { (0x30...0x39).contains($0) }
    }

    private static func isShape(_ text: Substring, _ allowed: String) -> Bool {
        text.allSatisfy(allowed.contains)
    }
}
