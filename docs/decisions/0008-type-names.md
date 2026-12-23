# 0008: Types With Common Names Start With VCard

## Context

0.1 has public types named `Property`, `Parameter`, `Name`, `Address`, `Validator`, `ValidationIssue`, and `ValueType`. An app that handles contacts is likely to have a `Name` and an `Address` itself, and swift-icalendar had a `Property` and a `ValidationIssue` too. Each use then needs the module's name, but `VCard.Name` doesn't work either: this module has a type `VCard`, and the compiler looks inside that type.

## Decision

These types start with `VCard`, as `VCardVersion` and `VCardError` already do. The old names stay as deprecated aliases until 1.0.

## Consequences

Code for 0.1 compiles with a warning that names the replacement.
