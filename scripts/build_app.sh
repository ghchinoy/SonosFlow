#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$DIR"

BUILD_CONFIG="debug"
if [ "$1" == "--release" ] || [ "$1" == "-c release" ]; then
    BUILD_CONFIG="release"
fi

mkdir -p "$DIR/.cache/clang" "$DIR/.cache/tmp"
SWIFT_BUILD_FLAGS="--disable-sandbox -Xbuild-tools-swiftc -module-cache-path -Xbuild-tools-swiftc $DIR/.cache/clang -Xswiftc -module-cache-path -Xswiftc $DIR/.cache/clang"

APP_VERSION="1.0.0"
if [ -f "$DIR/VERSION" ]; then
    APP_VERSION="$(tr -d '[:space:]' < "$DIR/VERSION")"
fi
if [ -z "$APP_VERSION" ]; then
    echo "❌ VERSION file is empty." >&2
    exit 1
fi
APP_BUILD="$(git -C "$DIR" rev-list --count HEAD 2>/dev/null || echo "1")"

if [ "$BUILD_CONFIG" == "release" ]; then
    echo "🔨 Building SonosFlow v${APP_VERSION} (build ${APP_BUILD}, release)..."
    swift build $SWIFT_BUILD_FLAGS -c release --product SonosFlow
    BIN_DIR="$DIR/.build/release"
else
    echo "⚡️ Building SonosFlow v${APP_VERSION} (build ${APP_BUILD}, debug)..."
    swift build $SWIFT_BUILD_FLAGS --product SonosFlow
    BIN_DIR="$DIR/.build/debug"
fi

APP_NAME="SonosFlow.app"
APP_DIR="$DIR/$APP_NAME"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

cp "$BIN_DIR/SonosFlow" "$MACOS_DIR/SonosFlow"
chmod +x "$MACOS_DIR/SonosFlow"

if [ -f "$DIR/Resources/AppIcon.icns" ]; then
    cp "$DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

cat <<EOF > "$APP_DIR/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>SonosFlow</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.sonosflow.app</string>
    <key>CFBundleName</key>
    <string>SonosFlow</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_BUILD}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>SonosFlow discovers and controls Sonos speakers on your local network.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_sonos._tcp</string>
    </array>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <false/>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

# Resolve a stable code-signing identity so macOS Local Network privacy grants
# persist across rebuilds (ad-hoc signatures change CDHash on every build).
resolve_codesign_identity() {
    if [ -n "${CODESIGN_IDENTITY:-}" ]; then
        echo "$CODESIGN_IDENTITY"
        return 0
    fi

    local identities
    identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"

    local pattern hash
    for pattern in "Apple Development:" "Developer ID Application:" "SonosFlow Local Dev"; do
        hash="$(printf '%s\n' "$identities" | grep -F "$pattern" | head -n 1 | awk '{print $2}')"
        if [ -n "$hash" ]; then
            echo "$hash"
            return 0
        fi
    done

    echo "-"
}

SIGN_ID="$(resolve_codesign_identity)"
if [ "$SIGN_ID" = "-" ]; then
    echo "⚠️  No Apple Development / Developer ID / 'SonosFlow Local Dev' signing identity found; using ad-hoc signature (-)."
    echo "   Note: macOS 15+ may reset Local Network permission after ad-hoc rebuilds."
    echo "   Tip: Install an Apple Development cert via Xcode or set CODESIGN_IDENTITY."
else
    echo "🔐 Signing $APP_NAME with identity: $SIGN_ID"
fi

codesign --force --deep --sign "$SIGN_ID" "$APP_DIR"

touch "$APP_DIR"
echo "✅ Ready: $APP_NAME"
