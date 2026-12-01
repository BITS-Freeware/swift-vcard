import Foundation

/// A parsed vCard document.
///
/// `properties` holds every property in document order, including `VERSION`
/// and excluding `BEGIN`/`END` (the serializer always emits those). The
/// value type of each property is carried by its `VALUE` parameter, 4.0-style,
/// so unknown and `X-` properties are represented exactly as written.
public struct VCard: Sendable, Equatable {
    /// Every property in document order, including `VERSION`.
    public var properties: [Property]

    /// The vCard version, read from the `VERSION` property. Defaults to 4.0
    /// when the property is absent or has an unrecognized value.
    public var version: VCardVersion {
        for property in properties where property.name == "VERSION" {
            if let v = VCardVersion(versionString: property.value) { return v }
        }
        return .v4_0
    }

    /// Creates a vCard from an ordered property list.
    public init(properties: [Property]) {
        self.properties = properties
    }

    /// Parses raw vCard text.
    ///
    /// The version is detected from the `VERSION` property so the content-line
    /// layer can apply the right parameter-quoting and value-encoding rules.
    /// `BEGIN`/`END` are consumed and not stored.
    public init(text: String) throws {
        let version = VCard.detectVersion(in: text) ?? .v4_0
        let lines = try ContentLineParser().parse(text, version: version)
        var properties: [Property] = []
        for line in lines where line.name != "BEGIN" && line.name != "END" {
            properties.append(Property(line))
        }
        self.properties = properties
    }

    /// Serializes to raw vCard text using CRLF line breaks.
    ///
    /// Emits `BEGIN:VCARD`, then `VERSION` (from `version`) immediately after
    /// it, then the remaining properties in order, then `END:VCARD`.
    public func serialize() -> String {
        serialize(version: version)
    }

    /// Serializes to raw vCard text in the given version, using CRLF breaks.
    ///
    /// The `VERSION` property is written as `target`, and version-specific
    /// parameters are converted: a 4.0 `PREF` parameter becomes a 3.0/2.1
    /// `TYPE=PREF` label, and a `TYPE=PREF` label becomes a 4.0 `PREF=1`
    /// parameter. Everything else is written exactly as stored.
    public func serialize(version target: VCardVersion) -> String {
        var lines: [ContentLine] = []
        lines.append(ContentLine(group: nil, name: "BEGIN", parameters: [], value: "VCARD"))
        lines.append(ContentLine(group: nil, name: "VERSION", parameters: [], value: target.versionString))
        for property in properties where property.name != "VERSION" {
            lines.append(ContentLine(group: property.group, name: property.name,
                                     parameters: property.parameters.converted(for: target),
                                     value: property.value))
        }
        lines.append(ContentLine(group: nil, name: "END", parameters: [], value: "VCARD"))
        return ContentLineSerializer().serialize(lines, version: target)
    }

    /// Serializes to jCard (RFC 7095) JSON.
    public func serializeJCard() -> String {
        JCardSerializer.serialize(self)
    }

    /// Parses jCard (RFC 7095) JSON into a new `VCard`.
    public static func parseJCard(_ json: String) throws -> VCard {
        try JCardParser.parse(json)
    }

    /// Serializes to xCard (RFC 6351) XML.
    public func serializeXCard() -> String {
        XCardSerializer.serialize(self)
    }

    /// Parses xCard (RFC 6351) XML into a new `VCard`.
    public static func parseXCard(_ xml: String) throws -> VCard {
        try XCardParser.parse(xml)
    }

    /// Validates this vCard against the RFC 6350 rules the library can check
    /// statically (cardinality, the recommended `FN` property, and the shape
    /// of date/time values). Returns one finding per violation; an empty
    /// array means the card is clean.
    public func validate() -> [ValidationIssue] {
        Validator.validate(self)
    }

    /// Finds the version declared by a raw document, if any.
    ///
    /// Scans the raw text line by line (splitting on CR, LF or CRLF) and
    /// returns the first `VERSION` value it recognizes.
    private static func detectVersion(in text: String) -> VCardVersion? {
        for line in rawLines(of: text) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("VERSION:") else { continue }
            let value = String(trimmed.dropFirst("VERSION:".count))
                .trimmingCharacters(in: .whitespaces)
            if let v = VCardVersion(versionString: value) { return v }
        }
        return nil
    }

    /// Splits raw text into lines on CR, LF or CRLF.
    private static func rawLines(of text: String) -> [String] {
        var lines: [String] = []
        var current = ""
        var sawCR = false
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\r":
                lines.append(current); current = ""; sawCR = true
            case "\n":
                if sawCR { sawCR = false }
                else { lines.append(current); current = "" }
            default:
                current.unicodeScalars.append(scalar); sawCR = false
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }
}
