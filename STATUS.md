# Status

- **Current milestone:** 0.2.0, released after the review of
  2026-12-23.
- **Last done:** a review of the whole library against RFC 6350, 6351, 6868,
  7095, and 2426 (decisions 0006 and 0007, 169 tests).
- **Next step:** the ideas below.
- **Blocked on:** nothing.

## Needs the Maintainer

- Decide whether to turn on the Swift 6 language mode, which is breaking.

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
- 2026-12-23: every public type with a common name now starts with `VCard`
  (decision 0008).
- 2026-12-23: version 0.2.0.
- 2026-12-24: releases come from a workflow once CI passes on `main`.
- 2026-12-25: the README lists the web pages to keep current with each release.
- Older entries are in [docs/LOG.md](docs/LOG.md).
- 2026-12-29: the working guide says which cryptography may be added.
