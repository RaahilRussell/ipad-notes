#!/bin/zsh
# Makes build/Notes.ipa, which SideStore or AltStore signs with your own Apple account and installs.
set -e
cd ${0:A:h}/..
mkdir -p build
out=$(mktemp -d build/ipa.XXXXXX)
mkdir -p $out/Payload
if [[ -n "${NOTES_DEVICE_APP:-}" ]]; then
  ditto "$NOTES_DEVICE_APP" "$out/Payload/Notes.app"
else
xcodebuild build -project App/Notes.xcodeproj -target Notes -configuration Release -sdk iphoneos \
  SYMROOT=$PWD/$out/products OBJROOT=$PWD/$out/objects \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEBUG_INFORMATION_FORMAT=dwarf > build/ipa.log 2>&1 \
  || { grep -E "error:" build/ipa.log; echo "The build failed. All of it is in build/ipa.log"; exit 1; }
ditto $out/products/Release-iphoneos/Notes.app $out/Payload/Notes.app
fi
app=$out/Payload/Notes.app
# SideStore gives the app its own ID, so it sits beside a copy installed by cable. Another name keeps them apart.
[[ -z "${GITHUB_RUN_NUMBER:-}" ]] || plutil -replace CFBundleVersion -string "$GITHUB_RUN_NUMBER" "$app/Info.plist"
for l in ThirdParty/*/LICENSE; do cp $l "$app/${l:h:t}-LICENSE.txt"; done
[[ -z "${NOTES_NAME:-}" ]] || plutil -replace CFBundleDisplayName -string "$NOTES_NAME" "$app/Info.plist"
[[ $(plutil -extract DTPlatformName raw "$app/Info.plist") == iphoneos ]] || exit 1
xcrun vtool -show-build "$app/Notes" | grep -Eq "platform +IOS$"
for f in writer.bin vocab.json MathEncoder.mlmodelc/coremldata.bin MathDecoder.mlmodelc/coremldata.bin; do
  [[ -s "$app/$f" ]] || { echo "Missing $f"; exit 1; }
done
# Stop here if something is missing, sooner than on the iPad.
lipo -archs $app/Notes | grep -q arm64
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion MinimumOSVersion; do
  echo "$key: $(/usr/libexec/PlistBuddy -c "Print $key" $app/Info.plist)"
done
(cd $out && zip -qry Notes.ipa Payload)
unzip -tq "$out/Notes.ipa"
mv "$out/Notes.ipa" build/Notes.ipa
rm -rf $out
ls -lh build/Notes.ipa
