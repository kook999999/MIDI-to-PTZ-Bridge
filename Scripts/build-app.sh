#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
swift build -c release --triple arm64-apple-macosx13.0 --scratch-path "$ROOT/.build/arm64"
swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path "$ROOT/.build/x86_64"
APP="$ROOT/outputs/MIDI to PTZ Bridge.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/Assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
xcrun lipo -create \
  "$ROOT/.build/arm64/out/Products/Release/MIDIToPTZBridge" \
  "$ROOT/.build/x86_64/out/Products/Release/MIDIToPTZBridge" \
  -output "$APP/Contents/MacOS/MIDIToPTZBridge"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>MIDI to PTZ Bridge</string>
<key>CFBundleDisplayName</key><string>MIDI to PTZ Bridge</string>
<key>CFBundleIdentifier</key><string>com.codex.miditoptzbridge</string>
<key>CFBundleExecutable</key><string>MIDIToPTZBridge</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleVersion</key><string>1.1.1</string>
<key>CFBundleShortVersionString</key><string>1.1.1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSLocalNetworkUsageDescription</key><string>Recall presets and control tracking on your PTZ cameras.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
/usr/bin/codesign --force --deep --sign - "$APP"
echo "Built: $APP"
