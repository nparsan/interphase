#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
case "$MODE" in
  run|--build-only|--test|--debug|--logs|--telemetry|--verify) ;;
  *)
    echo "Usage: $0 [--build-only|--test|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
APP_NAME=Interphase
# Keep the bundle identifier so existing timer preferences and history follow the rename.
BUNDLE_ID=com.nithin.interval
APP_VERSION=$(<"$ROOT_DIR/VERSION")
if [[ ! "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "VERSION must contain a numeric major.minor.patch version." >&2
  exit 1
fi
DIST_DIR="${INTERPHASE_DIST_DIR:-$ROOT_DIR/dist}"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

CACHE_DIR="$ROOT_DIR/.build/interphase-cache"
export CLANG_MODULE_CACHE_PATH="$CACHE_DIR/modules"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
SWIFT=(/usr/bin/swift)
# Swift Build generates Bundle.module lookup code that supports Contents/Resources.
BUILD_OPTIONS=(
  --build-system swiftbuild
  --configuration "${INTERPHASE_CONFIGURATION:-debug}"
  -Xswiftc -module-cache-path -Xswiftc "$CLANG_MODULE_CACHE_PATH"
)
PACKAGE_OPTIONS=(--cache-path "$CACHE_DIR/shared" --config-path "$CACHE_DIR/config" --security-path "$CACHE_DIR/security")

# Codex can run with CLT selected even when a newer full Xcode is installed.
# Its inherited sandbox also disallows SwiftPM's nested manifest sandbox.
if ! /usr/bin/sandbox-exec -p '(version 1) (allow default)' /usr/bin/true 2>/dev/null; then
  PACKAGE_OPTIONS+=(--disable-sandbox)
  BUILD_OPTIONS+=(-Xswiftc -Xfrontend -Xswiftc -disable-sandbox)
fi

SELECTED_SDK=$(/usr/bin/xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)
if [[ -n "${INTERPHASE_XCODE_DEVELOPER_DIR:-}" || ! "$SELECTED_SDK" =~ ^[0-9]+([.][0-9]+)*$ ]] || (( ${SELECTED_SDK%%.*} < 26 )); then
  XCODE_DEVELOPER="${INTERPHASE_XCODE_DEVELOPER_DIR:-${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}}"
  export DEVELOPER_DIR="$XCODE_DEVELOPER"
  export SDKROOT="$XCODE_DEVELOPER/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  SWIFT=("$XCODE_DEVELOPER/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift")
  if [[ ! -x "${SWIFT[0]}" || ! -d "$SDKROOT" ]]; then
    echo "Interphase needs a macOS 26 or later SDK. Set INTERPHASE_XCODE_DEVELOPER_DIR to your Xcode developer directory." >&2
    exit 1
  fi
  BUILD_OPTIONS+=(--sdk "$SDKROOT")
fi

if [[ "$MODE" == --test ]]; then
  if [[ -n "${XCODE_DEVELOPER:-}" ]]; then
    TEST_DEVELOPER="$XCODE_DEVELOPER/Platforms/MacOSX.platform/Developer"
    BUILD_OPTIONS+=(
      -Xlinker -rpath -Xlinker "$TEST_DEVELOPER/Library/Frameworks"
      -Xlinker -rpath -Xlinker "$TEST_DEVELOPER/usr/lib"
    )
  fi
  exec "${SWIFT[@]}" test "${PACKAGE_OPTIONS[@]}" "${BUILD_OPTIONS[@]}" --disable-xctest
fi

"${SWIFT[@]}" build "${PACKAGE_OPTIONS[@]}" "${BUILD_OPTIONS[@]}" --product "$APP_NAME"
BUILD_DIR=$("${SWIFT[@]}" build "${PACKAGE_OPTIONS[@]}" "${BUILD_OPTIONS[@]}" --show-bin-path)
mkdir -p "$DIST_DIR"
STAGING_DIR=$(mktemp -d "$DIST_DIR/.interphase.XXXXXXXX")
trap 'rm -rf "$STAGING_DIR"' EXIT
STAGED_APP="$STAGING_DIR/$APP_NAME.app"
CONTENTS="$STAGED_APP/Contents"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BUILD_DIR/$APP_NAME" "$CONTENTS/MacOS/$APP_NAME"
cp "$ROOT_DIR/script/Interphase.icns" "$CONTENTS/Resources/Interphase.icns"
cp "$ROOT_DIR/LICENSE" "$CONTENTS/Resources/LICENSE.txt"
cp -R "$BUILD_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle" "$CONTENTS/Resources/"
cp "$ROOT_DIR/.build/checkouts/KeyboardShortcuts/license" "$CONTENTS/Resources/KeyboardShortcuts-LICENSE.txt"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>Interphase</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$APP_VERSION</string>
  <key>LSMinimumSystemVersion</key>
  <string>26.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

SIGN_IDENTITY=${INTERPHASE_SIGN_IDENTITY:-$(/usr/bin/security find-identity -v -p codesigning | /usr/bin/awk '/"Developer ID Application:/ && !found { print $2; found = 1 }')}
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY=-
fi
if ! /usr/bin/codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$STAGED_APP"; then
  if [[ -n "${INTERPHASE_SIGN_IDENTITY:-}" || "$SIGN_IDENTITY" == - ]]; then
    exit 1
  fi
  echo "Developer ID signing failed. Using ad hoc signing for this local build." >&2
  /usr/bin/codesign --force --sign - --timestamp=none "$STAGED_APP"
fi
/usr/bin/codesign --verify --deep --strict "$STAGED_APP"

app_pids() {
  /bin/ps -ax -o pid= -o comm= | /usr/bin/awk -v binary="$APP_BINARY" '
    { pid = $1; sub(/^[[:space:]]*[0-9]+[[:space:]]+/, "") }
    $0 == binary { print pid }
  '
}

if [[ "$MODE" != --build-only ]]; then
  for pid in $(app_pids); do
    kill "$pid" 2>/dev/null || true
  done
fi
if [[ -d "$APP_BUNDLE" ]]; then
  mv "$APP_BUNDLE" "$STAGING_DIR/previous.app"
fi
if ! mv "$STAGED_APP" "$APP_BUNDLE"; then
  if [[ -d "$STAGING_DIR/previous.app" ]]; then
    mv "$STAGING_DIR/previous.app" "$APP_BUNDLE"
  fi
  exit 1
fi
printf '%s\n' "$APP_BUNDLE"
if [[ "$MODE" == --build-only ]]; then
  exit 0
fi

/usr/bin/open -n "$APP_BUNDLE"
case "$MODE" in
  --debug|--verify)
    for attempt in {1..20}; do
      pid=$(app_pids | /usr/bin/head -n 1)
      if [[ -n "$pid" ]]; then
        if [[ "$MODE" == --debug ]]; then
          exec /usr/bin/lldb -p "$pid"
        fi
        echo "Interphase is running (PID $pid)."
        exit 0
      fi
      sleep 0.25
    done
    echo "Interphase did not stay running after launch." >&2
    exit 1
    ;;
  --logs)
    exec /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry)
    exec /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
esac
