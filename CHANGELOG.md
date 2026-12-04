# Changelog

All notable changes to swift-vcard are listed here.

## Unreleased

### Fixed

- `N`, `ADR`, `ORG`, `GENDER`, `GEO`, `CATEGORIES` and `NICKNAME` round-trip:
  separators are no longer escaped on output, and escaped separators stay
  inside their component on input. jCard and xCard export and import use the
  components. See docs/decisions/0005.
- xCard parser: truncated input (`<vCard`) throws instead of trapping, and
  nesting deeper than `maxDepth` (default 256) throws instead of overflowing
  the stack. jCard has the same `maxDepth` guard.
- vCard 2.1: a trailing `=` is a soft line break only on quoted-printable
  lines; values are decoded only with `ENCODING=QUOTED-PRINTABLE`; writing
  non-ASCII values to 2.1 no longer erases them (adds `CHARSET=UTF-8`).
- Parameter values are escaped with RFC 6868 carets and quoted only when
  needed (`TYPE=home,work` is no longer written as `TYPE="home,work"`).
  2.1 cannot quote or escape a parameter value, so a `;`, `:` or line break
  in one no longer breaks the line: see `SerializationMode` below.
- jCard parser throws on out-of-range integers (including below `Int.min`,
  which Foundation on Linux casts to a wrong value), `true` given as an
  integer, null/non-numeric floats and non-string array members instead of
  writing wrong values.
- jCard serializer no longer traps on non-finite floats and no longer turns
  malformed integers into `0`.
- Line folding works on unicode scalars, so a grapheme cluster longer than 75
  octets can be folded.
- Parameter parsing no longer indexes a token with another string's index.
- Content lines and xCard are scanned by unicode scalar: a `:`, `;`, quote or
  XML markup character followed by a combining mark is still that character.
- 2.1 quoted-printable decoding no longer traps on a trailing `=` or an `=`
  followed by a combining mark; a trailing soft break ends the value.
- 2.1 quoted-printable values are written with `=` soft line breaks (never
  white-space folds, which could drop an `=` or split an `=XX` escape), and
  joining many soft-broken lines is linear instead of quadratic.
- `VCard.parseAll(text:)` no longer ends a card at a folded line that reads
  `END:VCARD`.
- xCard attribute values escape quotes and line breaks; xCard parameters are
  read in a fixed (sorted) order.
- `PID` lists are written without quotes, like `TYPE`.

### Added

- `VCard.parseAll(text:)` for text holding several cards.
- `maxDepth` parameters on `VCard.parseJCard`, `VCard.parseXCard`,
  `JCardParser.parse` and `XCardParser.parse`.
- Round-trip and hostile-input tests.
- `SerializationMode` (`.strict`, the default, and `.lenient`), taken by
  `VCard.serialize(mode:)`, `VCard.serialize(version:mode:)` and
  `ContentLineSerializer(mode:)`. It covers text the target version cannot
  represent: today, a vCard 2.1 parameter value holding `;`, `:` or a line
  break. Strict throws the new `VCardError.unrepresentable`; lenient writes
  those characters as spaces.

### Changed (behavior)

- **Source break:** `VCard.serialize()`, `VCard.serialize(version:)` and
  `ContentLineSerializer.serialize(_:version:)` now throw, so callers need
  `try`. Only 2.1 output can throw (see `SerializationMode`); pass
  `mode: .lenient` to never throw. `VCardError` gains the
  `unrepresentable` case, which breaks exhaustive switches over it.

- `VCard(text:)` throws when the text holds more than one card (it used to
  merge them); use `parseAll(text:)`.
- `Property.value` of the structured properties above keeps backslash
  escapes; `Name(value:)` / `Address(value:)` take that escaped form and
  return nil unless the component count is exactly 5 / 7.
- jCard/xCard shape `ORG`/`GENDER` with several components as arrays (xCard:
  repeated `<text>`), and `CATEGORIES`/`NICKNAME` as one array element (xCard:
  `<text>`) per item.
- README and API docs: the minimum is Swift 5.10, not "Swift 4.0+".

## 0.1.0 — 2026-12-01

First release.

### Added

- vCard 4.0 (RFC 6350) and 3.0 (RFC 2426) parsing and serialization; 2.1
  reading.
- Content-line layer: folding/unfolding, parameter and value escaping,
  quoted-printable and base64 handling.
- 4.0 model: `VCard`, `Property`, structured `Name` and `Address`.
- Version conversion between 4.0 and 3.0 text (including `PREF` parameter
  mapping).
- jCard (RFC 7095) and xCard (RFC 6351) serialization and parsing, both
  directions.
- RFC 6350 validation: VERSION cardinality, at-most-one property rules,
  missing FN, and date-shape checks for BDAY, ANNIVERSARY, REV and TZ.
- Interop corpus: 24 hand-written exports that parse, convert and
  round-trip.
- API guide (`docs/API.md`) and decision log (`docs/decisions/`).
