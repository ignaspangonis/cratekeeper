#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
configuration="${1:-release}"
version="${VERSION:-0.1.0}"

swift build -c "$configuration"
bin="$(swift build -c "$configuration" --show-bin-path)"

app="build/Cratekeeper.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$bin/Cratekeeper" "$app/Contents/MacOS/Cratekeeper"
cp -R "$bin/SQLCipher.framework" "$app/Contents/Frameworks/"
cp assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$app/Contents/MacOS/Cratekeeper" 2>/dev/null || true

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Cratekeeper</string>
    <key>CFBundleDisplayName</key><string>Cratekeeper</string>
    <key>CFBundleIdentifier</key><string>io.github.cratekeeper</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleExecutable</key><string>Cratekeeper</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$app"
echo "$app"
