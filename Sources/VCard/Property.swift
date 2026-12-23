/// A single vCard property in the model.
///
/// What `value` holds depends on the property:
///
/// - For a property with one text, such as `FN` or `NOTE`, it is the text
///   itself, without backslash escapes.
/// - `N`, `ADR`, `ORG`, `GENDER`, `CATEGORIES`, and `NICKNAME` have several
///   texts in one value, so it keeps the backslash escapes that tell a
///   separator from a character of a text. Read them with `components`,
///   `structuredName`, or `structuredAddress`.
/// - For a URI, a date, a number, and any property that this library does not
///   know, it is the value as it is written. `text` removes the escapes.
///
/// A 2.1 value has no quoted-printable encoding, and its components have the
/// escapes of the later versions. The value type is in the `VALUE` parameter,
/// as in 4.0.
public struct VCardProperty: Sendable, Equatable {
    /// The group prefix, if any (for example `item1` in `item1.TEL`).
    public let group: String?
    /// The property name, uppercased (for example `TEL`).
    public let name: String
    /// The parameters, in order.
    public let parameters: [VCardParameter]
    /// The unescaped value.
    public let value: String

    public init(group: String?, name: String, parameters: [VCardParameter], value: String) {
        self.group = group
        self.name = name.uppercased()
        self.parameters = parameters
        self.value = value
    }

    /// Wraps a parsed content line.
    public init(_ line: ContentLine) {
        self.group = line.group
        self.name = line.name
        self.parameters = line.parameters
        self.value = line.value
    }

    // MARK: - Parameter accessors

    /// The value of the first parameter with the given (case-insensitive)
    /// name, or nil.
    public func parameterValue(_ name: String) -> String? {
        parameters.value(named: name.uppercased())
    }

    /// Whether a parameter with the given (case-insensitive) name is present.
    public func hasParameter(_ name: String) -> Bool {
        let name = name.uppercased()
        return parameters.contains { $0.name == name }
    }

    /// The value type from the `VALUE` parameter, if present.
    public var valueType: String? {
        parameterValue("VALUE")
    }

    /// The preference order from the `PREF` parameter, if present.
    public var pref: Int? {
        Int(parameterValue("PREF") ?? "")
    }

    /// The alternate identifier from the `ALTID` parameter, if present.
    public var altid: String? {
        parameterValue("ALTID")
    }

    /// The type labels from all `TYPE` parameters, comma-split and
    /// flattened, in order.
    public var types: [String] {
        parameters.filter { $0.name == "TYPE" }.flatMap { $0.value.map(VCardText.labels) ?? [] }
    }

    /// Whether a `TYPE` label equal to `type` (case-insensitive) is present.
    public func hasType(_ type: String) -> Bool {
        let type = type.uppercased()
        return types.contains { $0.uppercased() == type }
    }

    // MARK: - Structured value accessors

    /// The whole value as text, without backslash escapes.
    public var text: String {
        ValueForm(propertyName: name, valueParameter: valueType) == .text ? value : VCardText.unescape(value)
    }

    /// The components of the value, without backslash escapes: the texts
    /// between the semicolons, or between the commas for `CATEGORIES` and
    /// `NICKNAME`. A property with one text has one component.
    public var components: [String] {
        switch ValueForm(propertyName: name, valueParameter: valueType) {
        case .text: return [value]
        case .list: return VCardText.components(value, separator: ",")
        case .structured, .raw: return VCardText.components(value, separator: ";")
        }
    }

    /// The structured `N` value, or nil when the property is not `N`.
    public var structuredName: VCardName? {
        guard name == "N" else { return nil }
        return VCardName(value: value)
    }

    /// The structured `ADR` value, or nil when the property is not `ADR`.
    public var structuredAddress: VCardAddress? {
        guard name == "ADR" else { return nil }
        return VCardAddress(value: value)
    }
}
