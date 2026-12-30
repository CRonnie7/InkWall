#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/Ink.iconset
xcrun swift Tools/Icon.swift
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [ "$scale" = 2 ]; then suffix="@2x"; fi
    sips -Z "$((size*scale))" build/icon.png --out "build/Ink.iconset/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil -c icns build/Ink.iconset -o build/Ink.icns
a=build/动态壁纸.app
mkdir -p "$a/Contents/"{Resources,MacOS}
cp build/Ink.icns "$a/Contents/Resources/"
cat > "$a/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Ink</string>
<key>CFBundleIdentifier</key><string>local.kuroha.inkwall</string>
<key>CFBundleName</key><string>动态壁纸</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Ink.icns</string><key>CFBundleVersion</key><string>83</string><key>CFBundleShortVersionString</key><string>7.7.1</string>
<key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string><key>LSItemContentTypes</key><array><string>public.movie</string></array></dict></array>
<key>NSAppleEventsUsageDescription</key><string>在你主动开启外观联动时，调整 macOS 系统外观。</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
xcrun swiftc -O Sources/*.swift -o "$a/Contents/MacOS/Ink"
codesign --force -s - "$a"
codesign --verify --deep --strict "$a"
