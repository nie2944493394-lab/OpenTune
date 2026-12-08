#!/usr/bin/env bash
# OpenTune -> unsigned IPA
set -euo pipefail

APP=OpenTune
SCHEME=OpenTune
CONFIG=Release
BUILD=build
PROJ="$APP.xcodeproj"

command -v xcodebuild >/dev/null 2>&1 || { echo "需要 macOS + Xcode 环境"; exit 1; }

if [ ! -d "$PROJ" ]; then
  echo "[1/5] 生成 Xcode 工程"
  if ! command -v xcodegen >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1; then brew install xcodegen; else
      echo "请先安装 xcodegen (brew install xcodegen)"; exit 1; fi
  fi
  xcodegen generate
fi

rm -rf "$BUILD"; mkdir -p "$BUILD/Payload"

echo "[2/5] Archive (不签名)"
xcodebuild -project "$PROJ" -scheme "$SCHEME" -configuration "$CONFIG" \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -archivePath "$BUILD/$APP.xcarchive" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  archive

APP_PATH="$BUILD/$APP.xcarchive/Products/Applications/$APP.app"
if [ ! -d "$APP_PATH" ]; then
  echo "打包失败：$APP_PATH 不存在"; exit 1
fi

echo "[3/5] 组装 Payload"
cp -R "$APP_PATH" "$BUILD/Payload/"

echo "[4/5] 打包 ipa"
(cd "$BUILD" && zip -qry "$APP.ipa" Payload && rm -rf Payload)

SIZE=$(du -h "$BUILD/$APP.ipa" | cut -f1)
echo "[5/5] 完成: $BUILD/$APP.ipa  ($SIZE)"
echo ""
echo "安装方式："
echo "  1) TrollStore (A12-A15, iOS 14-16.6.1) 直接安装未签名 ipa"
echo "  2) Sideloadly / AltStore / SideStore 用 Apple ID 自签，7天续签"
echo "  3) 越狱设备: unzip 后 ldid -S OpenTune.app/OpenTune，再 zip 回 ipa"
