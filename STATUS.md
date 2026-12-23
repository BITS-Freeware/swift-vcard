# Status

- **Current milestone:** 0.2.0, ready for release after the review of
  2026-12-23.
- **Last done:** a review of the whole library against RFC 6350, 6351, 6868,
  7095, and 2426 (decisions 0006 and 0007, 169 tests).
- **Next step:** release 0.2.0, then the ideas below.
- **Blocked on:** nothing.

## Needs the Maintainer

- Release 0.2.0. The CHANGELOG has the list. The xCard format changes: files that
  0.1.0 wrote as xCard can't be read any more, by this library or any other.
- Decide whether to rename public types with names that are common in an app
  (`Property`, `Parameter`, `Name`, `Address`, `Validator`, and `ValueType`),
  and whether to turn on the Swift 6 language mode. Both are breaking.

## Ideas

- Accessors for the components that RFC 9554 adds to `N` and `ADR`.
- Reading on after a line that is not a content line, with a list of the
  problems, for damaged exports.

## Notes

- `append(contentsOf:)` of a `String.UnicodeScalarView` copies the string each
  time, and so does changing `String.unicodeScalars` in place. Build long texts
  as `[UInt8]`.
- A round trip is parse, serialize, and parse with the same properties. The
  bytes may differ, because the serializer escapes `;` and `,` in texts.

## Log

- 2026-12-23: review: xCard and jCard rewritten to the RFCs, validator rules,
  version conversion, 2.1 fixes. Tests: 109 -> 169.
- Older entries are in [docs/LOG.md](docs/LOG.md).
