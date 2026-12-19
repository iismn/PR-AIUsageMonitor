#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p build
xcrun swiftc -O -swift-version 5 -parse-as-library Sources/{Usage,Quota,Antigravity,Claude,Currency,Recent}.swift Tests/{AGTest,UsageTests}.swift -o build/usage-test
build/usage-test "$@"
