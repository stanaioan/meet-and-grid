#!/bin/bash
# Fails if a Debug-only hook is compiled into a Release build of the app: the login-item probe, -UITestMode, -ResetWelcome,
# the main-thread watchdog or the unit-test host branch (fakes and safety net). Builds only; never launches the app.
#
# How it avoids passing by accident:
# - Positive control: the same optimized Release build with DEBUG switched on must contain EVERY marker. A marker that cannot
#   be found there proves nothing by being absent from Release, so that fails too.
# - Swift builds string literals of 15 bytes or fewer into the instructions, where a search cannot see them. So the markers are
#   type names and longer literals, and the sources are checked as well (debug-flags.awk).
# - The binaries are unstripped and their debug map names every object file (LoginItemProbe.o, ...), so copies stripped with
#   `strip -S` are searched: what is left is code, data and symbol names, for every architecture.
set -euo pipefail
cd "$(dirname "$0")/.."

MARKERS=(
  "--probe-login-item"          # login-item probe
  "LoginItemProbe"
  "-UITestMode"                 # UI-test mode
  "UITestMode"
  "JOINER_UITEST_"
  "-ResetWelcome"               # the -ResetWelcome launch argument
  "MainThreadWatchdog"          # Debug main-thread watchdog
  "WATCHDOG main thread"
  "com.stana.Joiner.watchdog"
  "TestHost"                    # unit-test host: detection, fakes, safety net
  "TEST HOST SAFETY NET"
  "XCTestConfigurationFilePath"
  "FakeCalendarReader"          # scripted calendars
)
EXPECTED="preflight-state.json"     # always in the app: proves the search sees the app's code

DERIVED=.build/agent
CONTROL_DERIVED="$DERIVED/release-control"

# The names of the .app and its executable follow APP_DISPLAY_NAME: ask Xcode instead of repeating them here.
SETTINGS=$(xcodebuild -scheme Joiner -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" -showBuildSettings 2>/dev/null)
setting() { awk -F ' = ' -v key="$1" '{ k = $1; gsub(/ /, "", k) } k == key && !done { print $2; done = 1 }' <<<"$SETTINGS"; }
APP_FILE=$(setting FULL_PRODUCT_NAME)           # "<name>.app"
EXECUTABLE=$(setting EXECUTABLE_PATH)           # "<name>.app/Contents/MacOS/<name>"
[ -n "$APP_FILE" ] && [ -n "$EXECUTABLE" ] || { echo "Could not read the product name from the build settings."; exit 2; }
APP="$DERIVED/Build/Products/Release/$APP_FILE"
CONTROL_APP="$CONTROL_DERIVED/Build/Products/Release/$APP_FILE"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK" "$CONTROL_APP"' EXIT     # the control app has the debug hooks: do not leave it around
failures=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }

build() {   # derived-data-path [extra build settings...]
  local derived=$1; shift
  if ! xcodebuild -scheme Joiner -configuration Release -destination 'generic/platform=macOS' \
       -derivedDataPath "$derived" "$@" clean build >"$WORK/build.log" 2>&1; then
    grep -E 'error:' "$WORK/build.log" | head -20 || tail -20 "$WORK/build.log"
    echo "Build failed."; exit 2
  fi
}

stripped_copy() {   # app out-dir: one stripped copy of every Mach-O file in the app
  local app=$1 out=$2 count=0 file
  mkdir -p "$out"
  while IFS= read -r -d '' file; do
    case "$(file -b "$file")" in
      *Mach-O*)
        count=$((count + 1))
        cp "$file" "$out/$count"
        strip -S "$out/$count" 2>/dev/null || { echo "strip failed: $file"; exit 2; } ;;
    esac
  done < <(find "$app" -type f -print0)
  [ "$count" -gt 0 ] || { echo "No Mach-O file in $app"; exit 2; }
}

contains() { LC_ALL=C grep -r -q -a -F -e "$2" "$1"; }   # dir marker

echo "== Sources: debug launch arguments only inside #if DEBUG"
find Joiner -name '*.swift' -exec awk -f scripts/debug-flags.awk {} + || fail "debug launch argument outside #if DEBUG (above)"

echo "== Positive control: Release optimization with DEBUG on"
build "$CONTROL_DERIVED" SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG PRODUCT_BUNDLE_IDENTIFIER=com.stana.Joiner.releasecontrol
stripped_copy "$CONTROL_APP" "$WORK/control"
for marker in "${MARKERS[@]}"; do
  contains "$WORK/control" "$marker" || fail "'$marker' is not found even with DEBUG on, so it cannot prove anything"
done

echo "== Release"
build "$DERIVED"
stripped_copy "$APP" "$WORK/release"
echo "architectures: $(lipo -archs "$DERIVED/Build/Products/Release/$EXECUTABLE")"
contains "$WORK/release" "$EXPECTED" || fail "'$EXPECTED' not found: the search is not seeing the app's code"
for marker in "${MARKERS[@]}"; do
  if contains "$WORK/release" "$marker"; then fail "'$marker' is in the Release build"; else echo "absent: $marker"; fi
done

if [ "$failures" -gt 0 ]; then echo "Release check FAILED ($failures)."; exit 1; fi
echo "Release check passed: ${#MARKERS[@]} markers found with DEBUG on, none in Release."
