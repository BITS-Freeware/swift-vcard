import Foundation

/// A parsed vCard document.
///
/// The full model is built up over the milestones; this type exists so the
/// package has a stable public entry point from M0.
public struct VCard: Sendable {
    /// The vCard version declared by the document (2.1, 3.0 or 4.0).
    public let version: String

    public init(version: String) {
        self.version = version
    }
}
