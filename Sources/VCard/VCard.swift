import Foundation

/// A parsed vCard document.
///
/// `properties` holds every property in document order, including `VERSION`
/// and excluding `BEGIN`/`END` (the serializer always emits those). The
/// value type of each property is carried by its `VALUE` parameter, 4.0-style,
/// so unknown and `X-` properties are represented exactly as written.
public struct VCard: Sendable, Equatable {
    /// Every property in document order, including `VERSION`.
    public var properties: [VCardProperty]

    /// The vCard version, read from the `VERSION` property. Defaults to 4.0
    /// when the property is absent or has an unrecognized value.
    public var version: VCardVersion {
        for property in properties where property.name == "VERSION" {
            if let v = VCardVersion(versionString: property.value) { return v }
        }
        return .v4_0
    }

    /// Creates a vCard from an ordered property list.
    public init(properties: [VCardProperty]) {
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
        let lines = ContentLineParser.lines(of: text)
        let blocks = VCard.cardBlocks(in: lines)
        if blocks.count > 1 {
            throw VCardError.invalidFormat("text holds \(blocks.count) cards; use VCard.parseAll(text:)")
        }
        try self.init(lines: blocks.first ?? lines)
    }

    /// Parses raw vCard text holding any number of cards (for example an
    /// address-book export). Text outside `BEGIN:VCARD`/`END:VCARD` is
    /// ignored; text with no `BEGIN:VCARD` line is parsed as one card.
    public static func parseAll(text: String) throws -> [VCard] {
        let lines = ContentLineParser.lines(of: text)
        let blocks = cardBlocks(in: lines)
        if blocks.isEmpty { return [try VCard(lines: lines)] }
        return try blocks.map { try VCard(lines: $0) }
    }

    private init(lines: [String]) throws {
        let (own, agents) = VCard.separateAgents(in: lines)
        let version = VCard.detectVersion(in: own) ?? .v4_0
        var agent = agents.makeIterator()
        properties = try ContentLineParser().parse(lines: own, version: version)
            .filter { $0.name != "BEGIN" && $0.name != "END" }
            .map { line in
                guard line.name == "AGENT", line.value.isEmpty, let card = agent.next() else { return VCardProperty(line) }
                return VCardProperty(group: line.group, name: line.name, parameters: line.parameters, value: card)
            }
    }

    /// Splits the text into the lines of its `BEGIN:VCARD` blocks. A 2.1
    /// `AGENT` card stays inside its parent. A block without `END:VCARD` runs
    /// to the next `BEGIN:VCARD` or to the end of the text.
    private static func cardBlocks(in lines: [String]) -> [[String]] {
        var blocks: [[String]] = []
        var current: [String] = []
        var depth = 0
        for line in lines {
            switch marker(line) {
            case .begin where depth > 0 && !isOpenAgent(current):
                blocks.append(current)
                current = []
                depth = 1
            case .begin:
                if depth > 0 { current.append(line) }
                depth += 1
            case .end where depth == 1:
                blocks.append(current)
                current = []
                depth = 0
            case .end where depth > 1:
                current.append(line)
                depth -= 1
            default:
                if depth > 0 { current.append(line) }
            }
        }
        if depth > 0 { blocks.append(current) }
        return blocks
    }

    /// Takes the cards after an `AGENT:` line out of the lines of their
    /// parent, so that their properties do not become the parent's.
    private static func separateAgents(in lines: [String]) -> (own: [String], agents: [String]) {
        var own: [String] = []
        var agents: [String] = []
        var agent: [String] = []
        var depth = 0
        for line in lines {
            let marker = marker(line)
            if marker == .begin, depth > 0 || isOpenAgent(own) { depth += 1 }
            guard depth > 0 else {
                own.append(line)
                continue
            }
            agent.append(line)
            if marker == .end { depth -= 1 }
            if depth == 0 {
                agents.append(agent.joined(separator: "\n"))
                agent = []
            }
        }
        if !agent.isEmpty { agents.append(agent.joined(separator: "\n")) }
        return (own, agents)
    }

    /// Whether the last line that isn't empty is an `AGENT` without a value.
    private static func isOpenAgent(_ lines: [String]) -> Bool {
        guard let line = lines.last(where: { !$0.isEmpty }), line.utf8.count < 200 else { return false }
        let trimmed = line.trimmingCharacters(in: .whitespaces).uppercased()
        guard trimmed.utf8.last == 0x3A else { return false }
        let name = trimmed.dropLast().prefix { $0 != ";" && $0 != ":" }
        return name == "AGENT" || name.hasSuffix(".AGENT")
    }

    private enum Marker { case begin, end }

    /// A line that starts with white space continues the line before it (a
    /// fold), so it is never a marker.
    private static func marker(_ line: String) -> Marker? {
        guard line.utf8.count < 100, let first = line.utf8.first, [0x42, 0x62, 0x45, 0x65].contains(first) else { return nil }
        switch line.trimmingCharacters(in: .whitespaces).uppercased() {
        case "BEGIN:VCARD": return .begin
        case "END:VCARD": return .end
        default: return nil
        }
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
    /// The `VERSION` property is written as `target`, and what the versions
    /// write in different ways is converted: the preferred entry (`PREF=1` or
    /// `TYPE=PREF`), pictures, sounds, and keys (a `data:` URI or
    /// `ENCODING=b`), positions, time zones, dates, and the bare labels of
    /// 2.1. Everything else is written as stored.
    public func serialize(version target: VCardVersion) -> String {
        ContentLineSerializer().serialize(contentLines(version: target), version: target)
    }

    /// Serializes like `serialize()`, but throws instead of changing text
    /// that the version cannot represent: a control character, a name with a
    /// character that can't be in one, and, in 2.1, a parameter value with
    /// `;`, `:` or a line break.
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
        let source = version
        var lines: [ContentLine] = []
        lines.append(ContentLine(group: nil, name: "BEGIN", parameters: [], value: "VCARD"))
        lines.append(ContentLine(group: nil, name: "VERSION", parameters: [], value: target.versionString))
        for property in properties where property.name != "VERSION" {
            let property = property.converted(from: source, to: target)
            lines.append(ContentLine(group: property.group, name: property.name,
                                     parameters: property.parameters, value: property.value))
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

    /// Serializes cards to one xCard (RFC 6351) document.
    public static func serializeXCard(_ vcards: [VCard]) -> String {
        XCardSerializer.serialize(vcards)
    }

    /// Serializes to an xCard (RFC 6351) document with this card.
    public func serializeXCard() -> String {
        XCardSerializer.serialize(self)
    }

    /// Parses an xCard (RFC 6351) document with any number of cards.
    public static func parseAllXCard(_ xml: String, maxDepth: Int = XCardParser.defaultMaxDepth) throws -> [VCard] {
        try XCardParser.parseAll(xml, maxDepth: maxDepth)
    }

    /// Parses an xCard (RFC 6351) document that has one card.
    public static func parseXCard(_ xml: String, maxDepth: Int = XCardParser.defaultMaxDepth) throws -> VCard {
        try XCardParser.parse(xml, maxDepth: maxDepth)
    }

    /// Validates this vCard against the RFC 6350 rules the library can check
    /// statically (cardinality, the required `VERSION` and `FN`, and the shape
    /// of date/time values). Returns one finding per violation; an empty
    /// array means the card is clean.
    public func validate() -> [VCardValidationIssue] {
        VCardValidator.validate(self)
    }

    /// The version that the lines of a card declare, if any.
    private static func detectVersion(in lines: [String]) -> VCardVersion? {
        for line in lines where line.utf8.count < 100 {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].uppercased()
            guard name == "VERSION" || name.hasSuffix(".VERSION") || name.hasPrefix("VERSION;") else { continue }
            if let version = VCardVersion(versionString: String(line[line.index(after: colon)...])) { return version }
        }
        return nil
    }
}
