/// Reads xCard (RFC 6351) XML into cards of version 4.0.
///
/// An element that vCard has no meaning for is left out inside a property. As
/// a property of its own, in another namespace, it becomes an `XML` property.
public enum XCardParser {
    /// The default limit on how deeply the elements may nest.
    public static let defaultMaxDepth = 256

    /// Parses an xCard document that has one card.
    ///
    /// - Parameter maxDepth: the deepest element nesting accepted (the root
    ///   element is level 1).
    /// - Throws: `VCardError.invalidFormat` for text that is not XML or not an
    ///   xCard, and for a document with several cards (see `parseAll`).
    public static func parse(_ xml: String, maxDepth: Int = defaultMaxDepth) throws -> VCard {
        let cards = try parseAll(xml, maxDepth: maxDepth)
        guard cards.count == 1 else {
            throw VCardError.invalidFormat("xCard has \(cards.count) cards; use VCard.parseAllXCard(_:)")
        }
        return cards[0]
    }

    /// Parses an xCard document with any number of cards.
    ///
    /// - Throws: `VCardError.invalidFormat` for text that is not XML or not an
    ///   xCard.
    public static func parseAll(_ xml: String, maxDepth: Int = defaultMaxDepth) throws -> [VCard] {
        let root = try XMLReader.parse(xml, maxDepth: maxDepth)
        guard root.localName == "vcards", [XCardSerializer.namespace, ""].contains(root.namespace) else {
            throw VCardError.invalidFormat("xCard root is not a vcards element in the namespace \(XCardSerializer.namespace)")
        }
        return try root.elements.filter { $0.localName == "vcard" && $0.namespace == root.namespace }.map { card in
            var properties = [VCardProperty(group: nil, name: "VERSION", parameters: [], value: "4.0")]
            for element in card.elements {
                if element.namespace == root.namespace, element.localName == "group" {
                    let name = element.attributes.first { $0.name == "name" }?.value ?? ""
                    properties += try element.elements.map {
                        try property($0, group: name.isEmpty ? nil : name, namespace: root.namespace)
                    }
                } else {
                    properties.append(try property(element, group: nil, namespace: root.namespace))
                }
            }
            return VCard(properties: properties)
        }
    }

    // MARK: - Property

    private static func property(_ element: XMLNode, group: String?, namespace: String) throws -> VCardProperty {
        guard element.namespace == namespace else {
            return VCardProperty(group: group, name: "XML", parameters: [], value: element.xmlText())
        }
        let name = element.localName.uppercased()
        let children = element.elements.filter { $0.namespace == namespace }
        var typed = TypedProperty(group: group, name: name, parameters: [], type: TypedProperty.unknown,
                                  content: .values([]))
        for parameter in children.filter({ $0.localName == "parameters" }).flatMap(\.elements)
        where parameter.namespace == namespace && parameter.localName != "value" {
            typed.parameters.append((parameter.localName.uppercased(), parameter.elements.map(\.text)))
        }
        let values = children.filter { $0.localName != "parameters" }

        if let names = XCardNames.components[name], values.contains(where: { names.contains($0.localName) }) {
            typed.type = VCardValueType.text.identifier
            var components = names.map { name in
                values.filter { $0.localName == name }.map(\.text)
            }
            while components.count > XCardNames.requiredCount(name), components.last == [] { components.removeLast() }
            typed.content = .structured(components.map { $0.isEmpty ? [""] : $0 })
            return VCardProperty(typed)
        }

        guard let first = values.first else {
            throw VCardError.invalidFormat("xCard property \(element.name) has no value")
        }
        // Several values have the same type; an element of another one is
        // something that this version of xCard doesn't know.
        var texts = values.filter { $0.localName == first.localName }.map(\.text)
        typed.type = first.localName
        if typed.type != VCardValueType.text.identifier, typed.type != TypedProperty.unknown {
            texts = texts.map(trimmed)
        }
        if name == "ORG" {
            typed.content = .structured(texts.map { [$0] })
        } else {
            // `<date>`, `<time>`, and `<date-time>` are the three kinds of
            // the type that these properties have in a vCard.
            if VCardValueType.defaultType(for: name) == .dateAndOrTime,
               ["date", "time", "date-time"].contains(typed.type) {
                if typed.type == "time" { texts = texts.map { "T" + $0 } }
                typed.type = VCardValueType.dateAndOrTime.identifier
            }
            typed.content = .values(texts)
        }
        return VCardProperty(typed)
    }

    private static func trimmed(_ text: String) -> String {
        let bytes = Array(text.utf8)
        guard let start = bytes.firstIndex(where: { !XMLReader.isSpace($0) }),
              let end = bytes.lastIndex(where: { !XMLReader.isSpace($0) }) else { return "" }
        return String(decoding: bytes[start...end], as: UTF8.self)
    }
}
