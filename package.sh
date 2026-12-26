#!/bin/bash
#
# Builds the universal plugin (Apple silicon + Intel) and packs it for colleagues:
#   dist/StudyNotes-IsiX-<version>.zip   (TARGET=horos: dist/StudyNotes-Horos-<version>.zip)
#
set -euo pipefail
cd "$(dirname "$0")"

TARGET="${TARGET:-isix}"
if [ "$TARGET" = "horos" ]; then BUILD=build-horos; HOSTNAME=Horos; DIST_FILES=Distribution/Horos
else BUILD=build; HOSTNAME=IsiX; DIST_FILES=Distribution/IsiX; fi
TARGET="$TARGET" ./build.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" $BUILD/StudyNotes.osirixplugin/Contents/Info.plist)
NAME="StudyNotes-$HOSTNAME-$VERSION"
STAGE="dist/$NAME"

rm -rf "$STAGE" "dist/$NAME.zip"
mkdir -p "$STAGE"
cp -R $BUILD/StudyNotes.osirixplugin "$STAGE/"
cp "$DIST_FILES/Install StudyNotes.command" "$STAGE/"
chmod +x "$STAGE/Install StudyNotes.command"
sed "s/@VERSION@/$VERSION/g" Distribution/README.txt > "$STAGE/README.txt"
cp LICENSE "$STAGE/LICENSE.txt"

codesign --verify --deep "$STAGE/StudyNotes.osirixplugin"
echo "==> Architectures: $(lipo -archs "$STAGE/StudyNotes.osirixplugin/Contents/MacOS/StudyNotes")"
(cd dist && ditto -c -k --sequesterRsrc --keepParent "$NAME" "$NAME.zip")
echo "==> Package: $(pwd)/dist/$NAME.zip"
