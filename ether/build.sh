#!/usr/bin/env bash
# Builds ether/Ether.app. Needs only the Xcode command line tools (xcode-select --install).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
app="$here/Ether.app/Contents"

mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 "$here"/Sources/*.swift -o "$app/MacOS/Ether"
cp -f "$here"/Resources/* "$app/Resources/"

cat > "$app/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Ether</string>
  <key>CFBundleExecutable</key><string>Ether</string>
  <key>CFBundleIdentifier</key><string>local.ether.sounds</string>
  <key>CFBundleIconFile</key><string>Ether</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.3.0</string>
  <key>CFBundleVersion</key><string>8</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDocumentsFolderUsageDescription</key><string>The models and the engine that makes the sounds are in the stable-audio-3 folder.</string>
  <key>NSDesktopFolderUsageDescription</key><string>To start from the sounds you choose there, or to save new ones if you want them there.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>To start from the sounds you choose there, or to save new ones if you want them there.</string>
  <key>NSRemovableVolumesUsageDescription</key><string>To start from the sounds you choose there, or to save new ones if you want them there.</string>
  <key>NSNetworkVolumesUsageDescription</key><string>To start from the sounds you choose there, or to save new ones if you want them there.</string>
  <key>SA3Root</key><string>$root</string>
</dict></plist>
EOF

codesign --force --sign - "$here/Ether.app"
touch "$here/Ether.app"  # Finder and the Dock look at the icon again
echo "Built $here/Ether.app"
