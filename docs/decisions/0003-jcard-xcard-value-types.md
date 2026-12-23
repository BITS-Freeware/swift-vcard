# 0003: jCard and xCard value-type system

Superseded by [0006](0006-jcard-and-xcard-as-the-rfcs-have-them.md).

## Context

M4 requires jCard (RFC 7095) and xCard (RFC 6351) support in both
directions, preserving value types and parameters. The existing model
stores every property value as a plain string (the content-line layer has
already unescaped it), with the value type carried by a `VALUE` parameter
when present. jCard and xCard, however, represent values with native JSON
or XML structure: `N` is an array of five strings, `TEL` with a `TYPE`
label is an object, `BDAY` is an ISO 8601 date string, `PHOTO` is base64,
and so on.

We need a way to convert between the model's string values and the
structured jCard/xCard representations, in both directions, without
changing the existing text-based model.

## Decision

Introduce a `ValueType` enum (one case per RFC 6350 value type, plus
`unknown`) and a `ValueRepresentation` enum (one case per *shape* a value
can take: `text`, `structuredName`, `structuredAddress`, `telPi`,
`base64`, `date`, `dateTime`, `dateTimeStamp`, `time`, `boolean`,
`integer`, `float`, `uri`, `vCalAddress`, `carD`).

- `ValueType` is determined from the `VALUE` parameter when present, or
  from a property-name default map otherwise.
- `ValueRepresentation` is derived from `ValueType` (plus, for `tel-pi`,
  whether a `TYPE` label is present).
- jCard and xCard serialization convert the model's string value to the
  native representation using the `ValueRepresentation`.
- jCard and xCard parsing convert the native representation back to the
  model's string form, so the model is unchanged and text round-trips
  work.

The conversion is lossless for the property names and value types that
appear in the RFC 7095 and RFC 6351 examples. Unknown `X-` properties and
unrecognized value types fall back to `text` (a plain string), which is
the safe default.

### jCard specifics (RFC 7095)

- The jCard type identifier is the RFC 6350 value type (the `VALUE`
  parameter if present, else the property-name default), lowercased.
  `N` and `ADR` use `"text"` (their RFC 6350 default), not
  `"structured-text"`; the structured nature is conveyed by the array.
- `TZ` is special-cased to `"utc-offset"` (matching the RFC 7095
  Appendix B example, which shows `["tz", {}, "utc-offset", "-05:00"]`
  for `TZ:-0500`).
- Values are converted from vCard basic format to ISO 8601 extended
  format: `--0203` → `--02-03`, `20090808T1430-0500` →
  `2009-08-08T14:30:00-05:00`, `-0500` → `-05:00`.
- `N` and `ADR` are represented as arrays of strings; a component that
  itself has multiple values (comma-separated) is a nested array.
- The `TYPE` parameter is mapped to the `"type"` key (a string for a
  single label, an array for multiple). The `VALUE` parameter is not
  included (it is the type identifier). Other parameters are lowercased
  keys.
- Parsing reverses all of the above, so the model is unchanged.

### xCard specifics (RFC 6351)

- The xCard type is the `value-type` attribute, using the same value
  type as jCard (the `VALUE` parameter if present, else the default).
- `N` and `ADR` use `value-type="text"` with the value as a
  semicolon-separated string (xCard does not use arrays; the structured
  nature is in the value type and the property name).
- The `TYPE` parameter is the `type` attribute. Other parameters are
  `<param name="...">value</param>` child elements.
- Values are converted from vCard basic format to ISO 8601 extended
  format, as in jCard.
- Parsing reverses all of the above, so the model is unchanged.

## Consequences

- The model is unchanged: `Property.value` is still a string.
- jCard and xCard are lossless for the RFC examples: parse → model →
  serialize → same representation.
- Adding a new value type is a one-case addition to `ValueType` and a
  one-case addition to `ValueRepresentation` (if the shape is new).
- The property-name default map is a finite table; properties not in the
  table default to `text`.
