#!/bin/bash
# Compiles the effects into the app, so their source stays out of it. Usage: shaders.sh <Resources folder>
# Every visualizer is a library of its own.
set -euo pipefail
cd "$(dirname "$0")"
{
  echo "Source/Stage.metal -o $1/Stage.metallib"
  for f in Source/Visuals/[!.]*.metal; do echo "$f -o $1/Visual-$(basename "$f" .metal).metallib"; done
} | sed "s|$1|\"$1\"|" | xargs -P 4 -L 1 xcrun -sdk macosx metal -std=metal3.1 -mmacosx-version-min=14.0 -O2
[ -s "$1/Stage.metallib" ]
for f in Source/Visuals/[!.]*.metal; do [ -s "$1/Visual-$(basename "$f" .metal).metallib" ]; done
