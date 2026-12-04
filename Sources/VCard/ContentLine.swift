/// A single property of a vCard, after unfolding.
///
/// `value` is the unescaped value: for 3.0/4.0 text values the backslash
/// escapes are removed, and for 2.1 quoted-printable values the QP encoding
/// is decoded and the bytes are decoded with the CHARSET parameter
/// (US-ASCII when the parameter is absent). 2.1 values are only decoded when
/// `ENCODING=QUOTED-PRINTABLE` is declared.
///
/// The multi-component properties (`N`, `ADR`, `ORG`, `GENDER`, `GEO`,
/// `CATEGORIES`, `NICKNAME`) are the exception: their value keeps its backslash
/// escapes so the components can be split on unescaped separators.
public struct ContentLine: Sendable, Equatable {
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

    /// The full property name including the group prefix, for example
    /// `item1.TEL`.
    public var fullName: String {
        if let group { return "\(group).\(name)" }
        return name
    }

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
}

/// A property parameter: `NAME` or `NAME=VALUE`.
public struct Parameter: Sendable, Equatable {
    /// The parameter name, uppercased.
    public let name: String
    /// The parameter value, or nil for a bare parameter.
    public let value: String?

    public init(name: String, value: String?) {
        self.name = name
        self.value = value
    }
}
