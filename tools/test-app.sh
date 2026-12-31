#!/bin/bash
# Runs the app's own tests in one simulator.
#   tools/test-app.sh inside [-only-testing:SpeedTests/LassoPatterns ...]    tests inside the app, about 5 minutes
#   tools/test-app.sh screens [-only-testing:UITests/ChecklistTests ...]     tests that tap the screens, 20 minutes or more
#   tools/test-app.sh speed [-only-testing:SpeedTests/SpeedPieces ...]        speed measurements
# LANDSCAPE=1 turns the iPad on its side for the screen tests.
# DEVICE picks another simulator. PART gives the log a name of its own. The full log is in build/.
set -o pipefail
cd "$(dirname "$0")/.."
kind=$1; shift
to="platform=iOS Simulator,name=${DEVICE:-iPad Pro 13-inch (M5)}"
case "$kind" in
  inside) scheme=Speed; set -- "$@"; [ $# = 0 ] && set -- -skip-testing:SpeedTests/SpeedTests -skip-testing:SpeedTests/SpeedPieces ;;
  speed) scheme=Speed; [ $# = 0 ] && set -- -only-testing:SpeedTests/SpeedTests -only-testing:SpeedTests/SpeedPieces ;;
  screens) scheme=Notes ;;
  *) sed -n 2,7p "$0"; exit 1 ;;
esac
[ -n "$LANDSCAPE" ] && export TEST_RUNNER_LANDSCAPE=1
extra=(); [ $scheme = Speed ] && extra=(ENABLE_TESTABILITY=YES)      # the Speed scheme builds for release
share=(-parallel-testing-enabled NO)
[ -n "$PARALLEL" ] && [ "$kind" != speed ] && share=(-parallel-testing-enabled YES -parallel-testing-worker-count "$PARALLEL")
mkdir -p build
log="build/test-$kind${PART:+-$PART}.log"
# PARALLEL=3 shares the tests out over that many simulators. Not for speed measurements.
# BUILT=1 uses the last build, so that the tests can be run in parts.
action=test; [ -n "$BUILT" ] && action=test-without-building
xcodebuild $action -project App/Notes.xcodeproj -scheme $scheme -destination "$to" -derivedDataPath "build/$scheme" \
  ${share[@]+"${share[@]}"} "$@" ${extra[@]+"${extra[@]}"} > "$log" 2>&1
result=$?
grep -E "Test Case.*(passed|failed)|error:|^SPEED|^PATTERN.*fail|BUILD FAILED" "$log" | cut -c1-400
exit $result
