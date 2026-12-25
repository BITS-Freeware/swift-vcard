# swift-vcard

A dependency-free vCard parser and serializer for Swift. It reads, writes, and
converts between vCard 4.0 (RFC 6350), 3.0 (RFC 2426), and 2.1, and converts to
and from jCard (RFC 7095) and xCard (RFC 6351). It works on macOS, iOS, and
Linux.

## Quick start

```swift
import VCard

let card = try VCard(text: vcardText)   // parse 4.0, 3.0, or 2.1
let out  = card.serialize()             // re-serialize
let json = card.serializeJCard()        // jCard (RFC 7095)
let xml  = card.serializeXCard()        // xCard (RFC 6351)
let issues = card.validate()            // RFC 6350 conformance checks
```

See `docs/API.md` for the full API guide and `docs/decisions/` for design
decisions.

## Installation

```swift
.package(url: "https://github.com/BITS-Freeware/swift-vcard.git", from: "0.2.0")
```

## Requirements

- Swift 5.10 or later
- No dependencies
- macOS, iOS, and Linux (Foundation only)

## Web Pages

- [swift-vcard on bristleconeit.com](https://bristleconeit.com/freeware/swift-vcard/): what it does, how to install it, and the release notes

## License

MIT; see [LICENSE](LICENSE).
