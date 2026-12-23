/// A small XML 1.0 reader for xCard: elements, attributes, namespaces, text,
/// CDATA, comments, processing instructions, and the predefined and numeric
/// references. It has no document type support, so a document can't define
/// entities (which is how small documents become huge ones).
///
/// The open elements are on a list instead of the call stack.
struct XMLReader {
    private let bytes: [UInt8]
    private var position = 0
    private let maxDepth: Int

    private init(_ xml: String, maxDepth: Int) {
        var bytes = Array(xml.utf8)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        self.bytes = bytes
        self.maxDepth = maxDepth
    }

    /// Reads a whole document.
    static func parse(_ xml: String, maxDepth: Int) throws -> XMLNode {
        var reader = XMLReader(xml, maxDepth: maxDepth)
        return try reader.document()
    }

    private struct OpenElement {
        let node: XMLNode
        let namespaces: [String: String]
        var text: [UInt8] = []
    }

    // MARK: - Document

    private mutating func document() throws -> XMLNode {
        var open: [OpenElement] = []
        var root: XMLNode?

        func close(_ element: OpenElement) {
            if open.isEmpty { root = element.node } else { open[open.count - 1].node.children.append(.element(element.node)) }
        }
        func flushText() {
            guard let last = open.last, !last.text.isEmpty else { return }
            last.node.children.append(.text(String(decoding: last.text, as: UTF8.self)))
            open[open.count - 1].text = []
        }

        while position < bytes.count {
            guard bytes[position] == UInt8(ascii: "<") else {
                let text = try characters(until: UInt8(ascii: "<"))
                if open.isEmpty {
                    guard text.allSatisfy(Self.isSpace) else { throw error("text outside the root element") }
                } else {
                    open[open.count - 1].text += text
                }
                continue
            }
            if skip("<!--") {
                _ = try content(until: "-->")
            } else if skip("<?") {
                _ = try content(until: "?>")
            } else if skip("<![CDATA[") {
                guard !open.isEmpty else { throw error("text outside the root element") }
                open[open.count - 1].text += try content(until: "]]>")
            } else if skip("<!") {
                throw error("a document type declaration is not supported")
            } else if skip("</") {
                let name = try self.name()
                skipSpaces()
                guard skip(">") else { throw error("bad end tag") }
                flushText()
                guard let element = open.popLast(), element.node.name == name else {
                    throw error("end tag </\(name)> has no start tag")
                }
                close(element)
            } else {
                position += 1
                guard open.isEmpty ? root == nil : true else { throw error("more than one root element") }
                flushText()
                let (element, isEmpty) = try startTag(in: open.last?.namespaces ?? ["xml": "http://www.w3.org/XML/1998/namespace"])
                if isEmpty {
                    close(element)
                } else {
                    guard open.count < maxDepth else { throw error("elements are nested deeper than \(maxDepth) levels") }
                    open.append(element)
                }
            }
        }
        guard open.isEmpty, let root else { throw error("the document ends too early") }
        return root
    }

    /// Reads a start tag after its `<`.
    private mutating func startTag(in outer: [String: String]) throws -> (OpenElement, isEmpty: Bool) {
        let name = try self.name()
        var namespaces = outer
        var attributes: [XMLNode.Attribute] = []
        var seen: Set<String> = []
        var isEmpty = false
        while true {
            let hadSpace = skipSpaces()
            if skip(">") { break }
            if skip("/>") {
                isEmpty = true
                break
            }
            guard hadSpace else { throw error("bad start tag") }
            let key = try self.name()
            skipSpaces()
            guard skip("=") else { throw error("attribute \(key) has no value") }
            skipSpaces()
            guard position < bytes.count, bytes[position] == UInt8(ascii: "\"") || bytes[position] == UInt8(ascii: "'") else {
                throw error("the value of attribute \(key) has no quotes")
            }
            let quote = bytes[position]
            position += 1
            let value = String(decoding: try characters(until: quote, inAttribute: true), as: UTF8.self)
            guard position < bytes.count else { throw error("the document ends too early") }
            position += 1
            guard seen.insert(key).inserted else { throw error("attribute \(key) is there twice") }
            if key == "xmlns" {
                namespaces[""] = value
            } else if key.hasPrefix("xmlns:") {
                namespaces[String(key.dropFirst(6))] = value
            } else {
                attributes.append(XMLNode.Attribute(name: key, value: value))
            }
        }

        var used: [String: String] = [:]
        func use(_ prefix: String) throws -> String {
            guard let namespace = namespaces[prefix] ?? (prefix.isEmpty ? "" : nil) else {
                throw error("prefix \(prefix) has no namespace")
            }
            used[prefix] = namespace
            return namespace
        }
        let namespace = try use(Self.prefix(of: name) ?? "")
        for attribute in attributes {
            if let prefix = Self.prefix(of: attribute.name) { _ = try use(prefix) }
        }
        let node = XMLNode(name: name, namespace: namespace, attributes: attributes, usedNamespaces: used)
        return (OpenElement(node: node, namespaces: namespaces), isEmpty)
    }

    private static func prefix(of name: String) -> String? {
        name.utf8.firstIndex(of: 0x3A).map { String(name[..<$0]) }
    }

    // MARK: - Tokens

    private mutating func name() throws -> String {
        let start = position
        while position < bytes.count {
            let byte = bytes[position]
            // Letters, digits, - . : _ and everything that isn't ASCII.
            guard byte >= 0x80 || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
                || (0x30...0x3A).contains(byte) || byte == 0x2D || byte == 0x2E || byte == 0x5F else { break }
            position += 1
        }
        // A name starts with a letter or _, and has at most one colon, inside.
        guard start < position, bytes[start] > 0x3A, bytes[position - 1] != 0x3A,
              bytes[start..<position].filter({ $0 == 0x3A }).count < 2 else {
            throw error("bad name")
        }
        return String(decoding: bytes[start..<position], as: UTF8.self)
    }

    /// Reads text up to a byte (or the end), with its references resolved and
    /// its line breaks as single line feeds.
    private mutating func characters(until end: UInt8, inAttribute: Bool = false) throws -> [UInt8] {
        var out: [UInt8] = []
        while position < bytes.count, bytes[position] != end {
            let byte = bytes[position]
            position += 1
            switch byte {
            case UInt8(ascii: "&"):
                out += try reference()
            case UInt8(ascii: "<") where inAttribute:
                throw error("< in an attribute")
            case 0x0D:
                if position < bytes.count, bytes[position] == 0x0A { position += 1 }
                out.append(inAttribute ? 0x20 : 0x0A)
            case 0x09, 0x0A:
                out.append(inAttribute ? 0x20 : byte)
            case 0..<0x20:
                throw error("a control character")
            default:
                out.append(byte)
            }
        }
        return out
    }

    /// Reads a reference after its `&`.
    private mutating func reference() throws -> [UInt8] {
        // The longest one is &#x10FFFF; but it may have zeros at the start.
        guard let end = bytes[position...].prefix(64).firstIndex(of: UInt8(ascii: ";")) else { throw error("& without a ;") }
        let name = String(decoding: bytes[position..<end], as: UTF8.self)
        position = end + 1
        switch name {
        case "amp": return [UInt8(ascii: "&")]
        case "lt": return [UInt8(ascii: "<")]
        case "gt": return [UInt8(ascii: ">")]
        case "quot": return [UInt8(ascii: "\"")]
        case "apos": return [UInt8(ascii: "'")]
        default: break
        }
        guard name.hasPrefix("#") else { throw error("entity &\(name); is not defined") }
        let isHex = name.hasPrefix("#x")
        let digits = name.dropFirst(isHex ? 2 : 1)
        guard let first = digits.utf8.first, first != UInt8(ascii: "+"),
              let code = UInt32(digits, radix: isHex ? 16 : 10),
              let scalar = Unicode.Scalar(code), XMLText.isAllowed(scalar) else {
            throw error("bad character reference &\(name);")
        }
        return Array(String(Character(scalar)).utf8)
    }

    /// The content up to a marker, as it is, and moves past the marker.
    private mutating func content(until marker: StaticString) throws -> [UInt8] {
        let start = position
        while position < bytes.count {
            let end = position
            if skip(marker) { return Array(bytes[start..<end]) }
            position += 1
        }
        throw error("the document ends too early")
    }

    private mutating func skip(_ token: StaticString) -> Bool {
        let count = token.utf8CodeUnitCount
        guard position + count <= bytes.count else { return false }
        for i in 0..<count where bytes[position + i] != token.utf8Start[i] { return false }
        position += count
        return true
    }

    @discardableResult
    private mutating func skipSpaces() -> Bool {
        let start = position
        while position < bytes.count, Self.isSpace(bytes[position]) { position += 1 }
        return position > start
    }

    static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    private func error(_ message: String) -> VCardError {
        let line = bytes[..<min(position, bytes.count)].reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
        return .invalidFormat("xCard, line \(line): \(message)")
    }
}
