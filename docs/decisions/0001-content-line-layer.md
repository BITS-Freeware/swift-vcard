# 0001 — Content-line layer

## Context

M1 needs to handle folding/unfolding, parameters, groups, escaping and 2.1
quoted-printable before the 4.0 model (M2) can be built. The 4.0 model must
work for all three versions, so the version-specific text mechanics need a
home that the model can sit on top of.

## Decision

Introduce a `ContentLine` layer between raw text and the model:

- `ContentLineParser` unfolds lines, splits group/name/parameters, and
  unescapes or QP-decodes the value, producing `ContentLine` values.
- `ContentLineSerializer` does the reverse and folds lines at 75 octets.
- `ContentLine.value` is always the *unescaped* value, so the model never
  deals with backslash escapes or QP.
- Version differences (quoted parameter values, QP vs backslash escaping,
  soft breaks) are all confined to this layer, driven by `VCardVersion`.

Folding splits on octet boundaries at character boundaries so multi-byte
characters are never broken. The fold marker (one leading space on a
continuation line) is consumed on unfold, per the RFCs.

## Consequences

- The 4.0 model (M2) works on clean values and can be version-agnostic.
- Round-trips are exact: parse then serialize reproduces the same
  `ContentLine` values, which the M1 tests verify for 2.1, 3.0 and 4.0.
- A 2.1 value is decoded with its `CHARSET` parameter (US-ASCII when absent)
  and re-encoded the same way, so non-ASCII 2.1 data survives a round-trip.
