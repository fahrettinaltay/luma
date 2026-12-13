#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Luma"
BUNDLE_ID="com.fahrettinaltay.luma"
INSTALL_DIR="$HOME/Applications"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$LAUNCH_AGENTS_DIR/$BUNDLE_ID.plist"
LOGS_DIR="$HOME/Library/Logs/$APP_NAME"
UID_NUM="$(id -u)"

echo "==> Building $APP_NAME (release)..."
cd "$SCRIPT_DIR"
swift build -c release

BIN_PATH="$SCRIPT_DIR/.build/release/$APP_NAME"
BUNDLE_STAGE="$SCRIPT_DIR/build/$APP_NAME.app"
rm -rf "$BUNDLE_STAGE"
mkdir -p "$BUNDLE_STAGE/Contents/MacOS" "$BUNDLE_STAGE/Contents/Resources"
cp "$BIN_PATH" "$BUNDLE_STAGE/Contents/MacOS/$APP_NAME"
if [[ -f "$SCRIPT_DIR/assets/AppIcon.icns" ]]; then
  cp "$SCRIPT_DIR/assets/AppIcon.icns" "$BUNDLE_STAGE/Contents/Resources/AppIcon.icns"
fi

cat > "$BUNDLE_STAGE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc codesign so macOS treats the app bundle cleanly
codesign --force --deep --sign - "$BUNDLE_STAGE" >/dev/null 2>&1 || true

echo "==> Stopping existing $APP_NAME instance (if any)..."
launchctl bootout "gui/$UID_NUM/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$APP_NAME" 2>/dev/null || true

echo "==> Installing to $APP_BUNDLE..."
mkdir -p "$INSTALL_DIR" "$LOGS_DIR" "$LAUNCH_AGENTS_DIR"
rm -rf "$APP_BUNDLE"
cp -R "$BUNDLE_STAGE" "$APP_BUNDLE"

echo "==> Configuring LaunchAgent ($PLIST_PATH)..."
cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$BUNDLE_ID</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_BUNDLE/Contents/MacOS/$APP_NAME</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardOutPath</key>
    <string>$LOGS_DIR/stdout.log</string>
    <key>StandardErrorPath</key>
    <string>$LOGS_DIR/stderr.log</string>
</dict>
</plist>
EOF

echo "==> Starting $APP_NAME..."
launchctl bootstrap "gui/$UID_NUM" "$PLIST_PATH"

echo ""
echo "Done! $APP_NAME is now installed and configured to launch at login."
echo "  - App:         $APP_BUNDLE"
echo "  - LaunchAgent: $PLIST_PATH"
echo "  - Logs:        $LOGS_DIR"
