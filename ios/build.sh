#!/bin/bash
# build.sh <spiel.html> <version> <build> <iphoneos|iphonesimulator> <zielordner> : baut FRONTLESS.app ohne Xcode-Projekt
set -euo pipefail
GAME=$1; V=$2; B=$3; SDK=$4; OUT=$5; D=$(cd "$(dirname "$0")" && pwd); A="$OUT/FRONTLESS.app"
T=arm64-apple-ios15.0; X="-O"; [ "$SDK" = iphonesimulator ] && { T=arm64-apple-ios15.0-simulator; X="-Onone -D DEBUG"; }
rm -rf "$A"; mkdir -p "$A"
xcrun -sdk "$SDK" swiftc $X -parse-as-library -module-name FRONTLESS -target "$T" -o "$A/FRONTLESS" "$D/App.swift"
C="$OUT/Assets.xcassets"; rm -rf "$C"; mkdir -p "$C/AppIcon.appiconset" "$C/Launch.colorset"; I='"info":{"author":"xcode","version":1}'
echo "{$I}" > "$C/Contents.json"; cp "$D/icon-1024.png" "$C/AppIcon.appiconset/icon.png"
echo '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],'"$I}" > "$C/AppIcon.appiconset/Contents.json"
echo '{"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"0x1C","green":"0x21","blue":"0x27","alpha":"1.000"}}}],'"$I}" > "$C/Launch.colorset/Contents.json"
xcrun actool "$C" --compile "$A" --platform "$SDK" --minimum-deployment-target 15.0 --target-device iphone --target-device ipad --app-icon AppIcon --output-partial-info-plist "$OUT/icon.plist" --output-format human-readable-text
cp "$D/Info.plist" "$A/Info.plist"; P=/usr/libexec/PlistBuddy
$P -c "Merge $OUT/icon.plist" "$A/Info.plist"
$P -c "Set :CFBundleShortVersionString $V" -c "Set :CFBundleVersion $B" "$A/Info.plist"
S=$([ "$SDK" = iphoneos ] && echo iPhoneOS || echo iPhoneSimulator); SV=$(xcrun -sdk "$SDK" --show-sdk-version); XB=$(xcodebuild -version | awk '/Build/{print $3}')
$P -c "Add :CFBundleSupportedPlatforms array" -c "Add :CFBundleSupportedPlatforms:0 string $S" -c "Add :DTPlatformName string $SDK" -c "Add :DTPlatformVersion string $SV" -c "Add :DTSDKName string $SDK$SV" -c "Add :DTXcodeBuild string $XB" "$A/Info.plist"
plutil -convert binary1 "$A/Info.plist"; printf 'APPL????' > "$A/PkgInfo"
cp "$GAME" "$A/game.html"
for l in en de; do mkdir -p "$A/$l.lproj"; printf '"CFBundleDisplayName" = "FRONTLESS";\n' > "$A/$l.lproj/InfoPlist.strings"; done
