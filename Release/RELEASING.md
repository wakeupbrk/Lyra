# Publishing a new version

Vega was called Lyra up to 2.7. The repository, github.com/wakeupbrk/Vega, holds the source, the page and `appcast.xml`, the feed every copy checks. The apps ask for it at its old address under wakeupbrk/Lyra, which GitHub leads here since the renaming, so it must stay reachable.

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Icon/Info.plist` (3.0 is 13, always go up) and write what changed in `Release/News.json`.
2. Run the checks, then `bash Release/release.sh`. It builds for both kinds of Mac, makes `Vega.dmg` and signs it and the feed.
3. Try the update first: `VEGA_AT=http://127.0.0.1:8791 bash Release/release.sh`, serve that folder, and update copies of older versions with `Release/update-test/host.swift`.
4. Create the release `v<version>` with `Vega.dmg` attached and `notes.md` as its text. Only then commit the new `appcast.xml`, unchanged, to `main`.

`CFBundleIdentifier` stays `studio.lyra.desktop` and the certificate and the update key stay Lyra's. That is what lets Lyra update into Vega and keeps the permissions people gave. The updater keeps the file name `Lyra.app`; Vega renames itself on its first start (`Source/Arrival.swift`).

## The page

`README.md` links to `github.com/wakeupbrk/Vega`, and the repository was renamed from Lyra for 3.0. Never make a new repository called Lyra: the old addresses would stop leading here, and with them the updates of every copy out there. The film plays from jsDelivr, which reads it from the tag `v3.0`, takes files up to 20 MB and repositories up to 50 MB. The pictures are in `screenshots`, the small film in `demo`; how the full one is made is in `Promo`.
