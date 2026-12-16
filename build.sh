#!/bin/bash
# Builds "Focus Clock.app" into ~/Applications and launches the desktop widget.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Swift compiler not found. Install Apple's Command Line Tools with:  xcode-select --install"
  exit 1
fi

APP="$HOME/Applications/Focus Clock.app"
LOGIN="$HOME/Library/LaunchAgents/com.focusorb.widget.plist"
mkdir -p build "$HOME/Applications"
swiftc -O -o build/FocusOrb FocusOrbWidget.swift -framework Cocoa -framework WebKit -framework UserNotifications

pkill -x FocusOrb 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/FocusOrb "$APP/Contents/MacOS/FocusOrb"
cp widget.html "$APP/Contents/Resources/widget.html"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # drawn by make-icon.swift
codesign --force --deep -s - "$APP"
if [ -f "$LOGIN" ]; then plutil -replace ProgramArguments -json "[\"/usr/bin/open\",\"-g\",\"-a\",\"$APP\",\"--args\",\"--background\"]" "$LOGIN"; fi
open "$APP"
echo "Focus Clock installed at $APP and launched."
