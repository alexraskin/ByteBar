#!/bin/bash
set -euo pipefail
version=${1:?expected a release version}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
work=$(mktemp -d)
app="$work/ByteBar.app"
icons="$work/AppIcon.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"

swiftc bytebar/Traffic.swift Tests/main.swift -o "$work/check"
"$work/check"
for arch in arm64 x86_64; do
  swiftc -O -default-isolation MainActor -target "$arch-apple-macosx14.0" \
    bytebar/*.swift -o "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$app/Contents/MacOS/ByteBar"

for n in 16 32 128 256 512; do
  src="bytebar/Assets.xcassets/AppIcon.appiconset/icon-$n"
  cp "$src@1x.png" "$icons/icon_${n}x$n.png"
  cp "$src@2x.png" "$icons/icon_${n}x$n@2x.png"
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"

plist="$app/Contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleIdentifier -string com.alexraskin.bytebar "$plist"
plutil -insert CFBundleExecutable -string ByteBar "$plist"
plutil -insert CFBundleName -string ByteBar "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
plutil -insert CFBundleIconFile -string AppIcon "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
plutil -insert CFBundleVersion -string "$version" "$plist"
plutil -insert LSMinimumSystemVersion -string 14.0 "$plist"
plutil -insert LSUIElement -bool true "$plist"
echo '<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>' > "$work/entitlements.plist"
codesign --force --sign - --options runtime --entitlements "$work/entitlements.plist" "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "${2:-ByteBar.zip}"
