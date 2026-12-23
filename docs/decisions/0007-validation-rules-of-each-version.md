# 0007: Validation Rules of Each Version

## Context

The validator reported an error for a second `FN`, `ORG`, `ADR`, `PHOTO`,
`NOTE`, `TZ`, `LANG`, `TITLE`, and others, which RFC 6350 allows any number of
times, so an ordinary card with a home and a work address was not valid. It
also refused `BDAY:1985`, `BDAY;VALUE=text:circa 1800`, `TZ:Raleigh`, and every
date of a 3.0 card in the extended format, and it only warned when `FN` was
missing, which RFC 6350 requires.

## Decision

- The properties that may be there once are those with the cardinality `*1` in
  RFC 6350, 6474, and 9554. Properties with the same `ALTID` count as one.
- A missing `FN` is an error in 3.0 and 4.0, and a missing `N` in 2.1 and 3.0.
- The type of a value decides how it is checked, for any property: the type is
  the `VALUE` parameter, or the default of the property. The shapes are the
  whole grammar of RFC 6350 section 4.3, with the length of each month.
- 2.1 and 3.0 cards may have dates in the extended format.
- There are checks for `PREF` (1 to 100), the sex in `GENDER`, and `MEMBER` in a
  card that is not a group.

## Consequences

- Cards that were reported before are fine now, and the other way around.
- Every finding is an error. The severity `warning` stays in the API for rules
  that are only advice.
