#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
icon="$root/App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
swift "$root/scripts/generate-icon.swift" "$icon"
test -s "$icon"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$icon"
test "$(sips -g pixelWidth "$icon" | awk '/pixelWidth:/ {print $2}')" = "1024"
test "$(sips -g pixelHeight "$icon" | awk '/pixelHeight:/ {print $2}')" = "1024"
test "$(sips -g hasAlpha "$icon" | awk '/hasAlpha:/ {print $2}')" = "no"
