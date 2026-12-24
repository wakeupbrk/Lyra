#!/bin/bash
# Builds a copy of Lyra with the checks inside (Source/*Review*.swift), then:
#   Build/Dev/LYRA.app/Contents/MacOS/LYRA --check --flow --out Build/checks
set -euo pipefail
cd "$(dirname "$0")"
W="${LYRA_WORK:-$HOME/Library/Caches/LyraBuild}"
[ -d "$W/sdk/Sparkle.framework" ] || bash build.sh >/dev/null
export TMPDIR="$PWD/Build/" COPYFILE_DISABLE=1
A=Build/Dev/LYRA.app
rm -rf "$A"; mkdir -p Build/checks "$A/Contents/"{MacOS,Resources,Frameworks}
S=(); for f in Source/*.swift; do case "$f" in */._*) ;; *) S+=("$f");; esac; done
swiftc -j 4 -enable-bare-slash-regex -O -module-cache-path Build/modules -F "$W/sdk" -framework Sparkle \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks "${S[@]}" -o "$A/Contents/MacOS/LYRA"
sed 's/studio.lyra.desktop/studio.lyra.dev/' Icon/Info.plist > "$A/Contents/Info.plist"
cp -X Release/News.json Fonts/[!.]*.ttf Fonts/[!.]*-OFL.txt Source/Visuals/[!.]*.jpg "$A/Contents/Resources/"
bash shaders.sh "$A/Contents/Resources"
ditto "$W/sdk/Sparkle.framework" "$A/Contents/Frameworks/Sparkle.framework"
xattr -cr "$A"
codesign --force --sign - "$A" 2>/dev/null
echo "$A"
