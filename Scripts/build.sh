#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_NAME="桌面右键新建文件工具.app"
EXT_NAME="桌面右键新建文件工具.appex"
BUILD_DIR="$PROJECT_DIR/build"
OUTPUT_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output)
      if [[ $# -lt 2 ]]; then
        echo "错误: --output 需要指定输出目录" >&2
        exit 1
      fi
      OUTPUT_DIR="$2"
      shift 2
      ;;
    -h|--help)
      echo "用法: $0 [--output <目录>]"
      echo "默认构建产物位于: $BUILD_DIR/$APP_NAME"
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      echo "用法: $0 [--output <目录>]" >&2
      exit 1
      ;;
  esac
done

# 在系统临时目录中组装与签名，避免 ~/Documents 开启 iCloud 同步时 FileProvider 自动写入扩展属性导致 codesign 失败
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/desktop-new-file-build.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT

APP_DIR="$STAGE_DIR/$APP_NAME"
EXT_DIR="$APP_DIR/Contents/PlugIns/$EXT_NAME"

mkdir -p \
  "$APP_DIR/Contents/MacOS" \
  "$APP_DIR/Contents/Resources" \
  "$EXT_DIR/Contents/MacOS" \
  "$EXT_DIR/Contents/Resources"

cp "$PROJECT_DIR/Configuration/App-Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$PROJECT_DIR/Configuration/Extension-Info.plist" "$EXT_DIR/Contents/Info.plist"
cp "$PROJECT_DIR/Resources/FileTypes.json" "$APP_DIR/Contents/Resources/FileTypes.json"
cp "$PROJECT_DIR/Resources/FileTypes.json" "$EXT_DIR/Contents/Resources/FileTypes.json"

for asset in AppIcon.icns AppLogo.png MenuIcon.png; do
  if [[ -f "$PROJECT_DIR/Resources/$asset" ]]; then
    cp "$PROJECT_DIR/Resources/$asset" "$APP_DIR/Contents/Resources/$asset"
  fi
done
for asset in AppIcon.icns MenuIcon.png; do
  if [[ -f "$PROJECT_DIR/Resources/$asset" ]]; then
    cp "$PROJECT_DIR/Resources/$asset" "$EXT_DIR/Contents/Resources/$asset"
  fi
done

xcrun swiftc \
  -O -whole-module-optimization -parse-as-library \
  -module-name DesktopNewFile \
  -framework AppKit -framework CoreGraphics -framework FinderSync -framework UniformTypeIdentifiers \
  "$PROJECT_DIR/Sources/Shared/Models.swift" \
  "$PROJECT_DIR/Sources/NewFileApp/FileCreator.swift" \
  "$PROJECT_DIR/Sources/NewFileApp/main.swift" \
  -o "$APP_DIR/Contents/MacOS/DesktopNewFile"

xcrun clang \
  -O2 -fobjc-arc -fapplication-extension \
  -framework AppKit -framework FinderSync -framework UniformTypeIdentifiers \
  "$PROJECT_DIR/Sources/FinderExtension/FinderSync.m" \
  -o "$EXT_DIR/Contents/MacOS/DesktopNewFileFinder"

xattr -cr "$APP_DIR"
codesign --force --sign - --entitlements "$PROJECT_DIR/Configuration/Extension.entitlements" "$EXT_DIR"
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
ditto "$APP_DIR" "$BUILD_DIR/$APP_NAME"

# 避免 agents/build/ 中的开发构建包被 LaunchServices 抢占默认处理器或重复注册扩展
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -u "$BUILD_DIR/$APP_NAME" >/dev/null 2>&1 || true

if [[ -n "$OUTPUT_DIR" ]]; then
  mkdir -p "$OUTPUT_DIR"
  rm -rf "$OUTPUT_DIR/$APP_NAME"
  ditto "$APP_DIR" "$OUTPUT_DIR/$APP_NAME"
  echo "$OUTPUT_DIR/$APP_NAME"
else
  echo "$BUILD_DIR/$APP_NAME"
fi
