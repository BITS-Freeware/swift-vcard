/// RFC 6868 caret encoding for parameter values in 3.0 and 4.0.
///
/// A parameter value cannot hold a double quote or a line break, so they are
/// written as `^'` and `^n`, and a literal caret as `^^`. Any other `^`
/// sequence is left as it is.
enum ParameterEscaping {
    static func encode(_ value: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in value.unicodeScalars {
            switch scalar {
            case "^": out.append(contentsOf: "^^".unicodeScalars)
            case "\n": out.append(contentsOf: "^n".unicodeScalars)
            case "\r": continue
            case "\"": out.append(contentsOf: "^'".unicodeScalars)
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    static func decode(_ value: String) -> String {
        guard value.unicodeScalars.contains("^") else { return value }
        var out = String.UnicodeScalarView()
        var caret = false
        for scalar in value.unicodeScalars {
            if caret {
                caret = false
                switch scalar {
                case "^": out.append("^")
                case "n", "N": out.append("\n")
                case "'": out.append("\"")
                default: out.append("^"); out.append(scalar)
                }
            } else if scalar == "^" {
                caret = true
            } else {
                out.append(scalar)
            }
        }
        if caret { out.append("^") }
        return String(out)
    }

    private static let listParameters: Set<String> = ["TYPE", "PID"]

    /// Whether a (decoded) parameter value must be written in double quotes.
    /// `TYPE` and `PID` are lists whose commas separate items (RFC 6350
    /// section 5), so commas do not force quotes there; in every other
    /// parameter a comma would split the value.
    static func needsQuotes(_ value: String, parameterName: String) -> Bool {
        for scalar in value.unicodeScalars {
            if scalar == ";" || scalar == ":" { return true }
            if scalar == "," && !Self.listParameters.contains(parameterName.uppercased()) { return true }
        }
        return false
    }
}
