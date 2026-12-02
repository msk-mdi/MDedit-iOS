#!/bin/bash
# Builds the app for the simulator, unsigned, and prints the compiler's
# errors. With XcodeGen installed it regenerates MdEdit.xcodeproj from
# project.yml first.
# Usage: Scripts/build.sh [debug|release]
# The app lands in build/Build/Products/<Config>-iphonesimulator/MdEdit.app.
set -uo pipefail

CONFIG=Debug
case "${1:-debug}" in
	debug) CONFIG=Debug ;;
	release) CONFIG=Release ;;
	*) echo "usage: $0 [debug|release]" >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
if command -v xcodegen >/dev/null; then xcodegen --quiet; fi
mkdir -p build
xcodebuild -project MdEdit.xcodeproj -scheme MdEdit -configuration "$CONFIG" \
	-destination 'generic/platform=iOS Simulator' -derivedDataPath build \
	build CODE_SIGNING_ALLOWED=NO > build/build.log 2>&1
status=$?
grep -E '^[^ ].*error:' build/build.log | sed -E "s#^$ROOT/##" | sort -u
if [ "$status" -eq 0 ]; then echo "build: $CONFIG build succeeded"; else echo "build: failed, see build/build.log" >&2; fi
exit "$status"
