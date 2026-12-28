#!/bin/zsh
# Makes build/Notes.ipa, which SideStore or AltStore signs with your own Apple account and installs.
set -e
cd ${0:A:h}/..
out=build/ipa
rm -rf $out build/Notes.ipa
mkdir -p $out/Payload
xcodebuild build -project App/Notes.xcodeproj -target Notes -configuration Release -sdk iphoneos \
  SYMROOT=$PWD/$out/products OBJROOT=$PWD/$out/objects \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEBUG_INFORMATION_FORMAT=dwarf > build/ipa.log 2>&1 \
  || { grep -E "error:" build/ipa.log; echo "The build failed. All of it is in build/ipa.log"; exit 1; }
ditto $out/products/Release-iphoneos/Notes.app $out/Payload/Notes.app
app=$out/Payload/Notes.app
# Stop here if something is missing, sooner than on the iPad.
lipo -archs $app/Notes | grep -q arm64
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion MinimumOSVersion; do
  echo "$key: $(/usr/libexec/PlistBuddy -c "Print $key" $app/Info.plist)"
done
(cd $out && zip -qry ../Notes.ipa Payload)
unzip -tq build/Notes.ipa
rm -rf $out
ls -lh build/Notes.ipa
