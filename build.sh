#!/bin/bash
# Builds Lyra.app for Apple silicon and Intel, with the updater inside.
# Works in a folder on the Mac's own disk: the framework has symbolic links, which external
# drives in exFAT format can't store. Prints the path of the finished app.
set -euo pipefail
cd "$(dirname "$0")"
W="${LYRA_WORK:-$HOME/Library/Caches/LyraBuild}"
export COPYFILE_DISABLE=1 TMPDIR="$W/tmp/"
mkdir -p "$W/tmp"
V=2.11.0
if [ ! -d "$W/sdk/Sparkle.framework" ]; then
  curl -fsSL -o "$W/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$V/Sparkle-$V.tar.xz"
  echo "34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e  $W/sparkle.tar.xz" | shasum -a 256 -c - >&2
  mkdir -p "$W/sdk"; tar xf "$W/sparkle.tar.xz" -C "$W/sdk"
fi
A="$W/Lyra.app"
rm -rf "$A"; rm -f "$W/arm64" "$W/x86_64"
mkdir -p "$A/Contents/"{MacOS,Resources,Frameworks}
S=(); for f in Source/*.swift; do case "$f" in */._*|*Review*) ;; *) S+=("$f");; esac; done
for a in arm64 x86_64; do
  swiftc -j 4 -enable-bare-slash-regex -O -D RELEASE -target "$a-apple-macos14.0" -module-cache-path "$W/modules-$a" \
    -F "$W/sdk" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    "${S[@]}" -o "$W/$a" >&2 &
done
wait
strip -x -S "$W/arm64" "$W/x86_64" 2>/dev/null
lipo -create "$W/arm64" "$W/x86_64" -output "$A/Contents/MacOS/LYRA"
cp -X Icon/Info.plist "$A/Contents/Info.plist"
cp -X Release/News.json "$A/Contents/Resources/"
cp -X Fonts/[!.]*.ttf Fonts/[!.]*-OFL.txt Icon/Lyra.icns Source/Visuals/[!.]*.jpg "$A/Contents/Resources/"
bash shaders.sh "$A/Contents/Resources"
cp "$W/sdk/LICENSE" "$A/Contents/Resources/Sparkle-LICENSE.txt"
ditto "$W/sdk/Sparkle.framework" "$A/Contents/Frameworks/Sparkle.framework"
chmod -R u+rwX,go+rX "$A"
xattr -cr "$A"
bash sign.sh "$A"
codesign --verify --deep --strict --all-architectures "$A"
echo "$A"
