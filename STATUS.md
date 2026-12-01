# Status

- **Current milestone:** M2 (4.0 model) — starting
- **Last done:** M1 content-line layer, CI green (run 46546543334).
- **Next step:** build the 4.0 model (Property, VCard) on top of ContentLine.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Linux (corelibs-foundation) quirk: splitting a CRLF string on a lone "\n"
  does NOT break where the "\n" is preceded by "\r" (returns 1 element),
  unlike macOS. Split on the two-char "\r\n" instead. Verified in a Linux
  container (swift:6.0). Parser splitLines is unaffected (manual char loop).

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 skeleton: Package.swift, VCard placeholder, check.sh, CI. CI green.
- 2026-11-30: M1 content-line layer (parser/serializer, VCardVersion, decision 0001). 24 tests.
- 2026-11-30: fixed fold test for Linux CRLF split quirk. M1 CI green.
