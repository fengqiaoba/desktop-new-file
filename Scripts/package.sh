#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_NAME="桌面右键新建文件工具.app"
DIST_DIR="$PROJECT_DIR/dist"
PLIST="$PROJECT_DIR/Configuration/App-Info.plist"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
ZIP_PATH="$DIST_DIR/desktop-new-file-v${VERSION}-macos.zip"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/desktop-new-file-pkg.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT

"$PROJECT_DIR/Scripts/build.sh" --output "$STAGE_DIR" >/dev/null
codesign --verify --deep --strict "$STAGE_DIR/$APP_NAME"

mkdir -p "$DIST_DIR"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$STAGE_DIR/$APP_NAME" "$ZIP_PATH"

echo "$ZIP_PATH"
