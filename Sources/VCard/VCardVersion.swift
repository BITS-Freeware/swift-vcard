import Foundation

/// The vCard version a document declares.
public enum VCardVersion: Sendable, Equatable, Hashable {
    case v2_1
    case v3_0
    case v4_0

    /// The value of the VERSION property for this version.
    public var versionString: String {
        switch self {
        case .v2_1: return "2.1"
        case .v3_0: return "3.0"
        case .v4_0: return "4.0"
        }
    }

    /// Parses a VERSION property value. Spaces around it do not count.
    public init?(versionString: String) {
        switch versionString.filter({ $0 != " " && $0 != "\t" }) {
        case "2.1": self = .v2_1
        case "3.0": self = .v3_0
        case "4.0": self = .v4_0
        default: return nil
        }
    }

    /// Whether parameter values may be quoted in this version.
    /// In 2.1 a double quote is a literal character in a parameter value.
    public var quotedParameterValues: Bool {
        self != .v2_1
    }
}
