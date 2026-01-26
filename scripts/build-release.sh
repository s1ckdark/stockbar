#!/bin/bash

# Build Release Script for Stockbar
# Usage: ./scripts/build-release.sh [version]
# Example: ./scripts/build-release.sh 1.0.0

set -e

VERSION="${1:-1.0.0}"
APP_NAME="Stockbar"
BUNDLE_ID="com.dave.stockbar"

echo "🔨 Building Stockbar v${VERSION}..."

# Clean previous build
rm -rf dist
mkdir -p dist

# Build release
echo "📦 Building release binary..."
swift build -c release

# Create app bundle
echo "📁 Creating app bundle..."
mkdir -p "dist/${APP_NAME}.app/Contents/MacOS"
mkdir -p "dist/${APP_NAME}.app/Contents/Resources"

# Copy executable
cp ".build/release/tradeManagerWidget" "dist/${APP_NAME}.app/Contents/MacOS/${APP_NAME}"

# Create Info.plist
cat > "dist/${APP_NAME}.app/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Stockbar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.finance</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2025 Dave. All rights reserved.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Create PkgInfo
echo -n "APPL????" > "dist/${APP_NAME}.app/Contents/PkgInfo"

# Create DMG
echo "💿 Creating DMG..."
hdiutil create \
    -volname "Stockbar" \
    -srcfolder "dist/${APP_NAME}.app" \
    -ov \
    -format UDZO \
    "dist/${APP_NAME}-${VERSION}.dmg"

echo ""
echo "✅ Build complete!"
echo "   App: dist/${APP_NAME}.app"
echo "   DMG: dist/${APP_NAME}-${VERSION}.dmg"
echo ""
echo "📤 To release on GitHub:"
echo "   1. git tag v${VERSION}"
echo "   2. git push origin v${VERSION}"
echo "   3. Create release and upload dist/${APP_NAME}-${VERSION}.dmg"
