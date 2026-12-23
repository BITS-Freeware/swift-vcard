/// An XML element with its namespace, attributes, and content.
final class XMLNode {
    enum Child {
        case text(String)
        case element(XMLNode)
    }

    struct Attribute {
        /// The name as written, with its prefix.
        let name: String
        let value: String
    }

    /// The name as written, with its prefix.
    let name: String
    /// The name without a prefix.
    let localName: String
    let namespace: String
    /// Without the namespace declarations.
    let attributes: [Attribute]
    /// The namespace of every prefix that the element's names use.
    let usedNamespaces: [String: String]
    var children: [Child] = []

    init(name: String, namespace: String, attributes: [Attribute], usedNamespaces: [String: String]) {
        self.name = name
        self.localName = name.utf8.firstIndex(of: 0x3A).map { String(name[name.utf8.index(after: $0)...]) } ?? name
        self.namespace = namespace
        self.attributes = attributes
        self.usedNamespaces = usedNamespaces
    }

    var elements: [XMLNode] {
        children.compactMap { if case .element(let node) = $0 { node } else { nil } }
    }

    /// The text directly in the element.
    var text: String {
        children.reduce(into: "") { if case .text(let part) = $1 { $0 += part } }
    }

    /// The element as XML that stands on its own: every namespace that it
    /// uses is declared inside it.
    func xmlText(declared: [String: String] = ["": ""]) -> String {
        var declared = declared
        var out = "<" + name
        for (prefix, namespace) in usedNamespaces.sorted(by: { $0.key < $1.key })
        where prefix != "xml" && declared[prefix] != namespace {
            out += " xmlns" + (prefix.isEmpty ? "" : ":" + prefix) + "=\"" + XMLText.escape(namespace, inAttribute: true) + "\""
            declared[prefix] = namespace
        }
        for attribute in attributes {
            out += " " + attribute.name + "=\"" + XMLText.escape(attribute.value, inAttribute: true) + "\""
        }
        guard !children.isEmpty else { return out + "/>" }
        out += ">"
        for child in children {
            switch child {
            case .text(let text): out += XMLText.escape(text)
            case .element(let node): out += node.xmlText(declared: declared)
            }
        }
        return out + "</" + name + ">"
    }
}

enum XMLText {
    /// Escapes text for an element or an attribute. A character that XML 1.0
    /// has no way to write, such as a null, is left out.
    static func escape(_ text: String, inAttribute: Bool = false) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(text.utf8.count + 16)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;".utf8
            case "<": out += "&lt;".utf8
            case ">": out += "&gt;".utf8
            case "\"" where inAttribute: out += "&quot;".utf8
            // A reader turns these into something else when they are raw.
            case "\r": out += "&#13;".utf8
            case "\n" where inAttribute: out += "&#10;".utf8
            case "\t" where inAttribute: out += "&#9;".utf8
            default:
                if isAllowed(scalar) { out += UTF8.encode(scalar)! }
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Whether XML 1.0 allows the character.
    static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x9, 0xA, 0xD, 0x20...0xFFFD, 0x10000...0x10FFFF: return true
        default: return false
        }
    }
}
