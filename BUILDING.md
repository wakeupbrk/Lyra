# Inside Vega

How Vega works and how to build it. For the download and what it does, see the [README](README.md).

## Build

You need a Mac with macOS 14 or later and Xcode 26. Python 3 is used by the tests.

| Command | What it does |
|---|---|
| `bash build.sh` | Builds the app for Apple silicon and Intel and prints where it is. The first run downloads Sparkle and checks it. |
| `bash build.sh dev` | Builds a copy for this Mac with the visual checks inside. |
| `bash install.sh` | Builds the app and puts it in Applications, replacing the copy there. |
| `bash test.sh` | Runs the timing, matching and language tests. |
| `bash sign.sh Vega.app` | Signs a build with the project's own certificate if this Mac has it. macOS then keeps the permissions somebody gave across updates. `build.sh` does it by itself. |

Your own build is signed for your Mac only. If you share a changed version, give it another name, another `CFBundleIdentifier` and your own update feed in `Icon/Info.plist`, or it will look for updates here.

Vega was called Lyra up to 2.7. Its bundle identifier is still `studio.lyra.desktop`, so that Lyra can update into Vega and keeps its permissions. [RELEASING.md](Release/RELEASING.md) has the details.

## Menu bar

Vega lives in the menu bar. Click the star to turn lyrics on or off, choose where they show, pick a look, colors and a background, and change preferences. Closing the Studio window leaves Vega running there and removes its Dock icon. Opening Vega again brings the Studio back. Quit ends it.

Control + Option + Command + V turns lyrics on and off from anywhere. In full screen, a click or Escape leaves. The pointer hides after a second and a half and comes back when you move it.

Settings and your own lyrics are kept in ~/Library/Application Support/Vega. On its first start Vega copies the fonts, lyrics, favorites and timing of Lyra from Lyra's folder, which it only reads.

## Basic, Medium and Pro

The switch at the top of the Studio, also under Preferences in the menu, decides how many controls are shown. The app and the menu always follow the same level. A level only hides controls. Whatever was set in a higher one keeps applying.

## Looks

A look (`Source/Direction.swift`) is a small music video in one word: typefaces, a material, moves and backgrounds that were chosen for each other. Every song gets the one that suits it, and the chorus is staged with its own. There are 18, plus Auto.

- **Vibes** (`Vibe.swift`, `Moods.swift`, `Feel.swift`, `Artists.swift`): how a song feels, read from its words and its pace, with a nudge from what the artist usually sounds like. Everything that moves or shines asks for it. A vibe chosen by hand wins, for every song or just one.
- **Velocity** (`Curve.swift`, `Velocity.swift`): the graph behind every move, as in a motion editor. A word shoots in, hangs almost still while it is sung, and whips out. The two handles are the ones from a graph editor.
- **Materials** (`Finish.swift`, `Body.swift`, `Body.metal`): there are 12. Balloon, Mercury, Jelly and Crystal are solid bodies with real depth, the others are shaded on the letter's outline. `Break.swift` decides how a line of each goes: it cracks, melts, flies off or burns up.
- **Moves** (`Motion.swift`): 33 word by word motions. Auto picks one to suit each phrase by how fast the words come, which lines return as a chorus, and what a line says. Motion blur is real: up to 20 shutter samples per frame while something moves, one while nothing does.
- **Typefaces** (`Cuts.swift`, `Type.swift`): font outlines become distance fields. Some faces have an axis that moves while a word is sung, so the letters themselves grow wider or heavier.
- **Backgrounds** (`Backdrops.swift`, `Stage.metal`, `Scenes.metal`): 20 of them. `Water.swift` is a small simulation of a sheet of water on top: words make waves in it, and the mouse too if React to cursor is on.
- **Colors** (`Colors.swift`): from the album cover, one of 16 themes, or your own. Color mix travels around the color wheel while the song plays.

Enhanced LRC with inline word tags is used as written, such as [00:02.00]<00:02.00>First <00:02.60>light. When a file only times whole lines, Vega estimates each word from its syllables. LRC, LRCLIB's own word format and TTML are all read. Words wait for Bluetooth and AirPlay sound by the delay macOS reports.

## Clips

`Clip.swift` draws a part of the song frame by frame with the same renderer, so it is smooth however busy the Mac is. Clips are silent. Only the words writes ProRes with an alpha channel.

## Playback

The original verse previews the typography when there is no track. Open audio plays a local file immediately. Add LRC imports a UTF-8 file you are permitted to store. Matching entries in Library are replaced. Local tracks match by filename without extension. Disconnect returns to external player detection.

Spotify and Music use Apple events via a separate process. YouTube is followed in Safari, Chrome, Edge, Brave, Arc, Vivaldi and Opera (`Source/YouTube.swift`): macOS reports what the browser plays and where it is, through a private framework that only Apple's own programs may read, so osascript does the reading. Vega asks the browser for its YouTube tabs only, and reads the video's page for its category and length. Only videos YouTube files under Music, or that call themselves a song, are looked up and shown. SponsorBlock (CC BY-NC-SA 4.0) says which parts of the video are not the song. Vega asks by the first four characters of the video's hash, takes the lyrics for the song without those parts, and moves them into place. Marks somebody voted for count. Others only when the video without them is nearer to the length most files give the song. Without marks, the files made for the video's length decide, and the status says when that is a guess. Adverts are waited out. Firefox can't be asked for its tabs. Following any other site in the active Chrome tab is opt-in and needs JavaScript from Apple events for its active tab. Lyrics for Spotify, Music and YouTube songs are looked up automatically: Vega sends the title, artist, album and length to LRCLIB and keeps the result in memory until it quits. If LRCLIB has no word timing, Vega looks in AMLL TTML DB, a public domain collection on GitHub. It downloads that collection's index, keeps it for four days in ~/Library/Caches/studio.lyra.vega, searches it on this Mac, and then fetches only the matching file. Turn all of this off in the Studio's settings. File names and browser tab titles are only sent when you press Find lyrics. Spotify has no lyrics interface for other apps. Use only for lyrics you are authorized to display. Spotify artwork is read from supported Spotify image hosts. Music uses its local artwork and audio files use embedded artwork when available.

Vega Sync (`Source/Listen.swift`, `Source/Align.swift`, `Source/SyncPanel.swift`) needs macOS 26 and is off until somebody turns it on. It takes the sound of the browser alone through a Core Audio process tap, has Apple's on-device speech recognition time the sung words, and moves the lyrics so they fit. It only does that when one place in the song wins clearly over all others. Browsers are up to half a second wrong about their position, by another amount after every pause and jump, so it listens again then. It works in the languages whose speech model macOS has installed. Anything set with the timing dial wins over it. macOS remembers the permission by who signed the app, so a build without a certificate (see `sign.sh`) is asked about again after every update.

## Songs without words

An instrumental, or a song whose lyrics can't be found, opens with its title. Then a visualizer takes over with a small label: the name of the song for ten seconds, and why there are no words for as long as it plays. Until it is known whether the next song has words, whatever is on stays on, so two instrumentals melt straight into each other. Floating has no visualizer, only the label, and that leaves after ten seconds.

Each of the 12 is a file of its own in Source/Visuals and becomes a library of its own. Music.h says what they know about the music, Drawing.h draws what they describe: a picture, particles, or a liquid that is carried along. Hearing.swift takes the player's sound through a process tap and Beat.swift looks at it 250 times a second and finds the bands, kicks and claps, always looking back and never ahead. It stays as far behind as the headphones do. A pause is heard as silence, before the player reports it: the picture lets go of the beat, drifts and breathes by itself, and the first sound takes it back. Listening ends after a pause of three minutes. Without permission the picture breathes by itself. Visuals.swift lists them; an id is for life, and 8 is gone.

## Languages

Vega finds the language by itself. Japanese, Chinese and Thai are cut into words, Arabic, Persian and Hebrew run from right to left, and joined scripts move as whole words. Azerbaijani is recognised by its letter ə. Letters the chosen typeface lacks come from a heavy face of the same character, set to the same size.

The first time the Studio opens, Vega offers one 65 MB download of matching fonts for Japanese, Chinese, Korean, Arabic, Hebrew, Thai and Indian languages. They come from Google's font collection on GitHub at one fixed revision, all under the SIL Open Font License, and each file is checked before it is kept. They are stored in ~/Library/Application Support/Vega/Fonts and only Vega uses them. Without them Vega uses the fonts macOS has. Download or remove them in the Fonts tab, in Medium or Pro.

## Source

Menu.swift holds the menu bar panel and windows, Studio.swift and Cards.swift the Studio. Lyrics.swift finds lyrics, Titles.swift turns the names of videos into names of songs, Sync.swift reads the files and follows the player, Words.swift knows languages, and Score.swift holds word timing. Tap.swift is where words are pasted and tapped along to. Render.swift and the .metal files draw, and Parcels.swift hands the letters to the graphics chip. Curtain.swift stops drawing behind a locked screen. Power.swift sets how much work a frame may be. Rest.swift lets go of all graphics memory a few seconds after the last picture, and slows a wallpaper that is mostly covered. What changed in a version is written in Release/News.json.

## Checks

The copy that `build.sh dev` makes accepts `--check` for drawing without a window, with `--vega`, `--flow`, `--turn`, `--levels`, `--menus`, `--colors`, `--backdrops`, `--languages`, `--visuals` or `--surface` to run one part, and `--out` for the folder. `--check --hoard` weighs memory, `--check --hoard rest` what is left when nothing is on. `--check --live` shows the real windows. The film on the page is drawn by the same copy, see [Promo](Promo/README.md).

Physical monitor changes, Spaces, Mission Control and a real Intel Mac remain unverified. Vega has no distribution certificate or notarization.
