#!/bin/zsh
# Runs the UI tests (extra arguments go to xcodebuild, e.g. -only-testing:JoinerUITests/GridUITests) and exports the
# screenshots to UITests/Screenshots. Needs macOS developer mode and Accessibility for JoinerUITests-Runner.
cd "$(dirname "$0")/.." || exit 2
RESULT="$PWD/UITests/.last-result.xcresult"
rm -rf "$RESULT"
# Own build folder (git-ignored), never the DerivedData shared with the user's Xcode.
xcodebuild -scheme JoinerUITests -destination 'platform=macOS' -derivedDataPath .build/agent test -resultBundlePath "$RESULT" "$@"
rc=$?
[ -d "$RESULT" ] && python3 UITests/export_screenshots.py "$RESULT"
exit $rc
