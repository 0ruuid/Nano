#!/bin/bash
set -euo pipefail

case "${1:-}" in
    '') ;;
    --install) ;;
    *) echo "Usage: $0 [--install]" >&2; exit 1 ;;
esac
[[ $# -le 1 ]] || { echo "Usage: $0 [--install]" >&2; exit 1; }
command -v cmake >/dev/null || { echo 'CMake is required to build the QQ Music helper.' >&2; exit 1; }

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
derived="$root/DerivedData/LocalPreview"
bundle_id=com.nanoapp.Nano.CIPreview
mkdir -p "$root/Build" "$derived"
lock="$derived/.build-lock"
mkdir "$lock" 2>/dev/null || { echo 'A Nano Preview build is already running.' >&2; exit 1; }
trap 'rm -rf -- "$lock"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

xcodebuild -version
xcodebuild -quiet -project "$root/Nano.xcodeproj" -scheme Nano -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" \
    'INFOPLIST_KEY_CFBundleDisplayName=Nano Preview' \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    CODE_SIGN_ENTITLEMENTS= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    ENABLE_HARDENED_RUNTIME=NO build

stage="$lock/stage"
app="$stage/Nano Preview.app"
mkdir "$stage"
ditto "$derived/Build/Products/Release/Nano.app" "$app"

source="$lock/media-control"
helper="$app/Contents/Resources/MediaControl"
git clone --depth 1 --branch v0.9.1 --recurse-submodules --shallow-submodules \
    https://github.com/ungive/media-control.git "$source"
test "$(git -C "$source" rev-parse HEAD)" = b80ad0489268cdd9cc47b00410e133e5efcec49b
cmake -S "$source" -B "$lock/MediaControlBuild" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.6
cmake --build "$lock/MediaControlBuild" --config Release --parallel 2
cmake --install "$lock/MediaControlBuild" --config Release --prefix "$helper"
cp "$source/mediaremote-adapter/LICENSE" "$helper/LICENSE"
"$helper/bin/media-control" version

codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = "$bundle_id"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
sha=$(git -C "$root" rev-parse --short=7 HEAD)
resources="$app/Contents/Resources/zh-Hans.lproj"
plutil -lint "$resources/Localizable.strings" "$resources/InfoPlist.strings"
test "$(plutil -extract 'Interface language' raw -o - "$resources/Localizable.strings")" = '界面语言'

install -m 755 "$root/tools/install-preview.command" "$stage/Sign and Install Nano Preview.command"
dmg="$root/Build/Nano-$version-arm64-local-preview-$sha.dmg"
hdiutil create -volname 'Nano Preview' -srcfolder "$stage" -format UDZO "$lock/preview.dmg"
hdiutil verify "$lock/preview.dmg"
mv "$lock/preview.dmg" "$dmg"
printf 'Built %s\n' "$dmg"

if [[ "${1:-}" == --install ]]; then
    "$root/tools/install-preview.command" "$app"
fi
