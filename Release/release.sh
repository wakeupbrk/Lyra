#!/bin/bash
# Makes the signed disk image and update feed for a new version. Publisher only.
# Raise both version numbers in Icon/Info.plist first. See Release/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/.."
W="${VEGA_WORK:-$HOME/Library/Caches/VegaBuild}"
export COPYFILE_DISABLE=1
B=$(bash build.sh | tail -1)
# VEGA_AT is for trying an update from this Mac: where the disk image is fetched from, and a folder of its own.
AT="${VEGA_AT:-}"
O="$W/${AT:+try-}publish"; rm -rf "$O"; mkdir -p "$O"
P="$B/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$P")
build=$(plutil -extract CFBundleVersion raw "$P")
# The notes come from Release/News.json, for the update window and for the release page.
python3 - Release/News.json "$version" "$O" <<'PY'
import html, json, sys
news = json.load(open(sys.argv[1]))
assert news["version"] == sys.argv[2], "Release/News.json is about another version"
e = html.escape
page = ['<style>:root{color-scheme:light dark}body{font:13px -apple-system,sans-serif;line-height:1.45}h2{font-size:17px;margin:0 0 4px}h3{font-size:13px;margin:16px 0 4px}ul{margin:0;padding-left:18px}li{margin:5px 0}</style>',
        "<h2>%s</h2>" % e(news["title"])]
text = []
if news.get("note"):
    page.append("<p>%s</p>" % e(news["note"]))
    text.append(news["note"] + "\n")
for g in news["groups"]:
    page.append("<h3>%s</h3><ul>%s</ul>" % (e(g["name"]), "".join("<li><b>%s.</b> %s</li>" % (e(i["name"]), e(i["text"])) for i in g["items"])))
    text.append("### %s\n\n%s\n" % (g["name"], "\n".join("- **%s.** %s" % (i["name"], i["text"]) for i in g["items"])))
page = "".join(page)
assert "]]>" not in page
open(sys.argv[3] + "/notes.html", "w").write(page)
text.append("**To update:** open the panel of Lyra or Vega, then **Preferences → Check for updates**. Lyra turns into Vega by itself.\n\n**To install:** download **Vega.dmg**, open it and drag Vega into Applications. Needs macOS 14 or later, on Apple silicon or Intel. Vega isn't notarized by Apple, so macOS may block the first launch. [Here's what to do](https://github.com/wakeupbrk/Vega#get-started).\n")
open(sys.argv[3] + "/notes.md", "w").write("\n".join(text))
PY
[ -d "$W/tools/dmgbuild" ] || python3 -m pip install -q --target "$W/tools" dmgbuild==2.0.0
PYTHONPATH="$W/tools" python3 -m dmgbuild -s Release/installer.py -D app="$B" -D art="$PWD/Icon" "Install Vega" "$O/Vega.dmg" >/dev/null
hdiutil verify -quiet "$O/Vega.dmg"
# What people will install has to be what was built.
M="$O/mount"; mkdir "$M"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$M" "$O/Vega.dmg"
trap 'hdiutil detach -quiet "$M" 2>/dev/null || true' EXIT
test "$(readlink "$M/Applications")" = /Applications
codesign --verify --deep --strict --all-architectures "$M/Vega.app"
cmp "$B/Contents/MacOS/Vega" "$M/Vega.app/Contents/MacOS/Vega"
hdiutil detach -quiet "$M"; trap - EXIT; rmdir "$M"
sign=("$W/sdk/bin/sign_update" --account Lyra-wakeupbrk)
signature=$("${sign[@]}" -p "$O/Vega.dmg")
"${sign[@]}" --verify "$O/Vega.dmg" "$signature"
cat > "$O/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel>
<title>Vega</title>
<item>
<title>Vega $version</title>
<sparkle:version>$build</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
<description><![CDATA[$(cat "$O/notes.html")]]></description>
<sparkle:fullReleaseNotesLink>https://github.com/wakeupbrk/Vega/releases</sparkle:fullReleaseNotesLink>
<enclosure url="${AT:-https://github.com/wakeupbrk/Vega/releases/download/v$version}/Vega.dmg" length="$(stat -f %z "$O/Vega.dmg")" type="application/octet-stream" sparkle:edSignature="$signature"/>
</item>
</channel>
</rss>
XML
"${sign[@]}" "$O/appcast.xml"
"${sign[@]}" --verify "$O/appcast.xml"
echo "Vega $version ($build) is ready in $O"
