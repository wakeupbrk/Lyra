#!/bin/bash
# Builds Lyra and puts it in Applications.
set -euo pipefail
cd "$(dirname "$0")"
B=$(bash build.sh | tail -1)
# Ask whichever copy is running to quit. Going by name can reach the one just built instead.
osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationsWithBundleIdentifier("studio.lyra.desktop").js.forEach(a => a.terminate)' >/dev/null 2>&1 || true
busy() { pgrep -f '(LYRA|Lyra).app/Contents/MacOS/LYRA$' >/dev/null; }
for _ in $(seq 20); do busy || break; sleep 0.25; done
if busy; then echo "Lyra is still running. Quit it, then run this again."; exit 1; fi
A=/Applications/Lyra.app
rm -rf "$A.new"
ditto "$B" "$A.new"
codesign --verify --deep --strict "$A.new"
rm -rf "$A"
mv "$A.new" "$A"
# macOS should open the copy in Applications, not the one in the build folder.
R=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$R" -u "$B" 2>/dev/null || true
"$R" -f "$A"
echo "Installed $A"
