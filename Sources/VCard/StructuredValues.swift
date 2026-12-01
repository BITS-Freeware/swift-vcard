/// A structured `N` (name) value.
///
/// The five components are family, given, additional names, honorifics and
/// suffixes. The additional, honorific and suffix components are lists, so
/// their raw text is a comma-separated string.
public struct Name: Sendable, Equatable {
    public var family: String
    public var given: String
    public var additional: [String]
    public var honorific: [String]
    public var suffix: [String]

    public init(
        family: String,
        given: String,
        additional: [String] = [],
        honorific: [String] = [],
        suffix: [String] = []
    ) {
        self.family = family
        self.given = given
        self.additional = additional
        self.honorific = honorific
        self.suffix = suffix
    }

    /// Parses a raw `N` value. The value is split on the first four
    /// semicolons so the final component (suffix) may itself contain
    /// commas. Returns nil when the value does not have exactly five
    /// components.
    public init?(value: String) {
        let fields = splitFirst(value, on: ";", maxParts: 5)
        guard fields.count == 5 else { return nil }
        self.family = fields[0]
        self.given = fields[1]
        self.additional = splitList(fields[2])
        self.honorific = splitList(fields[3])
        self.suffix = splitList(fields[4])
    }

    /// The raw value with the five components joined by `;`.
    public var value: String {
        [
            family,
            given,
            additional.joined(separator: ","),
            honorific.joined(separator: ","),
            suffix.joined(separator: ","),
        ].joined(separator: ";")
    }
}

/// A structured `ADR` (address) value.
///
/// The seven components are post office box, extended address, street,
/// locality, region, postal code and country.
public struct Address: Sendable, Equatable {
    public var pobox: String
    public var extended: String
    public var street: String
    public var locality: String
    public var region: String
    public var postalCode: String
    public var country: String

    public init(
        pobox: String,
        extended: String,
        street: String,
        locality: String,
        region: String,
        postalCode: String,
        country: String
    ) {
        self.pobox = pobox
        self.extended = extended
        self.street = street
        self.locality = locality
        self.region = region
        self.postalCode = postalCode
        self.country = country
    }

    /// Parses a raw `ADR` value. The value is split on the first six
    /// semicolons so the final component (country) may itself contain
    /// commas. Returns nil when the value does not have exactly seven
    /// components.
    public init?(value: String) {
        let fields = splitFirst(value, on: ";", maxParts: 7)
        guard fields.count == 7 else { return nil }
        self.pobox = fields[0]
        self.extended = fields[1]
        self.street = fields[2]
        self.locality = fields[3]
        self.region = fields[4]
        self.postalCode = fields[5]
        self.country = fields[6]
    }

    /// The raw value with the seven components joined by `;`.
    public var value: String {
        [pobox, extended, street, locality, region, postalCode, country]
            .joined(separator: ";")
    }
}

// MARK: - Shared helpers

/// Splits `s` on the first `maxParts - 1` occurrences of `separator`,
/// keeping the remainder (including any further separators) as the final
/// part. Always returns exactly `maxParts` parts.
private func splitFirst(_ s: String, on separator: Character, maxParts: Int) -> [String] {
    var parts: [String] = []
    var rest = s
    while parts.count < maxParts - 1 {
        if let index = rest.firstIndex(of: separator) {
            parts.append(String(rest[..<index]))
            rest = String(rest[rest.index(after: index)...])
        } else {
            parts.append(rest)
            rest = ""
            break
        }
    }
    parts.append(rest)
    return parts
}

/// Splits a comma-separated list component, trimming surrounding spaces.
/// An empty component yields an empty list.
private func splitList(_ s: String) -> [String] {
    guard !s.isEmpty else { return [] }
    return s.split(separator: ",", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
}
