# 0004 — Validation rules and severity

The list of rules is superseded by [0007](0007-validation-rules-of-each-version.md).

## Context

M5 of the roadmap asks for validation: report RFC violations (missing `FN`,
bad cardinality, malformed dates) as warnings or errors, with tests covering
each rule. The library must decide which RFC 6350 rules are practical to
check statically and how to surface the findings.

## Decision

A `Validator` type (and a `VCard.validate()` convenience) returns an array of
`ValidationIssue` values, each carrying a `severity` (`.warning` or `.error`),
a stable machine-readable `code`, a human-readable `message`, and the property
name the finding is about.

The rules checked, and their severity:

- **Cardinality (error).** `VERSION` must appear exactly once. The at-most-one
  properties from RFC 6350 Section 6.2 (`UID`, `N`, `FN`, `ORG`, `BDAY`,
  `ANNIVERSARY`, `ADR`, `PHOTO`, `SOUND`, `LOGO`, `NOTE`, `REV`, `TZ`, `LANG`,
  `TITLE`, `ROLE`) must not appear more than once. Properties that may repeat
  (`TEL`, `EMAIL`, `IMPP`, `URL`, `CATEGORIES`, `X-`, …) are not flagged.
- **Missing `FN` (warning).** `FN` is optional but recommended
  (RFC 6350 Section 6.3.2); a card without one gets a warning, not an error.
- **Malformed dates (error).** `BDAY` and `ANNIVERSARY` must be a valid
  date-and-or-time, `REV` a valid date-time-stamp (date + time + zone), and
  `TZ` a valid utc-offset (`+HHMM`/`-HHMM`). Values are checked in the vCard
  *basic* format (the form stored in the model): dates as `YYYYMMDD` or
  `--MMDD`, times as `HHMM`/`HHMMSS` with an optional zone.

Findings are returned in a stable order (cardinality, then `FN`, then dates)
so tests can compare them directly.

## Consequences

- Validation is purely additive: it never mutates the model and never throws,
  so it cannot break parsing or serialization.
- The date checks validate shape and field ranges (month 1–12, day 1–31,
  hour/minute/second 0–59) but not calendar validity (e.g. `20240231` is
  accepted). That is the right scope for a static check; a full calendar
  validator would need a date library and is out of scope.
- The utc-offset grammar is strict (`+HHMM`/`-HHMM`, four digits) per
  RFC 6350; the shorter `+HH` form is rejected.
- The `atMostOne` set and the date-shape helpers are the only place the rule
  knowledge lives, so extending the validator is a single-file change.
