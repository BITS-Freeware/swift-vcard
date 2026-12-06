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

    /// Parses raw vCard text holding a single card.
    ///
    /// The version is detected from the `VERSION` property so the content-line
    /// layer can apply the right parameter-quoting and value-encoding rules.
    /// `BEGIN`/`END` are consumed and not stored. As in `parseAll(text:)`,
    /// text outside the `BEGIN:VCARD`/`END:VCARD` block (including a stray
    /// `END:VCARD`) is ignored.
    ///
    /// - Throws: `VCardError.invalidFormat` when the text holds more than one
    ///   `BEGIN:VCARD` block (use `parseAll(text:)`), or a `ContentLineError`
    ///   when a line cannot be parsed.
    public init(text: String) throws {
        let blocks = VCard.cardBlocks(in: text)
        if blocks.count > 1 {
            throw VCardError.invalidFormat("text holds \(blocks.count) cards; use VCard.parseAll(text:)")
        }
        try self.init(block: blocks.first ?? text)
    }

    /// Parses raw vCard text holding any number of cards (for example an
    /// address-book export). Text outside `BEGIN:VCARD`/`END:VCARD` is
    /// ignored; text with no `BEGIN:VCARD` line is parsed as one card.
    public static func parseAll(text: String) throws -> [VCard] {
        let blocks = cardBlocks(in: text)
        if blocks.isEmpty { return [try VCard(block: text)] }
        return try blocks.map { try VCard(block: $0) }
    }

    private init(block: String) throws {
        let version = VCard.detectVersion(in: block) ?? .v4_0
        let lines = try ContentLineParser().parse(block, version: version)
        var properties: [Property] = []
        for line in lines where line.name != "BEGIN" && line.name != "END" {
            properties.append(Property(line))
        }
        self.properties = properties
    }

    /// Splits the text into the bodies of its top-level `BEGIN:VCARD`
    /// blocks. A nested block (a 2.1 `AGENT` card) stays inside its parent.
    /// A block without `END:VCARD` runs to the end of the text.
    private static func cardBlocks(in text: String) -> [String] {
        var blocks: [String] = []
        var current: [String] = []
        var depth = 0
        for line in rawLines(of: text) {
            // A line that starts with white space continues the line before
            // it (a fold), so it is never a BEGIN/END marker.
            let upper = VCard.isFolded(line) ? "" : line.trimmingCharacters(in: .whitespaces).uppercased()
            if upper == "BEGIN:VCARD" {
                if depth > 0 { current.append(line) }
                depth += 1
            } else if upper == "END:VCARD", depth > 0 {
                depth -= 1
                if depth == 0 {
                    blocks.append(current.joined(separator: "\r\n"))
                    current = []
                } else {
                    current.append(line)
                }
            } else if depth > 0 {
                current.append(line)
            }
        }
        if depth > 0 { blocks.append(current.joined(separator: "\r\n")) }
        return blocks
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
        ContentLineSerializer().serialize(contentLines(version: target), version: target)
    }

    /// Serializes like `serialize()`, but throws instead of changing text
    /// that the version cannot represent: today, a vCard 2.1 parameter value
    /// holding `;`, `:` or a line break, which `serialize()` writes as spaces.
    ///
    /// - Throws: `VCardSerializationError.unrepresentable`.
    public func serializeStrict() throws -> String {
        try serializeStrict(version: version)
    }

    /// Serializes like `serialize(version:)`, but throws instead of changing
    /// text that `target` cannot represent (see `serializeStrict()`).
    ///
    /// - Throws: `VCardSerializationError.unrepresentable`.
    public func serializeStrict(version target: VCardVersion) throws -> String {
        try ContentLineSerializer().serializeStrict(contentLines(version: target), version: target)
    }

    private func contentLines(version target: VCardVersion) -> [ContentLine] {
        var lines: [ContentLine] = []
        lines.append(ContentLine(group: nil, name: "BEGIN", parameters: [], value: "VCARD"))
        lines.append(ContentLine(group: nil, name: "VERSION", parameters: [], value: target.versionString))
        for property in properties where property.name != "VERSION" {
            lines.append(ContentLine(group: property.group, name: property.name,
                                     parameters: property.parameters.converted(for: target),
                                     value: property.value))
        }
        lines.append(ContentLine(group: nil, name: "END", parameters: [], value: "VCARD"))
        return lines
    }

    /// Serializes to jCard (RFC 7095) JSON.
    public func serializeJCard() -> String {
        JCardSerializer.serialize(self)
    }

    /// Parses jCard (RFC 7095) JSON into a new `VCard`.
    public static func parseJCard(_ json: String, maxDepth: Int = JCardParser.defaultMaxDepth) throws -> VCard {
        try JCardParser.parse(json, maxDepth: maxDepth)
    }

    /// Serializes to xCard (RFC 6351) XML.
    public func serializeXCard() -> String {
        XCardSerializer.serialize(self)
    }

    /// Parses xCard (RFC 6351) XML into a new `VCard`.
    public static func parseXCard(_ xml: String, maxDepth: Int = XCardParser.defaultMaxDepth) throws -> VCard {
        try XCardParser.parse(xml, maxDepth: maxDepth)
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
        for line in rawLines(of: text) where !VCard.isFolded(line) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("VERSION:") else { continue }
            let value = String(trimmed.dropFirst("VERSION:".count))
                .trimmingCharacters(in: .whitespaces)
            if let v = VCardVersion(versionString: value) { return v }
        }
        return nil
    }

    /// Whether a raw line is a fold continuation (starts with a space or tab).
    private static func isFolded(_ line: String) -> Bool {
        guard let first = line.unicodeScalars.first else { return false }
        return first == " " || first == "\t"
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
