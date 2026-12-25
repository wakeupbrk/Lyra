#!/bin/bash
# Builds Vega and puts it in Applications, next to Lyra.
set -euo pipefail
cd "$(dirname "$0")"
B=$(bash build.sh | tail -1)
pkill -f '/Applications/Vega.app/Contents/MacOS/Vega' 2>/dev/null || true
rm -rf /Applications/Vega.app; ditto "$B" /Applications/Vega.app
rm -rf "$B"  # so macOS never opens the one in the build folder
touch /Applications/Vega.app; mdimport /Applications/Vega.app
echo "Installed /Applications/Vega.app"
