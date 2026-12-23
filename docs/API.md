# swift-vcard API Guide

swift-vcard is a dependency-free vCard parser and serializer for Swift 5.10 or later.
It reads and writes vCard 4.0 (RFC 6350), 3.0 (RFC 2426), and 2.1.
It also converts to and from jCard (RFC 7095) and xCard (RFC 6351).

## Core types

- `VCard` — a contact card: an ordered list of `VCardProperty` values plus a
  detected `version`.
- `VCardProperty` — one line: optional `group`, `name`, `parameters`, `value`.
- `VCardVersion` — `.v4_0`, `.v3_0`, `.v2_1`.
- `VCardValidator` / `VCardValidationIssue` — RFC 6350 conformance checks.

## Parsing and serializing text

```swift
import VCard

let text = """
BEGIN:VCARD
VERSION:4.0
FN:Jane Q. Public
N:Public;Jane;Q.;Ms.;
TEL;TYPE=cell;VALUE=uri:tel:+1-415-555-0100
END:VCARD
"""

let card = try VCard(text: text)        // parse (4.0, 3.0, or 2.1)
let out  = card.serialize()             // re-serialize in the source version
let as30 = card.serialize(version: .v3_0)  // convert to 3.0 text
```

`serialize(version:)` also converts what the versions write in different ways:
the preferred entry, pictures, sounds, and keys, `GEO`, `TZ`, and dates.

`serialize` never throws, and no text in a card can add a line to the output. It
leaves out control characters, writes a `-` for a character that can't be in a
name, and writes a `;`, `:`, or line break in a 2.1 parameter value, which 2.1
cannot quote, as a space. To get an error instead, call
`try card.serializeStrict()` or `try card.serializeStrict(version:)`, which throw
`VCardSerializationError.unrepresentable`.

`VCard(text:)` throws `ContentLineError` for a line without a `:`, and
`VCardError` for text with several cards. The detected version is
`card.version`.

## Inspecting properties

```swift
for p in card.properties {
    print(p.name, p.text)
    if p.hasType("cell") { print("cell:", p.value) }
}

// Structured values, when the property carries them:
if let n = card.properties.first(where: { $0.name == "N" })?.structuredName {
    print(n.family, n.given)
}
```

`VCardProperty` has `text`, `components`, `parameterValue(_:)`, `hasParameter(_:)`,
`types`, `pref`, `altid`, `valueType`, `structuredName`, and
`structuredAddress`.

## jCard (RFC 7095)

```swift
let json = card.serializeJCard()          // VCard -> jCard JSON
let back = try VCard.parseJCard(json)     // jCard JSON -> VCard
```

## xCard (RFC 6351)

```swift
let xml  = card.serializeXCard()         // VCard -> xCard XML
let back = try VCard.parseXCard(xml)     // xCard XML -> VCard

let many = VCard.serializeXCard(cards)   // several cards in one document
let all  = try VCard.parseAllXCard(many)
```

Both are forms of vCard 4.0, so a 3.0 or 2.1 card is converted, and a parsed card
always has the version 4.0. An element of another namespace is an `XML` property.

## Validation

```swift
let issues = card.validate()             // or Validator.validate(card)
for issue in issues {
    print(issue.severity, issue.code, issue.message)
}
```

`Severity` is `.error` or `.warning`. The codes are `missing-version`,
`duplicate-version`, `missing-fn`, `missing-n`, `duplicate-property`,
`malformed-date`, `malformed-pref`, `malformed-gender`, and
`member-without-group`. The rules are those of the version of the card.

## Round-trip guarantee

Parse → serialize → parse yields an identical property sequence (names,
parameters, values, order). Byte-identity is not required: the serializer
escapes `;` and `,` in plain text values, which some exports omit. In 2.1, which
has no lists inside a component, an escaped comma and a separator are the same.

## Structured values and escaping

What `VCardProperty.value` holds depends on the property:

- One text, such as `FN` or `NOTE`: the text itself, without escapes.
- `N`, `ADR`, `ORG`, `GENDER`, `CATEGORIES`, and `NICKNAME`: the value with its
  backslash escapes, so that `N:Smith\;Jones;John;;;` still reads as the family
  name `Smith;Jones`. Read it with `components`, `structuredName`, or
  `structuredAddress` (`VCardName`, `VCardAddress`), which have no escapes. `VCardName.value`
  and `VCardAddress.value` write the escapes.
- A URI, a date, a number, or a property that the library does not know: the
  value as it is written.

`VCardProperty.text` is the whole value without escapes for any property.

Parameter values use RFC 6868 caret encoding (`^n`, `^'`, `^^`) in 3.0 and
4.0 and are quoted only when they contain `:` or `;` (or `,`, except in
`TYPE` and `PID`). In 2.1, a value is quoted-printable decoded only when the property
declares `ENCODING=QUOTED-PRINTABLE`, and is written that way when it is long or
has characters that need it (with a `CHARSET` when it is not ASCII).

## Limits

`VCard.parseXCard` and `VCard.parseJCard` take a `maxDepth` (default 256) and
throw `VCardError.invalidFormat` for deeper nesting or truncated input.
`VCard(text:)` accepts one card; use `VCard.parseAll(text:)` for several.

## Requirements

- Swift 5.10 or later
- No dependencies
- macOS, iOS, and Linux (Foundation only)
