#!/bin/sh
# Usage: ./build.sh            build into build/
#        ./build.sh install    build, copy to /Applications and open
set -e
cd "$(dirname "$0")"
NAME="Brightness Control"
EXE=BrightnessControl
APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/AppIcon.icns Resources/es.lproj "$APP/Contents/Resources/"
swiftc -swift-version 5 -Osize -whole-module-optimization -target arm64-apple-macos15.0 \
    -import-objc-header Sources/Private.h Sources/*.swift \
    -framework IOKit -framework CoreDisplay -Xlinker -dead_strip \
    -o "$APP/Contents/MacOS/$EXE"
strip -x "$APP/Contents/MacOS/$EXE"
# A stable identity keeps the Accessibility permission across rebuilds; "-" is ad hoc.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
if [ "$1" = install ]; then
    pkill -x "$EXE" || true
    rm -rf "/Applications/$NAME.app"
    cp -R "$APP" /Applications/
    open "/Applications/$NAME.app"
fi
