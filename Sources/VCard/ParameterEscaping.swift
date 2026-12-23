/// RFC 6868 caret encoding for parameter values in 3.0 and 4.0.
///
/// A parameter value cannot hold a double quote or a line break, so they are
/// written as `^'` and `^n`, and a literal caret as `^^`. Any other `^`
/// sequence is left as it is. A CR, with or without a LF, is a line break.
enum ParameterEscaping {
    static func encode(_ value: String) -> String {
        guard value.utf8.contains(where: { $0 == 0x5E || $0 == 0x22 || $0 == 0x0A || $0 == 0x0D }) else { return value }
        var out: [UInt8] = []
        var afterCR = false
        for byte in value.utf8 {
            defer { afterCR = byte == 0x0D }
            switch byte {
            case 0x5E: out += [0x5E, 0x5E]
            case 0x22: out += [0x5E, 0x27]
            case 0x0A where afterCR: continue
            case 0x0A, 0x0D: out += [0x5E, 0x6E]
            default: out.append(byte)
            }
        }
        return String(decoding: out, as: UTF8.self)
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
