#!/bin/zsh
# LeeoKit 효과 데모를 맥 앱으로 만든다.  scripts/build-effects-demo.sh [--install]
#   --install: /Applications 에도 넣고 연다.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$ROOT/Demo/.build/xcode"
APP="$ROOT/Demo/.build/LeeoKit 효과.app"

(cd "$ROOT/Demo" && xcodebuild -scheme LeeoEffectsDemo -configuration Release -destination 'platform=macOS' -derivedDataPath "$DD" build 2>/dev/null | grep -E "error|BUILD")
P="$DD/Build/Products/Release"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$P/LeeoEffectsDemo" "$APP/Contents/MacOS/"
# 셰이더(default.metallib)와 번역이 든 LeeoKit 묶음
cp -R "$P/LeeoKit_LeeoKit.bundle" "$APP/Contents/Resources/"
# 데모 배경 사진
cp -R "$P/LeeoEffectsDemo_LeeoEffectsDemo.bundle" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LeeoEffectsDemo</string>
<key>CFBundleIdentifier</key><string>com.leeo.leeokit.effects-demo</string>
<key>CFBundleName</key><string>LeeoKit 효과</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP" 2>/dev/null
echo "만듦: $APP"

if [[ "$1" == "--install" ]]; then
  pkill -x LeeoEffectsDemo 2>/dev/null || true
  rm -rf "/Applications/LeeoKit 효과.app"
  cp -R "$APP" "/Applications/"
  open "/Applications/LeeoKit 효과.app"
fi
