#!/bin/sh
# 编译未签名 IPA：build/GlassMemo.ipa
set -e
cd "$(dirname "$0")/.."
xcodegen generate -q
xcodebuild -project GlassMemo.xcodeproj -scheme GlassMemo -configuration Release -destination "generic/platform=iOS" \
  -derivedDataPath build/derived CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build
rm -rf build/Payload build/GlassMemo.ipa
mkdir build/Payload
cp -R build/derived/Build/Products/Release-iphoneos/GlassMemo.app build/Payload/
(cd build && zip -qry GlassMemo.ipa Payload && rm -r Payload)
echo "build/GlassMemo.ipa"
