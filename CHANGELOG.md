# Changelog

All notable changes to swift-vcard are listed here.

## [Unreleased]

## [0.2.0] - 2026-12-23

### Changed (names)
- **Seven public types have new names**, because they are common ones:
  `Property`, `Parameter`, `Name`, `Address`, `Validator`, `ValidationIssue`,
  and `ValueType` now start with `VCard`, as in `VCardProperty`. The old names
  still work, with a warning.

### Changed (format and behavior)

- **xCard is now the format of RFC 6351.** Version 0.1.0 wrote its own XML, with
  a `<vCard>` root and uppercase names, that no other software can read, and
  could not read real xCard. Files in that format can't be read any more.
- jCard follows RFC 7095: a property that the library does not know has the type
  `unknown`, groups and lists in parameters are kept, `TEL` is `text` and `REV`
  is `timestamp`, every date form is in the extended format, and an `ADR` with
  lists inside a component is a nested array.
- The validator has the cardinalities of RFC 6350. A card may have several `FN`,
  `ORG`, `ADR`, `PHOTO`, `NOTE`, `TITLE`, and so on, properties with the same
  `ALTID` count as one, and a missing `FN` is an error. It knows every date and
  time form of RFC 6350, `VALUE=text` dates, and the rules of 3.0 and 2.1, and
  it checks `PREF`, `GENDER`, and `MEMBER`.
- `VCardProperty.value` of a URI, and of a property that the library does not know, is
  the value as it is written. It was unescaped before, which lost the difference
  between a separator and an escaped comma or semicolon. `VCardProperty.text` has it
  without the escapes.
- `VCardName(value:)` and `VCardAddress(value:)` accept fewer components (`N:Doe;Jane`)
  and more of them (RFC 9554).
- The names in `VCardProperty`, `ContentLine`, and `VCardParameter` are always uppercase.
- `VCardValueType` has the types of RFC 6350 and `other(_:)`. The cases that no RFC
  has, such as `telPi`, are gone.
- Changing the version converts pictures, sounds, and keys (`ENCODING=b` and
  `data:` URIs), `GEO`, `TZ`, dates, `VALUE=URL`, and the bare labels of 2.1
  (`TEL;HOME`), not only `PREF`.

### Added

- `VCard.serializeXCard(_:)` and `VCard.parseAllXCard(_:)` for documents with
  several cards, `VCardProperty.text`, and `VCardProperty.components`.

### Fixed

- A name, group, or parameter name with a line break or a `:` in it could add a
  line to the output. Such characters are now written as `-`, control characters
  are left out, and `serializeStrict()` throws for both.
- The properties of a 2.1 `AGENT` card were added to its parent. The card is now
  the value of `AGENT`. A card without `END:VCARD` no longer takes the next card
  with it.
- `SORT-AS="Harten","Rene"` lost its inner quotes to the value, and line breaks
  in a `LABEL` were read as `\n`.
- 2.1: a comma in a component is text and is not written with a backslash, the
  charsets `windows-125x`, `ISO-8859-2`, `Shift_JIS`, `EUC-JP`, and
  `ISO-2022-JP` are read, a text in an unknown charset is written as UTF-8 and
  says so, and a long text has soft line breaks instead of folds.
- A byte order mark, a lowercase `version:3.0`, and extra spaces in base64 are
  read.
- Large quoted-printable values and xCard texts with many entities took time
  that grows with the square of their size.

- A line break in a structured value (`N`, `ADR`, `ORG`, `NICKNAME`, ...) is escaped as `\n` when writing 3.0 and 4.0, so a value can no longer add a content line. A lone CR in any text value is escaped the same way.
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
  2.1 cannot quote or escape a parameter value, so there a `;`, `:` or line
  break in one is written as a space instead of breaking the line (use
  `serializeStrict` to get an error instead).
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
- `PID` lists are written without quotes, like `TYPE`.

### Added

- `VCard.parseAll(text:)` for text holding several cards.
- `maxDepth` parameters on `VCard.parseJCard`, `VCard.parseXCard`,
  `JCardParser.parse` and `XCardParser.parse`.
- Round-trip and hostile-input tests.
- `VCard.serializeStrict()`, `VCard.serializeStrict(version:)` and
  `ContentLineSerializer.serializeStrict(_:version:)`: like `serialize`, but
  they throw `VCardSerializationError.unrepresentable` instead of changing
  text the version cannot represent (today, a 2.1 parameter value holding
  `;`, `:` or a line break). `serialize` is unchanged and never throws.

### Changed (behavior)

- `VCard(text:)` throws when the text holds more than one card (it used to
  merge them); use `parseAll(text:)`.
- `VCardProperty.value` of the structured properties above keeps backslash
  escapes; `VCardName(value:)` / `VCardAddress(value:)` take that escaped form.
- README and API docs: the minimum is Swift 5.10, not "Swift 4.0+".

## [0.1.0] - 2026-12-01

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
