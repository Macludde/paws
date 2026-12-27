#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc Shared/{AllowanceDay,Pet,Pasture}.swift Tests/main.swift -o "$work/core"
"$work/core"
swiftc App/QuietPassPIN.swift Tests/PIN.swift -o "$work/pin"
"$work/pin"
swiftc App/UsageAnalytics.swift Tests/UsageAnalyticsTests.swift -o "$work/analytics"
"$work/analytics"
