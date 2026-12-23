/// Writes cards as xCard (RFC 6351): a `<vcards>` element that has a `<vcard>`
/// for each card.
///
/// xCard is a form of vCard 4.0, so a card of another version is converted
/// first. `VERSION` has no element; the namespace has its role.
public enum XCardSerializer {
    /// The XML namespace of xCard.
    public static let namespace = "urn:ietf:params:xml:ns:vcard-4.0"

    /// Serializes one card.
    public static func serialize(_ vcard: VCard) -> String {
        serialize([vcard])
    }

    /// Serializes cards into one document.
    public static func serialize(_ vcards: [VCard]) -> String {
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<vcards xmlns=\"\(namespace)\">\n"
        for vcard in vcards {
            out += "<vcard>\n"
            var group: String?
            for property in vcard.properties where property.name != "VERSION" {
                // Neighbors with the same group share its element.
                if property.group != group {
                    if group != nil { out += "</group>\n" }
                    if let name = property.group {
                        out += "<group name=\"\(XMLText.escape(name, inAttribute: true))\">\n"
                    }
                    group = property.group
                }
                write(TypedProperty(property.converted(from: vcard.version, to: .v4_0)), to: &out)
                out += "\n"
            }
            if group != nil { out += "</group>\n" }
            out += "</vcard>\n"
        }
        return out + "</vcards>\n"
    }

    private static func write(_ property: TypedProperty, to out: inout String) {
        if property.name == "XML", case .values(let values) = property.content, let xml = foreignElement(values[0]) {
            out += xml
            return
        }
        let name = elementName(property.name)
        out += "<\(name)>"
        writeParameters(property, to: &out)
        switch property.content {
        case .values(let values):
            for value in values { writeValue(value, type: property.type, to: &out) }
        case .structured(let components):
            if let names = XCardNames.components[property.name] {
                for (i, component) in names.enumerated() {
                    // The elements of 6350 are always there, those of 9554
                    // only when the value has them.
                    if i >= XCardNames.requiredCount(property.name), i >= components.count { break }
                    let items = i < components.count ? components[i] : [""]
                    for item in items { writeElement(component, item, to: &out) }
                }
            } else {
                // ORG is a list of texts.
                for component in components { writeElement("text", component.joined(separator: ","), to: &out) }
            }
        }
        out += "</\(name)>"
    }

    private static func writeParameters(_ property: TypedProperty, to out: inout String) {
        guard !property.parameters.isEmpty else { return }
        out += "<parameters>"
        let ordered = property.parameters.enumerated().sorted {
            let ranks = (XCardNames.rank(ofParameter: $0.element.name, in: property.name),
                         XCardNames.rank(ofParameter: $1.element.name, in: property.name))
            return ranks.0 == ranks.1 ? $0.offset < $1.offset : ranks.0 < ranks.1
        }
        for (_, parameter) in ordered {
            let name = elementName(parameter.name)
            out += "<\(name)>"
            for value in parameter.values {
                writeElement(XCardNames.parameterType(parameter.name, value: value), value, to: &out)
            }
            out += "</\(name)>"
        }
        out += "</parameters>"
    }

    private static func writeValue(_ value: String, type: String, to out: inout String) {
        // The schema has an element for each kind of date and time.
        guard type == VCardValueType.dateAndOrTime.identifier else { return writeElement(elementName(type), value, to: &out) }
        if value.hasPrefix("T") {
            writeElement("time", String(value.dropFirst()), to: &out)
        } else {
            writeElement(value.contains("T") ? "date-time" : "date", value, to: &out)
        }
    }

    private static func writeElement(_ name: String, _ text: String, to out: inout String) {
        out += text.isEmpty ? "<\(name)/>" : "<\(name)>\(XMLText.escape(text))</\(name)>"
    }

    /// The lowercase name, with a `-` for anything that can't be in a vCard
    /// name.
    private static func elementName(_ name: String) -> String {
        let name = NameText.safe(name.lowercased())
        // An XML name can't start with a digit or a dash.
        guard let first = name.utf8.first, (0x61...0x7A).contains(first) || first == 0x5F else { return "x-" + name }
        return name
    }

    /// The content of an `XML` property, if it is one whole element that is
    /// not a vCard element. Anything else must not get into the document as
    /// markup.
    private static func foreignElement(_ xml: String) -> String? {
        guard let node = try? XMLReader.parse(xml, maxDepth: XCardParser.defaultMaxDepth),
              !node.namespace.isEmpty, node.namespace != namespace else { return nil }
        return node.xmlText(declared: ["": namespace])
    }
}

/// The element names and types of RFC 6351 that a vCard has no names for.
enum XCardNames {
    /// The elements of a value with components. The ones after the first 7 of
    /// `ADR` and the first 5 of `N` are the components that RFC 9554 adds; it
    /// has no xCard form of them, so they have its names.
    static let components: [String: [String]] = [
        "N": ["surname", "given", "additional", "prefix", "suffix", "surname2", "generation"],
        "ADR": ["pobox", "ext", "street", "locality", "region", "code", "country",
                "room", "apartment", "floor", "streetnumber", "streetname", "building", "block",
                "subdistrict", "district", "landmark", "direction"],
        "GENDER": ["sex", "identity"],
        "CLIENTPIDMAP": ["sourceid", "uri"],
    ]

    static func requiredCount(_ property: String) -> Int {
        switch property {
        case "N": return 5
        case "ADR": return 7
        case "GENDER": return 1
        default: return 2
        }
    }

    /// The schema has the parameters in this order.
    static func rank(ofParameter name: String, in property: String) -> Int {
        let order = ["LANGUAGE", "ALTID", "PID", "PREF", "TYPE", "MEDIATYPE", "CALSCALE", "GEO", "TZ", "LABEL", "SORT-AS"]
        if name == "SORT-AS", property == "N" { return 0 }
        return order.firstIndex(of: name) ?? order.count
    }

    /// The value element of a parameter.
    static func parameterType(_ name: String, value: String) -> String {
        switch name {
        case "LANGUAGE": return "language-tag"
        case "PREF", "INDEX": return "integer"
        case "GEO", "AUTHOR": return "uri"
        case "TZ": return value.contains(":") ? "uri" : "text"
        case "ALTID", "PID", "TYPE", "MEDIATYPE", "CALSCALE", "SORT-AS", "LABEL", "LEVEL", "CC": return "text"
        default: return "unknown"
        }
    }
}
