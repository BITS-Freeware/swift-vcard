import Foundation

/// A structured `N` (name) value.
///
/// The five components are family, given, additional names, honorifics and
/// suffixes. The additional, honorific and suffix components are lists.
/// Every component is held unescaped; `value` and `init?(value:)` use the
/// raw escaped form, where `;` separates components, `,` separates list
/// items and a backslash escapes a separator that is part of the text.
public struct VCardName: Sendable, Equatable {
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

    /// Parses a raw (still escaped) `N` value. The value is split on its
    /// unescaped semicolons, then every component is unescaped; the list
    /// components are split on unescaped commas first. A component that isn't
    /// there is empty, and the ones after the fifth (RFC 9554 adds two) are
    /// left out.
    public init?(value: String) {
        let fields = VCardText.splitUnescaped(value, on: ";") + Array(repeating: "", count: 4)
        self.family = VCardText.unescape(fields[0])
        self.given = VCardText.unescape(fields[1])
        self.additional = splitList(fields[2])
        self.honorific = splitList(fields[3])
        self.suffix = splitList(fields[4])
    }

    /// The raw value: five components joined by `;`, each component (and
    /// each list item) escaped separately.
    public var value: String {
        [
            VCardText.escape(family),
            VCardText.escape(given),
            joinList(additional),
            joinList(honorific),
            joinList(suffix),
        ].joined(separator: ";")
    }
}

/// A structured `ADR` (address) value.
///
/// The seven components are post office box, extended address, street,
/// locality, region, postal code and country. Every component is held
/// unescaped; `value` and `init?(value:)` use the raw escaped form.
public struct VCardAddress: Sendable, Equatable {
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

    /// Parses a raw (still escaped) `ADR` value. The value is split on its
    /// unescaped semicolons and each component is then unescaped. A
    /// component that isn't there is empty, and the ones after the seventh
    /// (RFC 9554 adds eleven) are left out.
    public init?(value: String) {
        let fields = VCardText.splitUnescaped(value, on: ";") + Array(repeating: "", count: 6)
        let text = fields.map(VCardText.unescape)
        self.pobox = text[0]
        self.extended = text[1]
        self.street = text[2]
        self.locality = text[3]
        self.region = text[4]
        self.postalCode = text[5]
        self.country = text[6]
    }

    /// The raw value: seven components joined by `;`, each escaped
    /// separately.
    public var value: String {
        VCardText.join([pobox, extended, street, locality, region, postalCode, country],
                       separator: ";")
    }
}

// MARK: - Shared helpers

/// Splits a raw list component on unescaped commas, trimming surrounding
/// spaces and unescaping each item. An empty component yields an empty list.
private func splitList(_ s: String) -> [String] {
    guard !s.isEmpty else { return [] }
    return VCardText.splitUnescaped(s, on: ",")
        .map { VCardText.unescape($0.trimmingCharacters(in: .whitespaces)) }
}

/// Joins list items with commas, escaping each item.
private func joinList(_ items: [String]) -> String {
    items.map(VCardText.escape).joined(separator: ",")
}
