#!/bin/bash
# Signs a finished app: bash sign.sh Lyra.app
# macOS remembers permissions by who signed an app. Without a certificate every build counts as a new
# app and is asked about again. Lyra's own certificate is in a keychain in $D, made with openssl; the
# folder is private, never publish it. Without it the app gets no name, which works too.
set -euo pipefail
D="${LYRA_SIGNING:-$HOME/Library/Application Support/Lyra Signing}"
K="$D/Lyra.keychain-db"
if [ ! -f "$K" ]; then
  codesign --force --sign - "$1" 2>/dev/null
  exit
fi
# codesign only looks in keychains on the search list, so ours is on it for a moment.
L=()
while IFS= read -r l; do l="${l#*\"}"; L+=("${l%\"*}"); done < <(security list-keychains -d user)
back() { security list-keychains -d user -s "${L[@]}"; security lock-keychain "$K"; }
trap back EXIT
security unlock-keychain -p "$(cat "$D/password")" "$K"
security list-keychains -d user -s "${L[@]}" "$K"
H=$(security find-identity -p codesigning "$K" | awk '/Lyra Signing/{print $2; exit}')
codesign --force --timestamp=none --sign "$H" --keychain "$K" "$1" 2>/dev/null
