#!/bin/zsh
# Compile Étagère (Mac Apple Silicon et Intel), l'installe dans ~/Applications et la lance.
#   ./build.sh          compile, installe et lance
#   ./build.sh --zip    compile seulement et crée dist/Etagere.zip (à partager)
set -e
cd "$(dirname "$0")"
APP="build/Etagere.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.etagere</string>
  <key>CFBundleName</key><string>Étagère</string>
  <key>CFBundleDisplayName</key><string>Étagère</string>
  <key>CFBundleExecutable</key><string>Etagere</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
swiftc -O -swift-version 5 -target arm64-apple-macos13 main.swift -o build/Etagere-arm64
swiftc -O -swift-version 5 -target x86_64-apple-macos13 main.swift -o build/Etagere-x86_64
lipo -create build/Etagere-arm64 build/Etagere-x86_64 -output "$APP/Contents/MacOS/Etagere"
rm build/Etagere-arm64 build/Etagere-x86_64
codesign --force --deep -s - "$APP"

if [[ "$1" == "--zip" ]]; then
  mkdir -p dist
  rm -f dist/Etagere.zip
  ditto -c -k --keepParent "$APP" dist/Etagere.zip
  echo "Créé : dist/Etagere.zip"
  exit 0
fi

mkdir -p ~/Applications
pkill -x Etagere 2>/dev/null || true
rm -rf ~/Applications/Etagere.app
cp -R "$APP" ~/Applications/
open ~/Applications/Etagere.app
echo "Étagère installée dans ~/Applications et lancée."
