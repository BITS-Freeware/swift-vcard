# 0006: jCard and xCard as the RFCs Have Them

## Context

The xCard of 0.1.0 was not the format of RFC 6351. It had a `<vCard>` root,
uppercase property elements, parameters as attributes, and names such as
`<FAMILY>`. No other software could read it, and the library could not read
the xCard of any other software. The jCard was closer to RFC 7095, but it
dropped groups, invented types such as `tel-pi`, gave an unknown property the
type `text`, wrote lists in parameters as one string, and left several date
forms in the basic format.

Both came from a table of value types that is not in any RFC.

## Decision

- `ValueType` has the types of RFC 6350 section 4 and nothing else, and one
  table has the default type of each property (RFC 6350, 6474, 6715, 8605, and
  9554). A property that is not in the table has the type `unknown`, as both
  RFCs ask, and its value goes through as it is written.
- `TypedProperty` is the step between a content line and both formats: a name,
  parameters with lists, a type, and values or components without escapes.
  jCard and xCard only differ in how they write that down.
- jCard and xCard are forms of vCard 4.0, so a card of another version is
  converted first.
- xCard has its own small XML reader. `XMLParser` of Foundation needs another
  module on Linux and reads document type declarations. The reader has
  namespaces and refuses document types, so entities can't grow.
- An element of another namespace is an `XML` property (RFC 6350 section
  6.1.5) and the other way around. The value is only written as markup when it
  is one whole element of another namespace.

## Consequences

- xCard files that 0.1.0 wrote can't be read any more. Reading them would keep
  a format alive that has no definition and no other reader.
- A round trip through xCard loses the order of parameters, because the schema
  has a fixed one, and a `VALUE=date` that the element name already says.
- `TZ:-0500` without a `VALUE` comes back with `VALUE=utc-offset`, as in the
  example of RFC 7095.
- RFC 9554 adds components to `N` and `ADR` and has no xCard form for them.
  They get elements with the names of the components.
