# swift-vcard API Guide

swift-vcard is a dependency-free vCard parser and serializer for Swift 5.10 or later.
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
let out  = try card.serialize()         // re-serialize in the source version
let as30 = try card.serialize(version: .v3_0)  // convert to 3.0 text
```

Serializing is strict by default: if the card holds text the target version
cannot represent (today only a vCard 2.1 parameter value with `;`, `:` or a
line break, which 2.1 cannot quote), `serialize` throws
`VCardError.unrepresentable`. Pass `mode: .lenient` to write those characters
as spaces instead; it never throws.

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
escapes `;` and `,` in plain text values, which some exports omit.

## Structured values and escaping

`N`, `ADR`, `ORG`, `GENDER`, `GEO`, `CATEGORIES` and `NICKNAME` hold several
components in one value. For these properties `Property.value` keeps its
backslash escapes, so `N:Smith\;Jones;John;;;` still reads as family
name `Smith;Jones`. Use `Property.structuredName` / `structuredAddress`
(`Name`, `Address`) to get unescaped components; `Name.value` and
`Address.value` escape every component separately. The serializer writes these
values as stored, and jCard/xCard export and import work on the components.
Every other property's `value` is unescaped.

Parameter values use RFC 6868 caret encoding (`^n`, `^'`, `^^`) in 3.0 and
4.0 and are quoted only when they contain `:` or `;` (or `,`, except in
`TYPE`). In 2.1, a value is quoted-printable decoded only when the property
declares `ENCODING=QUOTED-PRINTABLE`, and is written that way (with a
`CHARSET`) only when it needs it.

## Limits

`VCard.parseXCard` and `VCard.parseJCard` take a `maxDepth` (default 256) and
throw `VCardError.invalidFormat` for deeper nesting or truncated input.
`VCard(text:)` accepts one card; use `VCard.parseAll(text:)` for several.

## Requirements

- Swift 5.10 or later
- No dependencies
- Builds on macOS and Linux (Foundation only)
