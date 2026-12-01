# 0002 — 4.0 model shape

## Context

M2 needs a model for every RFC 6350 property: value type, cardinality,
PREF/ALTID, structured N and ADR, and unknown X- properties kept. The
content-line layer (decision 0001) already delivers clean, unescaped values,
so the model can sit on top of it and stay version-agnostic.

## Decision

- `Property` holds `name`, `parameters` and a raw `value` string. The value
  type is carried by the `VALUE` parameter (4.0 style), not by a Swift enum,
  so unknown and X- properties are represented exactly as written.
- `VCard` holds a `version` and an ordered `properties` list. `BEGIN`/`END`
  are not stored; the serializer always emits them. `VERSION` is stored as a
  property and also exposed as `VCard.version`.
- Structured values get small value types: `Name` (N) and `Address` (ADR),
  each with `init?(value:)` from the semicolon-split value and a `value`
  property back. A property's `structuredName`/`structuredAddress` accessors
  return `nil` when the value is not well-formed.
- Round-trip is defined as: parse then serialize reproduces the same
  property sequence (names, parameters, values, order). The serializer
  guarantees `VERSION` is present immediately after `BEGIN`.

## Consequences

- Keeping the value as a string (with the `VALUE` parameter as the type
  marker) makes the model lossless for X- properties and for any value type
  without an exhaustive enum, at the cost of not type-checking values at the
  model level. Validation is a later milestone (M5).
- `Name`/`Address` are optional accessors (`structuredName`/`structuredAddress`),
  so a malformed structured value does not fail parsing; it just yields `nil`
  from the accessor.
- The model is version-agnostic: 3.0 and 2.1 (M3) map onto the same
  `Property`/`VCard` types.
