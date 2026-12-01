# Changelog

All notable changes to swift-vcard are listed here.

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
