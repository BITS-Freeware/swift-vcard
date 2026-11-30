# Roadmap

Goal: `swift-vcard` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that reads vCard 2.1, 3.0 and 4.0, writes 3.0 and 4.0, and converts to and from jCard and xCard, losslessly for everything the RFCs define.

Fixed choices: Swift Package Manager only; Foundation only; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories).

Oracles: every example in RFC 6350, RFC 2426 (3.0), RFC 7095 (jCard) and RFC 6351 (xCard), written into tests with the section number in each test name; plus a hand-written corpus of exports shaped like Apple Contacts, Google Contacts and Outlook (fake people only: alice, bob, example.com).

## M0: Skeleton and CI
Package `VCard`, `scripts/check.sh`, CI.
Done when: check passes locally and on CI.

## M1: Content lines
Folding and unfolding (including 2.1 quoted-printable soft breaks), parameters, groups (`item1.TEL`), escaping, charset handling for 2.1.
Done when: tests cover each edge case.

## M2: 4.0 model
Every RFC 6350 property with its value type, cardinality, PREF and ALTID, structured N and ADR, and unknown X- properties kept.
Done when: every RFC 6350 example parses and round-trips.

## M3: 3.0 and 2.1 reading, 3.0 writing
Map older versions onto the 4.0 model (TYPE=PREF, base64 PHOTO, AGENT), and write 3.0 for older clients.
Done when: the RFC 2426 examples and the 2.1 corpus pass.

## M4: jCard and xCard
Both directions, preserving value types and parameters.
Done when: every RFC 7095 and RFC 6351 example round-trips through text, jCard and xCard.

## M5: Validation
Report RFC violations (missing FN, bad cardinality, malformed dates) as warnings or errors.
Done when: tests cover each rule.

## M6: Interop corpus
At least 20 hand-written exports shaped like the big address books parse, convert and round-trip.
Done when: the corpus passes.

## M7: Documentation and 0.1.0
API guide with examples, `CHANGELOG.md`, tag `v0.1.0`.
Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
