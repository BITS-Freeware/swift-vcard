# swift-vcard API Guide

swift-vcard is a dependency-free vCard parser and serializer for Swift 4.0+.
It reads vCard 4.0 (RFC 6350), 3.0 (RFC 2426) and 2.1, and writes 4.0 and 3.0.
It also converts to and from jCard (RFC 7095) and xCard (RFC 6351).

## Core types

- `VCard` — a contact card: an ordered list of `Property` values plus a
  detected `version`.
- `Property` — one line: optional `group`, `name`, `parameters`, `value`.
- `VCardVersion` — `.v4_0`, `.v3_0`, `.v2_1`.
- `Validator` / `ValidationIssue` — RFC 6350 conformance checks.

## Parsing and serializing text

```swift
import VCard

let text = """
BEGIN:VCARD
VERSION:4.0
FN:Jane Q. Public
N:Public;Jane Q.;Ms.;;
TEL;TYPE=CELL:tel:+1-415-555-0100
END:VCARD
"""

let card = try VCard(text: text)        // parse (4.0, 3.0 or 2.1)
let out  = card.serialize()             // re-serialize in the source version
let as30 = card.serialize(version: .v3_0)  // convert to 3.0 text
```

`VCard(text:)` throws `VCardError` on malformed input. The detected version is
available as `card.version`.

## Inspecting properties

```swift
for p in card.properties {
    print(p.name, p.value)
    if p.hasType("CELL") { print("cell:", p.value) }
}

// Structured values, when the property carries them:
if let n = card.properties.first(where: { $0.name == "N" })?.structuredName {
    print(n.family, n.given)
}
```

`Property` exposes `parameterValue(_:)`, `hasParameter(_:)`, `types`, `pref`,
`altid`, `valueType`, `structuredName` and `structuredAddress`.

## jCard (RFC 7095)

```swift
let json = card.serializeJCard()          // VCard -> jCard JSON
let back = try VCard.parseJCard(json)     // jCard JSON -> VCard
```

## xCard (RFC 6351)

```swift
let xml  = card.serializeXCard()         // VCard -> xCard XML
let back = try VCard.parseXCard(xml)     // xCard XML -> VCard
```

## Validation

```swift
let issues = card.validate()             // or Validator.validate(card)
for issue in issues {
    print(issue.severity, issue.code, issue.message)
}
```

`Severity` is `.error` or `.warning`. Checks cover VERSION cardinality,
at-most-one property rules, a missing FN, and the date shapes of BDAY,
ANNIVERSARY, REV and TZ.

## Round-trip guarantee

Parse → serialize → parse yields an identical property sequence (names,
parameters, values, order). Byte-identity is not required: the serializer
escapes `;` and `,` in values, which some exports omit.

## Requirements

- Swift 4.0+
- No dependencies
- Builds on macOS and Linux (Foundation only)
