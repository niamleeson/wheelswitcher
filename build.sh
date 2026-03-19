#!/bin/bash
set -e

APP_NAME="WheelSwitcher"
BUILD_DIR=".build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "Building $APP_NAME..."

# Build with SPM
swift build -c release 2>&1

# Create .app bundle
echo "Creating app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Copy binary
cp "$BUILD_DIR/release/$APP_NAME" "$MACOS_DIR/$APP_NAME"

# Copy Info.plist
cp Resources/Info.plist "$CONTENTS/Info.plist"

# Copy app icon if it exists
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

# Code-sign so Accessibility permission persists across rebuilds
codesign --force --sign - --identifier "com.wheelswitch.app" "$APP_BUNDLE"

# Install to /Applications so the path is stable
INSTALL_DIR="/Applications/${APP_NAME}.app"
echo "Installing to $INSTALL_DIR..."
rm -rf "$INSTALL_DIR"
cp -r "$APP_BUNDLE" "$INSTALL_DIR"

echo ""
echo "Build complete and installed to: $INSTALL_DIR"
echo ""
echo "To run:"
echo "  open /Applications/$APP_NAME.app"
echo ""
echo "IMPORTANT: Grant Accessibility permission once in"
echo "  System Settings > Privacy & Security > Accessibility"
