#!/bin/bash
# One folder for every version of the app: pick it, install an update, delete the app and install it again. Simulator only.
# Set PART as for test-app.sh. Build first: this uses BUILT=1.
cd "$(dirname "$0")/.."
U=$(xcrun simctl list devices | grep "iPad Pro 13-inch (M5) (" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot $U 2>/dev/null; xcrun simctl bootstatus $U >/dev/null
APP=$(ls -d build/Notes/Build/Products/*simulator/Notes.app | head -1)
step() { BUILT=1 PART=one$1 tools/test-app.sh screens -only-testing:UITests/FolderTests/$2 >/dev/null 2>&1; grep -E "Test Case.*(passed|failed)|error:" build/test-screens-one$1.log | cut -c1-280; }
xcrun simctl uninstall $U private.notes.ipad
step 1 testStep1_WriteANoteAndPickAFolder
xcrun simctl install $U $APP && echo "installed an update over it"
step 2 testStep2_AnUpdateFindsItByItself
xcrun simctl uninstall $U private.notes.ipad && echo "deleted the app"
step 3 testStep3_AfterDeletingTheAppTheSameFolderBringsEverythingBack
