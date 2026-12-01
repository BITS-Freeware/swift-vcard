#!/bin/sh
# Runs exactly what CI runs. Must pass before every push.
set -eu

# Keep every source file under about 400 lines (AGENTS.md).
longest=$(find Sources Tests -name '*.swift' -exec wc -l {} + | grep -v total | sort -rn | head -1 | awk '{print $1}')
if [ "$longest" -gt 400 ]; then
    echo "check: a Swift source file exceeds 400 lines (longest: $longest)" >&2
    exit 1
fi

swift build
swift test
