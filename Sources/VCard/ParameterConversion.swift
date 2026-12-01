import Foundation

/// Version-specific parameter conversion.
///
/// The model stores parameters exactly as written. When a card is serialized
/// in a different version than it was read in, the preference marker must be
/// translated because 4.0 uses a `PREF` parameter while 3.0 and 2.1 use a
/// `TYPE=PREF` label.
extension Array where Element == Parameter {
    /// Returns the parameters converted for the target version.
    ///
    /// - Writing 3.0/2.1: a `PREF` parameter is folded into a `TYPE=PREF`
    ///   label (appended to the last `TYPE` parameter, or a new one).
    /// - Writing 4.0: a `TYPE=PREF` label becomes a `PREF=1` parameter.
    /// - Same version (or nothing to convert): returned unchanged.
    func converted(for target: VCardVersion) -> [Parameter] {
        switch target {
        case .v4_0:
            return convertPrefLabelToParameter()
        case .v3_0, .v2_1:
            return convertParameterToPrefLabel()
        }
    }

    /// 4.0 target: turn a `TYPE=PREF` label into a `PREF=1` parameter.
    private func convertPrefLabelToParameter() -> [Parameter] {
        guard !hasPrefParameter, hasPrefLabel else { return self }
        var result: [Parameter] = []
        var addedPref = false
        for p in self {
            if p.name == "TYPE", let v = p.value {
                let kept = typeLabels(v).filter { $0.uppercased() != "PREF" }
                if kept.isEmpty {
                    continue
                }
                result.append(Parameter(name: "TYPE", value: kept.joined(separator: ",")))
                if !addedPref {
                    result.append(Parameter(name: "PREF", value: "1"))
                    addedPref = true
                }
            } else {
                result.append(p)
            }
        }
        return result
    }

    /// 3.0/2.1 target: turn a `PREF` parameter into a `TYPE=PREF` label.
    private func convertParameterToPrefLabel() -> [Parameter] {
        guard hasPrefParameter else { return self }
        var result: [Parameter] = []
        for p in self {
            if p.name == "PREF" {
                if let idx = result.lastIndex(where: { $0.name == "TYPE" }) {
                    let existing = result[idx].value ?? ""
                    result[idx] = Parameter(name: "TYPE",
                                            value: existing.isEmpty ? "PREF" : existing + ",PREF")
                } else {
                    result.append(Parameter(name: "TYPE", value: "PREF"))
                }
            } else {
                result.append(p)
            }
        }
        return result
    }

    private var hasPrefParameter: Bool {
        contains { $0.name == "PREF" }
    }

    private var hasPrefLabel: Bool {
        contains { p in
            guard p.name == "TYPE", let v = p.value else { return false }
            return typeLabels(v).contains { $0.uppercased() == "PREF" }
        }
    }

    /// Splits a `TYPE` value on commas, trimming whitespace.
    private func typeLabels(_ value: String) -> [String] {
        value.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
