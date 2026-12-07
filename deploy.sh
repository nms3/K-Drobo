#!/bin/zsh
# Builds dist/K-Drobo.app (universal: Apple silicon and Intel).
#
#   ./deploy.sh             build, ad hoc sign, install to /Applications, (re)launch
#   ./deploy.sh --nolaunch  build, ad hoc sign, install only
#   ./deploy.sh --shots     draw the panel off screen into snapshots/ (pictures for the manual)
#   ./deploy.sh --release   build, sign with the Developer ID (hardened runtime, timestamp), then
#                           hand off to the K-Sweet disk-image kit (~/Claude/K-Sweet/dmg-kit), which
#                           notarizes and staples the app and builds dist/K-Drobo-<version>.dmg
#
# The version lives in two places that must agree: VERSION below and dmg.json.
set -euo pipefail
cd "${0:A:h}"

VERSION="1.0.1"
BUILD="3"
BUNDLE_ID="com.nms3.kdrobo"
APP="dist/K-Drobo.app"
MODE="${1:-}"
case "$MODE" in
    ""|--nolaunch|--shots|--release) ;;
    *) echo "unknown option $MODE" >&2; exit 1 ;;
esac

[[ -f Assets/AppIcon.icns ]] || python3 scripts/make-icon.py

swift build -c release --arch arm64 --arch x86_64
BINDIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

if [[ "$MODE" == "--shots" ]]; then
    TMP="$(mktemp -d)"
    "$BINDIR/KDrobo" --selftest-render Fixtures/drobo5n2-healthy.xml "$TMP" >/dev/null
    mkdir -p snapshots
    cp "$TMP"/panel-*.png snapshots/
    rm -rf "$TMP"
    ls snapshots
    exit 0
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINDIR/KDrobo" "$APP/Contents/MacOS/KDrobo"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>        <string>KDrobo</string>
    <key>CFBundleIdentifier</key>        <string>${BUNDLE_ID}</string>
    <key>CFBundleName</key>              <string>K-Drobo</string>
    <key>CFBundleDisplayName</key>       <string>K-Drobo</string>
    <key>CFBundlePackageType</key>       <string>APPL</string>
    <key>CFBundleIconFile</key>          <string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key>           <string>${BUILD}</string>
    <key>LSMinimumSystemVersion</key>    <string>14.0</string>
    <key>LSUIElement</key>               <true/>
    <key>NSHighResolutionCapable</key>   <true/>
    <key>NSHumanReadableCopyright</key>  <string>© 2026 NMS3 · MIT License · k-sweet.shop</string>
    <key>LSApplicationCategoryType</key> <string>public.app-category.utilities</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>K-Drobo reads your Drobo's status report over the local network.</string>
    <key>NSBonjourServices</key>
    <array><string>_smb._tcp</string></array>
</dict>
</plist>
PLIST

# The manual and AI guide go inside the app when the K-Sweet kit is on this Mac.
DMG_KIT="${KSWEET_DMG_KIT:-$HOME/Claude/K-Sweet/dmg-kit}"
if [[ -f dmg.json && -f "$DMG_KIT/make-dmg.py" ]]; then
    python3 "$DMG_KIT/make-dmg.py" docs dmg.json --out "$APP/Contents/Resources/Docs" >/dev/null
elif [[ "$MODE" == "--release" ]]; then
    echo "The K-Sweet disk-image kit (or dmg.json) is missing" >&2; exit 1
fi

if [[ "$MODE" == "--release" ]]; then
    SIGN_ID="${KDROBO_SIGN_ID:-}"
    if [[ -z "$SIGN_ID" ]]; then
        SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
    fi
    [[ -n "$SIGN_ID" ]] || { echo "A release needs a Developer ID Application certificate." >&2; exit 1; }
    grep -q "\"version\": \"$VERSION\"" dmg.json || { echo "dmg.json does not say version $VERSION." >&2; exit 1; }
    "$BINDIR/KDrobo" --selftest-scenarios Fixtures/drobo5n2-healthy.xml >/dev/null || { echo "The self-tests failed." >&2; exit 1; }
    codesign --force --options runtime --timestamp --identifier "$BUNDLE_ID" --sign "$SIGN_ID" "$APP"
    codesign --verify --deep --strict "$APP"
    echo "Built $APP $VERSION build $BUILD (signed for release: $SIGN_ID)"
    KSWEET_SIGN_ID="$SIGN_ID" python3 "$DMG_KIT/make-dmg.py" build dmg.json --notarize
    exit 0
fi

codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
echo "Built $APP $VERSION build $BUILD (ad hoc)"

pkill -x KDrobo 2>/dev/null && sleep 1 || true
rm -rf "/Applications/K-Drobo.app"
cp -R "$APP" /Applications/
xattr -cr "/Applications/K-Drobo.app" 2>/dev/null || true
echo "Installed /Applications/K-Drobo.app"

if [[ "$MODE" != "--nolaunch" ]]; then
    open "/Applications/K-Drobo.app"
fi
