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
        var lines: [ContentLine] = []
        lines.append(ContentLine(group: nil, name: "BEGIN", parameters: [], value: "VCARD"))
        lines.append(ContentLine(group: nil, name: "VERSION", parameters: [], value: version.versionString))
        for property in properties where property.name != "VERSION" {
            lines.append(ContentLine(group: property.group, name: property.name,
                                     parameters: property.parameters, value: property.value))
        }
        lines.append(ContentLine(group: nil, name: "END", parameters: [], value: "VCARD"))
        return ContentLineSerializer().serialize(lines, version: version)
    }

    /// Finds the version declared by a raw document, if any.
    private static func detectVersion(in text: String) -> VCardVersion? {
        for line in text.split(whereSeparator: { $0 == "\r" || $0 == "\n" }) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("VERSION:") else { continue }
            let value = String(trimmed.dropFirst("VERSION:".count))
                .trimmingCharacters(in: .whitespaces)
            if let v = VCardVersion(versionString: value) { return v }
        }
        return nil
    }
}
