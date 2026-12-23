/// A property as jCard and xCard see it: a name, parameters, and values that
/// all have a stated type and no backslash escapes. `VCardProperty` has the text
/// of a content line instead; this type is the step between the two.
struct TypedProperty {
    /// What the property holds.
    enum Content: Equatable {
        /// One value, or several for a list such as `CATEGORIES`.
        case values([String])
        /// One value with components, each with one or more items.
        case structured([[String]])
    }

    var group: String?
    /// The uppercase name.
    var name: String
    /// The uppercase name and the values of each parameter, without `VALUE`.
    var parameters: [(name: String, values: [String])]
    /// The type identifier, or `unknown`.
    var type: String
    var content: Content

    static let unknown = "unknown"

    /// The parameters whose value is a list with commas.
    private static let listParameters: Set<String> = ["TYPE", "PID", "SORT-AS"]
}

// MARK: - From a content line

extension TypedProperty {
    /// Reads a property of a 4.0 card.
    init(_ property: VCardProperty) {
        group = property.group
        name = property.name
        parameters = Self.groupedParameters(property.parameters)

        var type = property.parameters.value(named: "VALUE").map { VCardValueType($0) }
            ?? VCardValueType.defaultType(for: name)
        // The examples of RFC 6350 have offsets without a VALUE, and RFC 7095
        // (appendix B) gives them the type that they should have.
        if name == "TZ", property.valueType == nil, DateFormat.isOffset(property.value[...]) { type = .utcOffset }
        self.type = type?.identifier ?? Self.unknown
        let value = property.value
        switch ValueForm(propertyName: name, valueParameter: type?.identifier) {
        case .text:
            content = .values([value])
        case .list:
            content = .values(VCardText.components(value, separator: ","))
        case .structured:
            let components = VCardText.splitUnescaped(value, on: ";")
            // Only the components of a name and an address are lists.
            let haveItems = name == "N" || name == "ADR"
            content = .structured(components.map {
                haveItems ? VCardText.components($0, separator: ",") : [VCardText.unescape($0)]
            })
        case .raw where name == "CLIENTPIDMAP":
            content = .structured(value.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
                .map { [String($0)] })
        case .raw:
            switch type {
            case .text:
                content = .values([VCardText.unescape(value)])
            case .date, .time, .dateTime, .dateAndOrTime, .timestamp, .boolean, .integer, .float, .utcOffset:
                content = .values(value.split(separator: ",", omittingEmptySubsequences: false).map(String.init))
            case .uri, .languageTag, .other, nil:
                content = .values([value])
            }
        }
    }

    private static func groupedParameters(_ parameters: [VCardParameter]) -> [(name: String, values: [String])] {
        var result: [(name: String, values: [String])] = []
        for parameter in parameters where parameter.name != "VALUE" {
            let value = parameter.value ?? ""
            let values = listParameters.contains(parameter.name) ? VCardText.labels(value) : [value]
            if let i = result.firstIndex(where: { $0.name == parameter.name }) {
                result[i].values += values
            } else {
                result.append((parameter.name, values))
            }
        }
        return result
    }
}

// MARK: - To a content line

extension VCardProperty {
    /// Makes the property of a 4.0 card.
    init(_ typed: TypedProperty) {
        let name = typed.name.uppercased()
        var parameters = typed.parameters.map { VCardParameter(name: $0.name, value: $0.values.joined(separator: ",")) }
        let defaultType = VCardValueType.defaultType(for: name)
        let type = typed.type.lowercased() == TypedProperty.unknown ? nil : VCardValueType(typed.type)
        if let type, type != defaultType {
            parameters.append(VCardParameter(name: "VALUE", value: type.identifier))
        }

        let form = ValueForm(propertyName: name, valueParameter: (type ?? defaultType)?.identifier)
        let value: String
        if let type {
            value = Self.value(of: typed.content, name: name, form: form, type: type)
        } else {
            // The text of an unknown value is what a content line holds.
            value = form.modelValue(ofLine: Self.joined(typed.content, transform: { $0 }))
        }
        self.init(group: typed.group, name: name, parameters: parameters, value: value)
    }

    private static func value(
        of content: TypedProperty.Content, name: String, form: ValueForm, type: VCardValueType
    ) -> String {
        switch form {
        case .text:
            return joined(content) { $0 }
        case .structured:
            // One text is one component, whatever is in it.
            return joined(content, transform: VCardText.escape)
        case .list:
            return joined(content, transform: VCardText.escape)
        case .raw:
            // The URI of a CLIENTPIDMAP has no escapes.
            return joined(content, transform: type == .text && name != "CLIENTPIDMAP" ? VCardText.escape : { $0 })
        }
    }

    private static func joined(_ content: TypedProperty.Content, transform: (String) -> String) -> String {
        switch content {
        case .values(let values):
            return values.map(transform).joined(separator: ",")
        case .structured(let components):
            return components.map { $0.map(transform).joined(separator: ",") }.joined(separator: ";")
        }
    }
}

extension ValueForm {
    /// The value that `VCardProperty` holds for the text of a 3.0 or 4.0 line.
    func modelValue(ofLine text: String) -> String {
        self == .text ? VCardText.unescape(text) : text
    }
}
