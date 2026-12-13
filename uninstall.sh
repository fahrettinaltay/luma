#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Luma"
BUNDLE_ID="com.fahrettinaltay.luma"
APP_BUNDLE="$HOME/Applications/$APP_NAME.app"
PLIST_PATH="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
LOGS_DIR="$HOME/Library/Logs/$APP_NAME"
UID_NUM="$(id -u)"

echo "==> Stopping $APP_NAME..."
launchctl bootout "gui/$UID_NUM/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$APP_NAME" 2>/dev/null || true

echo "==> Removing LaunchAgent and app bundle..."
rm -f "$PLIST_PATH"
rm -rf "$APP_BUNDLE"

if [[ "${1:-}" == "--purge" ]]; then
  echo "==> Purging logs and preferences..."
  rm -rf "$LOGS_DIR"
  defaults delete "$BUNDLE_ID" 2>/dev/null || true
fi

echo "Done! $APP_NAME has been uninstalled."
