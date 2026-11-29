#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
assets="$root/App/Resources/Assets.xcassets"
swift "$root/scripts/generate-reference-icons.swift" "$root/scripts/reference-icons.webp.b64" "$assets"
for name in AppIcon Icon02 Icon03 Icon04 Icon05 Icon06 Icon07 Icon08 Icon09; do
  icon="$assets/$name.appiconset/AppIcon.png"
  test -s "$icon"
  test "$(sips -g pixelWidth "$icon" | awk '/pixelWidth:/ {print $2}')" = "1024"
  test "$(sips -g pixelHeight "$icon" | awk '/pixelHeight:/ {print $2}')" = "1024"
  test "$(sips -g hasAlpha "$icon" | awk '/hasAlpha:/ {print $2}')" = "no"
  echo "Verified $name"
done
