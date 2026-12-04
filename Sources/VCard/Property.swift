/// A single vCard property in the model.
///
/// `value` is the unescaped value (the content-line layer has already
/// removed backslash escapes or decoded 2.1 quoted-printable), except for
/// the multi-component properties (`N`, `ADR`, `ORG`, `GENDER`, `GEO`,
/// `CATEGORIES`, `NICKNAME`), which keep their backslash escapes; read those
/// through `structuredName`, `structuredAddress` or split them with the
/// escape rules in mind. The value
/// type is carried by the `VALUE` parameter, 4.0-style, so unknown and `X-`
/// properties are represented exactly as written.
public struct Property: Sendable, Equatable {
    /// The group prefix, if any (for example `item1` in `item1.TEL`).
    public let group: String?
    /// The property name, uppercased (for example `TEL`).
    public let name: String
    /// The parameters, in order.
    public let parameters: [Parameter]
    /// The unescaped value.
    public let value: String

    public init(group: String?, name: String, parameters: [Parameter], value: String) {
        self.group = group
        self.name = name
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
        for parameter in parameters where parameter.name.caseInsensitiveCompare(name) == .orderedSame {
            return parameter.value
        }
        return nil
    }

    /// Whether a parameter with the given (case-insensitive) name is present.
    public func hasParameter(_ name: String) -> Bool {
        parameters.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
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
        var result: [String] = []
        for parameter in parameters where parameter.name.caseInsensitiveCompare("TYPE") == .orderedSame {
            guard let value = parameter.value else { continue }
            result += value.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
        }
        return result
    }

    /// Whether a `TYPE` label equal to `type` (case-insensitive) is present.
    public func hasType(_ type: String) -> Bool {
        types.contains { $0.caseInsensitiveCompare(type) == .orderedSame }
    }

    // MARK: - Structured value accessors

    /// The structured `N` value, or nil when the property is not `N` or the
    /// value is not well-formed.
    public var structuredName: Name? {
        guard name == "N" else { return nil }
        return Name(value: value)
    }

    /// The structured `ADR` value, or nil when the property is not `ADR` or
    /// the value is not well-formed.
    public var structuredAddress: Address? {
        guard name == "ADR" else { return nil }
        return Address(value: value)
    }
}
