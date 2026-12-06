#!/usr/bin/env bash
set -euo pipefail

REPO="vancats/van-rightclick"
APP_NAME="RightClick"
EXT_ID="me.vancats.rightclick.finder-sync"
MANIFEST_URL="https://github.com/${REPO}/releases/latest/download/latest.json"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> 获取最新版本信息..."
curl -fsSL "$MANIFEST_URL" -o "$TMP_DIR/latest.json"

read -r VERSION ZIP_URL EXPECTED_SHA < <(
  python3 - "$TMP_DIR/latest.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print(d["version"], d["zipUrl"], d.get("sha256", "").lower())
PY
)

echo "==> 下载 ${APP_NAME} v${VERSION}..."
ZIP_PATH="$TMP_DIR/${APP_NAME}.zip"
curl -fsSL "$ZIP_URL" -o "$ZIP_PATH"

if [[ -n "$EXPECTED_SHA" ]]; then
  ACTUAL_SHA="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
  if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
    echo "SHA256 校验失败，已中止安装！" >&2
    exit 1
  fi
fi

echo "==> 解压并安装到 /Applications/${APP_NAME}.app..."
EXTRACT_DIR="$TMP_DIR/extracted"
mkdir -p "$EXTRACT_DIR"
ditto -xk "$ZIP_PATH" "$EXTRACT_DIR"

pkill -x "$APP_NAME" 2>/dev/null || true
pkill -x "${APP_NAME}FinderSync" 2>/dev/null || true

TARGET_APP="/Applications/${APP_NAME}.app"
rm -rf "$TARGET_APP"
mv "$EXTRACT_DIR/${APP_NAME}.app" "$TARGET_APP"
xattr -cr "$TARGET_APP" 2>/dev/null || true

echo "==> 注册并启用访达右键扩展..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_APP" >/dev/null 2>&1 || true
pluginkit -a "$TARGET_APP/Contents/PlugIns/${APP_NAME}FinderSync.appex" >/dev/null 2>&1 || true
pluginkit -e use -i "$EXT_ID" >/dev/null 2>&1 || true

echo "==> 启动 ${APP_NAME}..."
open "$TARGET_APP"
echo "安装完成：${APP_NAME} v${VERSION} 已启动。"
