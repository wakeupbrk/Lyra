#!/bin/bash
# Compiles the effects into the app, so their source stays out of it. Usage: shaders.sh <Resources folder>
# Stage1 is for Apple graphics chips, Stage0 for the others. Every visualizer is a library of its own.
set -euo pipefail
cd "$(dirname "$0")"
{
  for t in 0 1; do echo "-DTILES=$t Source/Stage.metal -o $1/Stage$t.metallib"; done
  for f in Source/Visuals/[!.]*.metal; do echo "$f -o $1/Visual-$(basename "$f" .metal).metallib"; done
} | sed "s|$1|\"$1\"|" | xargs -P 4 -L 1 xcrun -sdk macosx metal -std=metal3.1 -mmacosx-version-min=14.0 -O2
rm -f "$1/Stage.metal"
[ -s "$1/Stage0.metallib" ] && [ -s "$1/Stage1.metallib" ]
for f in Source/Visuals/[!.]*.metal; do [ -s "$1/Visual-$(basename "$f" .metal).metallib" ]; done
