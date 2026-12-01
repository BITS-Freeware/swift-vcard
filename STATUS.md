# Status

- **Current milestone:** M1 (done, pending CI confirm)
- **Last done:** M1 content-line layer: parser (unfold, params, groups, escape, 2.1 QP/charset), serializer (fold at 75 octets, escape, QP), 24 tests. M0 CI green.
- **Next step:** confirm M1 CI green, then start M2 (4.0 model).
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 skeleton: Package.swift, VCard placeholder type, skeleton test, scripts/check.sh, CI workflow. CI green.
- 2026-11-30: M1 content-line layer (ContentLineParser/Serializer, VCardVersion, decision 0001). 24 tests pass.
