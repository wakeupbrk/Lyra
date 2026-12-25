#!/bin/bash
# Builds Vega.app. "bash build.sh" gives the finished app for Apple silicon and Intel with the updater inside,
# "bash build.sh dev" one for this Mac with the checks inside.
set -euo pipefail
cd "$(dirname "$0")"
W="${VEGA_WORK:-$HOME/Library/Caches/VegaBuild}"; K="${1:-release}"
export COPYFILE_DISABLE=1 TMPDIR="$W/tmp/"; mkdir -p "$W/tmp" "$W/$K"
A="$W/$K/Vega.app"; rm -rf "$A"; mkdir -p "$A/Contents/"{MacOS,Resources}
F=(-O); S=(); T=(arm64)
V=2.11.0  # Sparkle, the updater
if [ "$K" != dev ]; then
  T=(arm64 x86_64)
  if [ ! -d "$W/sdk/Sparkle.framework" ]; then
    curl -fsSL -o "$W/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$V/Sparkle-$V.tar.xz"
    echo "34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e  $W/sparkle.tar.xz" | shasum -a 256 -c - >&2
    mkdir -p "$W/sdk"; tar xf "$W/sparkle.tar.xz" -C "$W/sdk"
  fi
  F+=(-F "$W/sdk" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
fi
for f in Source/*.swift; do case "$f" in */._*) ;; *Review*) [ "$K" = dev ] && S+=("$f") || true;; *) S+=("$f");; esac; done
[ "$K" = dev ] || F+=(-D RELEASE)
# The program and the effects are built side by side, and each only when its own files changed.
sum() { cat "$@" | shasum | cut -d' ' -f1; }
C="$W/$K-kept"; mkdir -p "$C/fx"
code() {
  local t="$1" o="$C/$1" h; h=$(sum "${S[@]}" build.sh); mkdir -p "$o"
  if [ "$(cat "$o/code" 2>/dev/null)" != "$h" ]; then
    rm -f "$o/code"
    { echo '{"":{"swift-dependencies":"'"$o/all.swiftdeps"'"}'
      for f in "${S[@]}"; do n=$(basename "$f" .swift); echo ',"'"$f"'":{"object":"'"$o/$n.o"'","swift-dependencies":"'"$o/$n.swiftdeps"'"}'; done
      echo '}'; } > "$o/map.json"
    swiftc -j 4 -incremental -output-file-map "$o/map.json" -module-name Vega -enable-bare-slash-regex "${F[@]}" -target "$t-apple-macos14.0" -module-cache-path "$W/modules-$K-$t" "${S[@]}" -o "$o/Vega" >&2 && echo "$h" > "$o/code"
  fi
}
effects() {
  local h; h=$(sum Source/Stage.metal Source/Body.metal Source/Water.metal Source/Lens.metal Source/Scenes.metal Source/Visuals/[!.]*.metal Source/Visuals/[!.]*.h shaders.sh)
  if [ "$(cat "$C/effects" 2>/dev/null)" != "$h" ]; then
    rm -f "$C/effects"
    bash shaders.sh "$C/fx" >&2 && echo "$h" > "$C/effects"
  fi
}
effects & J=($!)
for t in "${T[@]}"; do code "$t" & J+=($!); done
for j in "${J[@]}"; do wait "$j"; done
for t in "${T[@]}"; do [ -f "$C/$t/code" ]; done; [ -f "$C/effects" ]
lipo -create $(for t in "${T[@]}"; do echo "$C/$t/Vega"; done) -output "$A/Contents/MacOS/Vega"; cp "$C"/fx/*.metallib "$A/Contents/Resources/"
[ "$K" = dev ] || strip -x -S "$A/Contents/MacOS/Vega" 2>/dev/null
cp -X Icon/Info.plist "$A/Contents/Info.plist"
[ "$K" = dev ] && sed -i '' 's/studio.lyra.desktop/studio.lyra.vegadev/' "$A/Contents/Info.plist"
cp -X Release/News.json Fonts/[!.]*.ttf Fonts/[!.]*-OFL.txt Icon/*.icns Source/Visuals/[!.]*.jpg "$A/Contents/Resources/"
if [ "$K" != dev ]; then
  mkdir -p "$A/Contents/Frameworks"; ditto "$W/sdk/Sparkle.framework" "$A/Contents/Frameworks/Sparkle.framework"
  cp "$W/sdk/LICENSE" "$A/Contents/Resources/Sparkle-LICENSE.txt"
fi
chmod -R u+rwX,go+rX "$A"; xattr -cr "$A"
if [ "$K" = dev ]; then codesign --force --sign - "$A" 2>/dev/null; else bash sign.sh "$A"; fi
codesign --verify --deep --strict --all-architectures "$A"
echo "$A"
