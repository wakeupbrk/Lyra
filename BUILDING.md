# Inside Lyra

How Lyra works and how to build it. For the download and what it does, see the [README](README.md).

## Build

You need a Mac with macOS 14 or later and Xcode 26. Python 3 is used by the tests.

| Command | What it does |
|---|---|
| `bash build.sh` | Builds the app for Apple silicon and Intel and prints where it is. The first run downloads Sparkle and checks it. |
| `bash install.sh` | Builds it and puts it in Applications, replacing the copy there. |
| `bash sign.sh Lyra.app` | Signs a build with Lyra's own certificate if this Mac has it. macOS then keeps the permissions somebody gave across updates. `build.sh` does it by itself. |
| `bash test.sh` | Runs the timing, matching and language tests. |
| `bash dev.sh` | Builds a copy with the visual checks inside. |

Your own build is signed for your Mac only. If you share a changed version, give it another name, another `CFBundleIdentifier` and your own update feed in `Icon/Info.plist`, or it will look for updates here.

## Menu bar

Lyra lives in the menu bar. Click the quote mark to turn lyrics on or off, choose where they show, pick a style, font, colors and background, and change preferences. Closing the Studio window leaves Lyra running there and removes its Dock icon. Opening Lyra again brings the Studio back. Quit Lyra ends it.

Control + Option + Command + L turns lyrics on and off from anywhere. If another app already owns that shortcut, Lyra refuses to show lyrics until it is free. Press Escape while Lyra has focus, or click Cinema, to stop. In Cinema the pointer hides after a second and a half and comes back when you move it. Use macOS Force Quit if the app becomes unresponsive.

Settings, the current look and imported lyrics are kept in ~/Library/Application Support/Lyra.

## Basic, Medium and Pro

The switch at the top of the Studio, also under Preferences in the menu, decides how many controls are shown. The app and the menu always follow the same level. Basic is one short page with hand-picked styles, themes and backgrounds. Medium has all of them, with the everyday dials. Pro adds custom colors, every installed font, camera keyframes, import and export, and the finer background dials. A level only hides controls. Whatever was set in a higher one keeps applying.

## Playback

The original verse previews the typography when there is no track. Open audio plays a local file immediately. Add LRC imports a UTF-8 file you are permitted to store. Matching entries in Library are replaced. Local tracks match by filename without extension. Disconnect returns to external player detection.

Spotify and Music use Apple events via a separate process. YouTube is followed in Safari, Chrome, Edge, Brave, Arc, Vivaldi and Opera (`Source/YouTube.swift`): macOS reports what the browser plays and where it is, through a private framework that only Apple's own programs may read, so osascript does the reading. Lyra asks the browser for its YouTube tabs only, and reads the video's page for its category and length. Only videos YouTube files under Music, or that call themselves a song, are looked up and shown. SponsorBlock (CC BY-NC-SA 4.0) says which parts of the video are not the song. Lyra asks by the first four characters of the video's hash, takes the lyrics for the song without those parts, and moves them into place. Marks somebody voted for count. Others only when the video without them is nearer to the length most files give the song. Without marks, the files made for the video's length decide, and the status says when that is a guess. Adverts are waited out. Firefox can't be asked for its tabs. Following any other site in the active Chrome tab is opt-in and needs JavaScript from Apple events for its active tab. Lyrics for Spotify, Music and YouTube songs are looked up automatically: Lyra sends the title, artist, album and length to LRCLIB and keeps the result in memory until it quits. If LRCLIB has no word timing, Lyra looks in AMLL TTML DB, a public domain collection on GitHub. It downloads that collection's index, keeps it for four days in ~/Library/Caches/studio.lyra.desktop, searches it on this Mac, and then fetches only the matching file. Turn all of this off in the Music tab. File names and browser tab titles are only sent when you press Find lyrics. Spotify has no lyrics interface for other apps. Use only for lyrics you are authorized to display. Spotify artwork is read from supported Spotify image hosts. Music uses its local artwork and audio files use embedded artwork when available. Light also accepts a manually chosen cover.

Lyra Sync (`Source/Listen.swift`, `Source/Align.swift`, `Source/SyncPanel.swift`) needs macOS 26 and is off until somebody turns it on. It takes the sound of the browser alone through a Core Audio process tap, has Apple's on-device speech recognition time the sung words, and moves the lyrics so they fit. It only does that when one place in the song wins clearly over all others. Browsers are up to half a second wrong about their position, by another amount after every pause and jump, so it listens again then. It works in the languages whose speech model macOS has installed. Anything set with the timing dial wins over it. macOS remembers the permission by who signed the app, so a build without a certificate (see `sign.sh`) is asked about again after every update.

## Lyric styles

There are 22 word-by-word motions plus Smart mix, which picks one to suit each phrase and moves the camera between them. It goes by how fast the words come, which lines return as a chorus, and what a line says. Ballads glide and melt into each other, rap snaps and cuts, and the chorus hits harder. Move with the song in the Look tab turns this off. A line that repeats usually keeps its style. Hover a tile to play it. Words that matter land larger, overshoot a little and settle, and the camera drifts slowly while they hold. Motion blur is real: up to 20 shutter samples per frame while something moves, one while nothing does.

Enhanced LRC with inline word tags is used as written, such as [00:02.00]<00:02.00>First <00:02.60>light. When a file only times whole lines, Lyra estimates each word from its syllables. The Music tab names the language and says which one the current song uses. LRC, LRCLIB's own word format and TTML are all read. Timing in the same tab moves the words of one song up to two seconds either way, and is remembered. Words wait for Bluetooth and AirPlay sound by the delay macOS reports. Songs with no lyrics get a title card.

## Look and Glow

Lyric colors come from the album cover, in a True, Vivid, Soft or Mono mood. You can also pick one of 16 themes, which color the letters and the glow together, or your own lead, support and card. Color mix starts in the album's colors and slowly travels around the color wheel while the song plays, letters and background together, about eleven seconds from one color to the next. It waits while the song is paused. Turn off Match background to keep the album's glow. Weight, size and typeface apply to every style. Smart size, on unless you turn it off, sets quiet lines smaller and the chorus larger, measured against the rest of the song. Little words step back, held notes keep growing, a word sung again grows a little each time, and in fast passages the sizes stay close together so they are easy to follow. The Size dial still sets the overall size. Two mixes set each line in another face. Wild mix, on in a new installation, has ten that look nothing like each other: Lyra Grotesk, Unbounded, Anton, and Didot, American Typewriter, SignPainter, Phosphate, DIN Condensed, Gill Sans and Avenir Next, which come with macOS. Bold mix has the seven heavy ones Lyra started with: Lyra Grotesk, Archivo Black, Outfit, Unbounded, Anton, Barlow Condensed and Bowlby One. A line that is sung again stays in the same face. What was called Font mix up to 2.4 is now Wild mix. Lyra Grotesk is the system's Helvetica Neue Bold, thickened with rounded corners. Glow controls the light around the edges. Film grain is off until its dial is raised. There are 14 backdrops, from Silk, Chrome and Lava to Stars, Rain, Ink and plain black, with dials for the dark center, scale, angle, color spread and a swell on each word. New one every song, on in a new installation, gives each song its own backdrop and lets it seep in over the last one in about two and a half seconds. A song keeps its backdrop until Lyra quits, plain black is left out, and picking a backdrop by hand turns the option off. The interface is set in Inter and TASA Orbiter, both under the SIL Open Font License in Fonts. Without them it falls back to San Francisco.

Presets exported before this version stored style numbers from the old list, so they open with a different style.

## Songs without words

An instrumental, or a song whose lyrics can't be found, opens with its title. Then a visualizer takes over with a small label: the name of the song for ten seconds, and why there are no words for as long as it plays. Until it is known whether the next song has words, whatever is on stays on, so two instrumentals melt straight into each other. Overlay has no visualizer, only the label, and that leaves after ten seconds.

Each of the 12 is a file of its own in Source/Visuals and becomes a library of its own. Music.h says what they know about the music, Drawing.h draws what they describe: a picture, particles, or a liquid that is carried along. Hearing.swift takes the player's sound through a process tap and Beat.swift looks at it 250 times a second and finds the bands, kicks and claps, always looking back and never ahead. It stays as far behind as the headphones do. A pause is heard as silence, before the player reports it: the picture lets go of the beat, drifts and breathes by itself, and the first sound takes it back. Listening ends after a pause of three minutes. Without permission the picture breathes by itself. Visuals.swift lists them; an id is for life, and 8 is gone.

## Languages

Lyra finds the language by itself. Japanese, Chinese and Thai are cut into words, Arabic, Persian and Hebrew run from right to left, and joined scripts move as whole words. Azerbaijani is recognised by its letter ə. Letters the chosen typeface lacks come from a heavy face of the same character, set to the same size.

The first time the Studio opens, Lyra offers one 65 MB download of matching fonts for Japanese, Chinese, Korean, Arabic, Hebrew, Thai and Indian languages. They come from Google's font collection on GitHub at one fixed revision, all under the SIL Open Font License, and each file is checked before it is kept. They are stored in ~/Library/Application Support/Lyra/Fonts and only Lyra uses them. Without them Lyra uses the fonts macOS has. Download or remove them in the Look tab, in Medium or Pro.

## Source

Menu.swift holds the menu bar panel and windows. Lyrics.swift finds lyrics, Sync.swift reads the files and follows the player, Words.swift knows languages, Score.swift holds word timing and Feel.swift the mood of a song. Motion.swift holds the choreography. Type.swift turns font outlines into distance fields, Faces.swift picks a face for every script and FontPack.swift downloads the optional ones. Colors.swift reads covers and holds the themes, Backdrops.swift lists the backdrops, Level.swift decides what each level shows. Stage.metal and Render.swift draw. What changed in a version is written in Release/News.json.

## Review

bash test.sh runs timing and matching checks. The copy that dev.sh builds accepts --check for windowless rendering, with --colors, --backdrops, --turn, --levels, --languages, --fontpack, --flow, --sheet, --surface, --fonts, --timing, --movie or --album to run one part and --out for the folder. --visuals with rules, pause, labels, change or a number checks the visualizers. --visuals hear --aloud compares the listener with the file and can be heard on the speakers. --sync plays a recording, which can be heard too, with a browser's position errors, and prints how far the words are off; start it from a terminal that may record system audio. --modal shows a small wallpaper in the corner for a few seconds and makes sure messages don't stop it. --measure alone opens Studio and prints real presentation intervals.

Physical monitor changes, Spaces, Mission Control, sleep and wake, long sessions and gaming overhead remain unverified. Lyra has no distribution certificate or notarization.
