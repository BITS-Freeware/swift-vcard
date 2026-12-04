# swift-vcard

A dependency-free vCard parser and serializer for Swift. Reads vCard 4.0
(RFC 6350), 3.0 (RFC 2426) and 2.1; writes 4.0 and 3.0 (2.1 output is available
for conversion). Converts to and from
jCard (RFC 7095) and xCard (RFC 6351). Works on macOS, iOS and Linux.

## Quick start

```swift
import VCard

let card = try VCard(text: vcardText)   // parse 4.0, 3.0 or 2.1
let out  = try card.serialize()         // re-serialize (strict by default)
let json = card.serializeJCard()        // jCard (RFC 7095)
let xml  = card.serializeXCard()        // xCard (RFC 6351)
let issues = card.validate()            // RFC 6350 conformance checks
```

See `docs/API.md` for the full API guide and `docs/decisions/` for design
decisions.

## Requirements

- Swift 5.10 or later
- No dependencies
- macOS, iOS and Linux (Foundation only)

License: MIT.
