#!/bin/zsh
# Builds K-Drobo.app, ad-hoc signs it, and installs it to /Applications.
#   ./deploy.sh            build, sign, install, relaunch
#   ./deploy.sh --nolaunch build, sign, install only
set -e
cd "$(dirname "$0")"

VERSION="1.0"
BUILD="1"
APP="K-Drobo.app"

[ -f Assets/AppIcon.icns ] || python3 scripts/make-icon.py

swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/KDrobo "$APP/Contents/MacOS/KDrobo"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>KDrobo</string>
    <key>CFBundleIdentifier</key><string>com.nms3.kdrobo</string>
    <key>CFBundleName</key><string>K-Drobo</string>
    <key>CFBundleDisplayName</key><string>K-Drobo</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>K-Drobo reads your Drobo's status report over the local network.</string>
    <key>NSBonjourServices</key>
    <array><string>_smb._tcp</string></array>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"

pkill -x KDrobo 2>/dev/null && sleep 1 || true
rm -rf "/Applications/$APP"
cp -R "$APP" /Applications/
xattr -cr "/Applications/$APP" 2>/dev/null || true
echo "Installed /Applications/$APP"

if [[ "$1" != "--nolaunch" ]]; then
    open "/Applications/$APP"
fi
