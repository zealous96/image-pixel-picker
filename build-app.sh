#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
output="$root/dist"
app="$output/图片取色器.app"
mkdir -p "$output"
stage="$(mktemp -d "$output/.packaging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

swift build --package-path "$root" --configuration release --product ImagePixelPicker
binary_dir="$(swift build --package-path "$root" --configuration release --show-bin-path)"
bundle="$stage/图片取色器.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$stage/AppIcon.iconset"
cp "$root/Resources/Info.plist" "$bundle/Contents/Info.plist"
cp "$binary_dir/ImagePixelPicker" "$bundle/Contents/MacOS/"
cp "$root/LICENSE" "$bundle/Contents/Resources/"
swift "$root/scripts/make-icon.swift" "$stage/AppIcon.iconset"
iconutil --convert icns "$stage/AppIcon.iconset" --output "$bundle/Contents/Resources/AppIcon.icns"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

if [[ -e "$app" ]]; then
    identifier="$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")"
    if [[ "$identifier" != "local.xmworld.image-pixel-picker" ]]; then
        printf 'Not replacing an unrelated app: %s\n' "$app" >&2
        exit 1
    fi
    old="$(mktemp -d "$output/.previous.XXXXXX")"
    mv "$app" "$old/"
    if ! mv "$bundle" "$app"; then
        mv "$old/图片取色器.app" "$app"
        rmdir "$old"
        exit 1
    fi
    rm -rf "$old"
else
    mv "$bundle" "$app"
fi
printf '%s\n' "$app"
