#!/bin/zsh
# Builds MacWidget.app from the Swift package.
#
#   scripts/build-app.sh            build dist/MacWidget.app
#   scripts/build-app.sh --install  also copy it to ~/Applications (replacing an older copy)
#
# The app has no Dock icon (LSUIElement) and is signed ad hoc, which is enough to
# run it on this Mac and to register it as a login item.
set -euo pipefail

ROOT=${0:A:h:h}
NAME=MacWidget
BUNDLE_ID=app.macwidget
VERSION=0.5.0
BUILD=$(date +%Y%m%d%H%M)
APP="$ROOT/dist/$NAME.app"

cd "$ROOT"
swift build -c release --product "$NAME"
BIN=$(swift build -c release --show-bin-path)/$NAME

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleDisplayName</key><string>$NAME</string>
    <key>CFBundleExecutable</key><string>$NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "Built $APP ($VERSION, build $BUILD)"

if [[ "${1:-}" == "--install" ]]; then
    DEST="$HOME/Applications/$NAME.app"
    mkdir -p "$HOME/Applications"
    # Quit a running copy first, so the new one starts clean.
    pkill -x "$NAME" 2>/dev/null || true
    rm -rf "$DEST"
    cp -R "$APP" "$DEST"
    echo "Installed $DEST"
fi
