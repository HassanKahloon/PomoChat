#!/bin/zsh
# Builds PomoChat.app next to this script. Needs only Apple's Command Line Tools.
set -e
cd "${0:A:h}"
export PYTHONDONTWRITEBYTECODE=1
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
OUT=${1:-PomoChat.app}; APP="$TMP/PomoChat.app"   # finished app is swapped in at the end
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
python3 Tools/sprites.py Sources/Sprites.swift
# The slow parts don't depend on each other, so they run side by side.
swiftc -O -parse-as-library -enable-bare-slash-regex -target $(uname -m)-apple-macos15 Sources/*.swift -o "$APP/Contents/MacOS/PomoChat" & compile=$!
python3 Tools/make_font.py "$APP/Contents/Resources/PomoPixel.ttf"
ICON=.build-cache/AppIcon.icns   # redrawn only when its inputs change
if [[ ! -f $ICON || Tools/make_icon.py -nt $ICON || Tools/sprites.py -nt $ICON ]]; then
  mkdir -p .build-cache "$TMP/i.iconset"
  python3 Tools/make_icon.py "$TMP/icon.png"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$TMP/i.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$TMP/i.iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$TMP/i.iconset" -o $ICON
fi
cp $ICON "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.pomochat.app</string>
<key>CFBundleName</key><string>PomoChat</string>
<key>CFBundleExecutable</key><string>PomoChat</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>4.1.1</string>
<key>CFBundleVersion</key><string>6</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
wait $compile
codesign --force --sign - "$APP" 2>/dev/null
rm -rf "$OUT"; mv "$APP" "$OUT"
echo "Built $OUT"
