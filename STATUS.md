# Status

- **Current milestone:** M3 (3.0/2.1 reading, 3.0 writing) — done
- **Last done:** M3: 3.0 and 2.1 reading (TYPE=PREF→PREF param, base64 PHOTO,
  AGENT, soft-break, quoted-printable CHARSET), 3.0 writing (PREF param→TYPE label).
  RFC 2426 examples + 2.1 corpus parse and round-trip. 44 tests.
- **Next step:** M4 — jCard and xCard.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Linux (corelibs-foundation) quirk: splitting a CRLF string on a lone "\n"
  does NOT break where the "\n" is preceded by "\r" (returns 1 element),
  unlike macOS. Split on the two-char "\r\n" instead. Verified in a Linux
  container (swift:6.0). Parser splitLines is unaffected (manual char loop).
- Round-trip is defined as parse→serialize→parse giving an identical property
  sequence (names, parameters, values, order). Byte-identity is not required:
  the serializer escapes `;` and `,` in values, which some RFC examples omit.
- `Property.structuredName`/`structuredAddress` (not `name`/`address`) to avoid
  clashing with the `name` field.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 skeleton: Package.swift, VCard placeholder, check.sh, CI. CI green.
- 2026-11-30: M1 content-line layer (parser/serializer, VCardVersion, decision 0001). 24 tests.
- 2026-11-30: fixed fold test for Linux CRLF split quirk. M1 CI green.
- 2026-11-30: M2 4.0 model: VCard parse/serialize, Property, Name/Address, decision 0002. RFC 6350 7.2.5 + 8 round-trip. 35 tests. CI green (46554574530).
- 2026-11-30: M3 3.0/2.1 reading + 3.0 writing: version detection (rawLines char scan), TYPE=PREF↔PREF param, base64 PHOTO, AGENT, soft-break, quoted-printable CHARSET. RFC 2426 + 2.1 corpus round-trip. 44 tests. CI green (46563281679). Also untracked .build/ and added .gitignore.
