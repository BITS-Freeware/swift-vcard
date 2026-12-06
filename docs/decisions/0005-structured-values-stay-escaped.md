# 0005: Structured property values keep their escapes

## Context

The content-line parser unescaped every 3.0/4.0 value before the model split
it, so an escaped separator (`N:Smith\;Jones;John;;;`) became a structural one
and the serializer, which escaped every `;` and `,`, then wrote the structural
separators of `N` and `ADR` as escaped text. Both directions corrupted
structured values, and jCard/xCard export split the already-mangled string.

## Decision

For the properties that carry several components (`N`, `ADR`, `ORG`,
`GENDER`, `GEO`, `CATEGORIES`, `NICKNAME`), `ContentLine.value` and
`Property.value` keep the raw escaped text. Splitting happens on unescaped
separators, and each component is unescaped (or escaped) on its own: in
`Name`/`Address`, and in the jCard and xCard readers and writers. The
serializer writes these values as stored. Every other value is still
unescaped on read and escaped on write.

2.1 quoted-printable decoding and encoding now depend on the
`ENCODING=QUOTED-PRINTABLE` parameter, and soft line breaks only apply to such
lines. Parameter values use RFC 6868 caret encoding and are quoted only when
needed.

## Consequences

- `Property.value` of these properties is not display text; callers use
  `structuredName`, `structuredAddress` or the new component helpers.
- `Name(value:)` and `Address(value:)` take escaped text, and return nil
  unless the unescaped separators give exactly 5 and 7 components.
- A property built by hand with an unescaped structured value must escape
  its components (`Name.value` / `Address.value` do).
