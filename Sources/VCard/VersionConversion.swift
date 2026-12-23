import Foundation

/// Rewrites a property for another vCard version. The versions write
/// pictures, sounds, keys, positions, dates, and the preferred entry in
/// different ways; everything else is the same text in all of them.
extension VCardProperty {
    func converted(from source: VCardVersion, to target: VCardVersion) -> VCardProperty {
        guard source != target else { return self }
        var draft = Draft(self)
        if source == .v2_1 { draft.nameBareParameters() }
        if source != .v4_0, target == .v4_0 { draft.convertToV4() }
        if source == .v4_0 { draft.convertFromV4(to: target) }
        if target != .v4_0 { draft.useNames(of: target) }
        return VCardProperty(group: group, name: name, parameters: draft.parameters, value: draft.value)
    }
}

private struct Draft {
    let name: String
    var parameters: [VCardParameter]
    var value: String

    init(_ property: VCardProperty) {
        name = property.name.uppercased()
        parameters = property.parameters
        value = property.value
    }

    private mutating func remove(_ name: String) {
        parameters.removeAll { $0.name == name }
    }

    private mutating func set(_ name: String, _ value: String) {
        if let i = parameters.firstIndex(where: { $0.name == name }) {
            parameters[i] = VCardParameter(name: name, value: value)
        } else {
            parameters.append(VCardParameter(name: name, value: value))
        }
    }

    private var isBase64: Bool {
        ["B", "BASE64"].contains(parameters.value(named: "ENCODING")?.uppercased())
    }

    /// Removes the `TYPE` labels that match, and returns them.
    private mutating func takeLabels(where matches: (String) -> Bool) -> [String] {
        var taken: [String] = []
        parameters = parameters.compactMap { parameter in
            guard parameter.name == "TYPE", let value = parameter.value else { return parameter }
            let labels = VCardText.labels(value)
            let kept = labels.filter { !matches($0.uppercased()) }
            taken += labels.filter { matches($0.uppercased()) }
            if kept.count == labels.count { return parameter }
            return kept.isEmpty ? nil : VCardParameter(name: "TYPE", value: kept.joined(separator: ","))
        }
        return taken
    }

    // MARK: - From 2.1

    /// 2.1 writes `TEL;HOME;VOICE` where the later versions name the
    /// parameter: `TEL;TYPE=HOME,VOICE`. How a 2.1 value was encoded has no
    /// meaning in the other versions.
    mutating func nameBareParameters() {
        var labels: [String] = []
        var result: [VCardParameter] = []
        for parameter in parameters {
            let label = parameter.name.uppercased()
            switch (label, parameter.value) {
            case ("CHARSET", _), ("QUOTED-PRINTABLE", nil), ("7BIT", nil), ("8BIT", nil): continue
            case ("BASE64", nil): result.append(VCardParameter(name: "ENCODING", value: "BASE64"))
            case ("ENCODING", let value?) where !["B", "BASE64"].contains(value.uppercased()): continue
            case (_, nil): labels.append(label)
            default: result.append(parameter)
            }
        }
        if !labels.isEmpty { result.append(VCardParameter(name: "TYPE", value: labels.joined(separator: ","))) }
        parameters = result
    }

    // MARK: - To 4.0

    mutating func convertToV4() {
        if !takeLabels(where: { $0 == "PREF" }).isEmpty, !parameters.contains(where: { $0.name == "PREF" }) {
            parameters.append(VCardParameter(name: "PREF", value: "1"))
        }
        switch parameters.value(named: "VALUE")?.lowercased() {
        case "url", "cid", "content-id": set("VALUE", "uri")
        case "phone-number", "vcard", "binary": remove("VALUE")
        default: break
        }
        switch name {
        case "PHOTO", "LOGO", "SOUND", "KEY":
            let formats = takeLabels { [name] in MediaFormat.mediaType(ofLabel: $0, propertyName: name) != nil }
            let mediaType = formats.first.flatMap { [name] in MediaFormat.mediaType(ofLabel: $0.uppercased(), propertyName: name) }
            if isBase64 {
                remove("ENCODING")
                value = "data:\(mediaType ?? "application/octet-stream");base64,\(value)"
            } else if let mediaType {
                set("MEDIATYPE", mediaType)
            }
        case "GEO":
            let parts = value.split(whereSeparator: { $0 == ";" || $0 == "," })
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts.allSatisfy({ Double($0) != nil }) {
                value = "geo:\(parts[0]),\(parts[1])"
            }
        case "TZ" where parameters.value(named: "VALUE") == nil:
            let zone = DateFormat.basic(value, type: .utcOffset)
            if zone.hasPrefix("+") || zone.hasPrefix("-"),
               DateFormat.isShape(zone.dropFirst(), digits: 4) || DateFormat.isShape(zone.dropFirst(), digits: 2) {
                value = zone
                set("VALUE", "utc-offset")
            }
        default:
            let type = parameters.value(named: "VALUE").map { VCardValueType($0) } ?? VCardValueType.defaultType(for: name)
            if let type { value = DateFormat.basic(value, type: type) }
        }
    }

    // MARK: - From 4.0

    mutating func convertFromV4(to target: VCardVersion) {
        if parameters.contains(where: { $0.name == "PREF" }) {
            remove("PREF")
            if let i = parameters.lastIndex(where: { $0.name == "TYPE" }), let types = parameters[i].value, !types.isEmpty {
                parameters[i] = VCardParameter(name: "TYPE", value: types + ",PREF")
            } else {
                set("TYPE", "PREF")
            }
        }
        switch name {
        case "PHOTO", "LOGO", "SOUND", "KEY":
            if isBase64 {
                break  // already as the older versions have it
            } else if let (mediaType, data) = MediaFormat.base64Data(ofURI: value) {
                value = data
                remove("VALUE")
                remove("MEDIATYPE")
                set("ENCODING", "b")
                if let label = MediaFormat.label(ofMediaType: mediaType) {
                    parameters.append(VCardParameter(name: "TYPE", value: label))
                }
            } else if ["uri", nil].contains(parameters.value(named: "VALUE")?.lowercased()) {
                // The default is an inline value before 4.0.
                set("VALUE", "uri")
            }
        case "GEO" where value.lowercased().hasPrefix("geo:"):
            let parts = value.dropFirst(4).prefix { $0 != ";" }.split(separator: ",")
            if parts.count >= 2 { value = "\(parts[0]);\(parts[1])" }
        case "TZ" where parameters.value(named: "VALUE")?.lowercased() == "utc-offset":
            remove("VALUE")
            value = DateFormat.extended(value, type: .utcOffset)
        default:
            break
        }
    }

    /// 2.1 says `BASE64` where 3.0 says `b`, and `URL` where it says `uri`.
    mutating func useNames(of target: VCardVersion) {
        if isBase64 { set("ENCODING", target == .v2_1 ? "BASE64" : "b") }
        switch parameters.value(named: "VALUE")?.lowercased() {
        case "uri" where target == .v2_1: set("VALUE", "URL")
        case "url" where target == .v3_0: set("VALUE", "uri")
        default: break
        }
    }
}

/// The formats that 2.1 and 3.0 name with a `TYPE` label and 4.0 with a media
/// type.
enum MediaFormat {
    static func mediaType(ofLabel label: String, propertyName: String) -> String? {
        // Some writers have the media type itself as the label.
        if label.contains("/") { return label.lowercased() }
        switch (propertyName, label) {
        case ("KEY", "PGP"): return "application/pgp-keys"
        case ("KEY", "X509"): return "application/pkix-cert"
        case ("KEY", _): return nil
        case ("SOUND", "WAVE"), ("SOUND", "WAV"): return "audio/wav"
        case ("SOUND", "BASIC"), ("SOUND", "MPEG"), ("SOUND", "AAC"), ("SOUND", "OGG"):
            return "audio/" + label.lowercased()
        case ("SOUND", _): return nil
        case (_, "JPEG"), (_, "JPG"): return "image/jpeg"
        case (_, "GIF"), (_, "PNG"), (_, "BMP"), (_, "TIFF"), (_, "WEBP"), (_, "HEIC"):
            return "image/" + label.lowercased()
        default: return nil
        }
    }

    static func label(ofMediaType mediaType: String) -> String? {
        switch mediaType {
        case "application/pgp-keys": return "PGP"
        case "application/pkix-cert": return "X509"
        case "audio/wav", "audio/x-wav", "audio/wave": return "WAVE"
        default:
            let parts = mediaType.split(separator: "/")
            guard parts.count == 2, ["image", "audio"].contains(parts[0]) else { return nil }
            return parts[1].uppercased()
        }
    }

    /// The media type and the text of a `data:` URI (RFC 2397) that is in
    /// base64.
    static func base64Data(ofURI uri: String) -> (mediaType: String, data: String)? {
        guard uri.prefix(5).lowercased() == "data:", let comma = uri.utf8.firstIndex(of: 0x2C) else { return nil }
        let fields = uri[..<comma].dropFirst(5).lowercased().split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count > 1, fields.last == "base64" else { return nil }
        return (String(fields[0]), String(uri[comma...].dropFirst()))
    }
}
