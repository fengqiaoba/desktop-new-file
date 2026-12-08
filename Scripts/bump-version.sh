#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_PLIST="$PROJECT_DIR/Configuration/App-Info.plist"
EXT_PLIST="$PROJECT_DIR/Configuration/Extension-Info.plist"

if [[ $# -lt 1 ]]; then
  echo "用法: $0 <X.Y.Z> [build_number]" >&2
  echo "示例: $0 1.1.1" >&2
  exit 1
fi

NEW_VERSION="$1"
if [[ ! "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "错误: 版本号必须符合 SemVer 格式（例如 1.1.1 或 1.2.0-beta.1），当前输入: $NEW_VERSION" >&2
  exit 1
fi

CURRENT_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PLIST")"
if [[ $# -ge 2 ]]; then
  NEW_BUILD="$2"
else
  NEW_BUILD="$((CURRENT_BUILD + 1))"
fi

for plist in "$APP_PLIST" "$EXT_PLIST"; do
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NEW_VERSION" "$plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $NEW_BUILD" "$plist"
done

echo "已同步版本号:"
echo "  CFBundleShortVersionString = $NEW_VERSION"
echo "  CFBundleVersion            = $NEW_BUILD"
echo "  更新文件:"
echo "    - $APP_PLIST"
echo "    - $EXT_PLIST"
