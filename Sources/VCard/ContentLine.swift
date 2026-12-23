/// A single property of a vCard, after unfolding.
///
/// `value` is the same as `VCardProperty.value`: the text without escapes for a
/// property with one text, and the value as it is written for the others. A
/// 2.1 value that declares `ENCODING=QUOTED-PRINTABLE` is decoded, with the
/// charset of its `CHARSET` parameter.
public struct ContentLine: Sendable, Equatable {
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

    /// The full property name including the group prefix, for example
    /// `item1.TEL`.
    public var fullName: String {
        if let group { return "\(group).\(name)" }
        return name
    }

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
}

/// A property parameter: `NAME` or `NAME=VALUE`.
public struct VCardParameter: Sendable, Equatable {
    /// The parameter name, uppercased.
    public let name: String
    /// The parameter value, or nil for a bare parameter.
    public let value: String?

    public init(name: String, value: String?) {
        self.name = name.uppercased()
        self.value = value
    }
}
