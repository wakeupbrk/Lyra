<div align="center">

<img src="screenshots/icon.png" width="112" alt="Lyra icon: red quote marks on a white tile">

# Lyra

**The words of your song, moving across your Mac.**

<a href="https://github.com/wakeupbrk/Lyra/releases/latest/download/Lyra.dmg"><img src="screenshots/download.svg" alt="Download Lyra for Mac" width="290"></a>

macOS 14 or later · Apple silicon and Intel · Free and open source

**Open the download → Drag Lyra into Applications → Open it there → Play a song**

[Styles](#22-ways-to-move) · [Backgrounds](#14-backgrounds) · [Visualizers](#12-visualizers) · [Controls](#controls) · [First launch help](#get-started)

<a href="https://cdn.jsdelivr.net/gh/wakeupbrk/Lyra@v2.5/demo/Lyra-demo.mp4"><img src="screenshots/demo.jpg" alt="Play the demo: lyrics moving across a real desktop, with sound" width="100%"></a>

**[▶ Watch the demo with sound](https://cdn.jsdelivr.net/gh/wakeupbrk/Lyra@v2.5/demo/Lyra-demo.mp4)** · a real desktop, 33 seconds

<sub>Song: “Waiting Takes Time” by [Josh Woodward](https://www.joshwoodward.com/song/WaitingTakesTime), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), shortened and faded.</sub>

</div>

## Get started

<img align="right" src="screenshots/panel.png" width="230" alt="Lyra's menu bar panel">

1. [Download the installer](https://github.com/wakeupbrk/Lyra/releases/latest/download/Lyra.dmg) and double-click **Lyra.dmg**.
2. Drag **Lyra** onto the **Applications** folder in the window. If you're replacing an older copy, quit it first.
3. Open **Lyra** from Applications and play something in **Spotify**, **Apple Music** or on **YouTube** in your browser.
4. macOS asks whether Lyra may control your music app or browser. Choose **Allow**. Lyra uses it to read the song name and the playback position.

Look for the **❞ quote mark** in your menu bar. Pick **Overlay**, **Cinema** or **Wallpaper** there and turn it on.

<details>
<summary><strong>Mac blocked the first launch?</strong></summary>

<br>

Lyra hasn't been notarized by Apple, so macOS warns you the first time. If you trust this download, try to open Lyra once, then go to **System Settings → Privacy & Security**, find Lyra and choose **Open Anyway**.

</details>

<details>
<summary><strong>No words on screen?</strong></summary>

<br>

- Check **System Settings → Privacy & Security → Automation** and allow Lyra to control Spotify, Music or your browser.
- Not every song has timed lyrics. In **Medium** or **Pro** you can add your own `.lrc` file with **Add lyrics…** in the Studio.
- Instrumentals and songs whose lyrics can't be found get a visualizer instead, with a small label that says why there are no words.

</details>

<br clear="right">

## Three places for your lyrics

| Mode | What it does |
|---|---|
| **Overlay** | Words float above your windows, with nothing behind them. Clicks go straight through. |
| **Cinema** | Fills the whole screen and hides the pointer. Click anywhere or press Esc to leave. |
| **Wallpaper** | Plays behind your windows and desktop icons, all day long. |

## YouTube

Play a song on YouTube in your browser and Lyra finds the words and follows along, through pauses and jumps too. Only music counts, so other videos stay quiet.

Music videos and lyric files often don't start at the same moment. **Lyra Sync** fixes that: it listens to the song for a moment and moves the words to where they are sung. Turning it on requests permission to record system audio, and it needs macOS 26.

## The Studio

![The Studio window with a live preview, lyric styles and colors](screenshots/studio.jpg)

Try styles, colors, fonts and backgrounds on a live preview. Choose how much you want to see:

- **Basic:** the essentials, hand-picked.
- **Medium:** every style, color and background.
- **Pro:** every control there is, down to camera keyframes.

The menu bar panel follows the same level, so a simple app gets a simple menu.

## 22 ways to move

![All 22 lyric styles](screenshots/styles.jpg)

Can't choose? **Smart mix** follows the song: ballads glide, rap snaps and the chorus hits harder. **Smart size** keeps quiet lines small and lets the chorus fill the screen. Two font mixes give every line another typeface: **Wild mix** has ten that look nothing alike, **Bold mix** has seven heavy ones. Smart mix, Smart size and Wild mix are on when you start.

## Lyrics in many languages

Japanese, Chinese, Korean, Arabic, Persian, Hebrew, Thai, Hindi, Azerbaijani, Russian and more. Each gets a bold typeface that matches, and Arabic, Persian and Hebrew run from right to left. The first time you open the Studio, Lyra offers a 65 MB download of matching fonts. Skip it and Lyra uses the ones on your Mac.

## 12 visualizers

![All 12 visualizers](screenshots/visualizers.jpg)

For instrumentals and songs whose lyrics can't be found: liquid metal, plucked strings, ink, sparks and more, in the colors of the cover. They move with the music when **Follow the beat** is on, which needs permission to record system audio and macOS 14.4. Without it they move calmly by themselves. The beat is found live, so it won't catch every hit. Each song gets its own, or pick one, or turn them off.

## 14 backgrounds

![All 14 backgrounds](screenshots/backgrounds.jpg)

Colors come from the album cover, or pick one of 16 themes. **Color mix** drifts smoothly from color to color while the song plays. With **New one every song**, the background melts into a different one whenever the song changes. It's on when you start.

## Easy on your Mac

<img align="right" src="screenshots/preferences.png" width="230" alt="Lyra's preferences">

Choose under **Preferences → Power** how hard Lyra works:

- **Auto** follows your battery, heat and graphics chip. It's the default, and right for most people.
- **Smooth** draws up to 120 frames per second.
- **Balanced** draws up to 60, and is lighter on the battery.
- **Saver** draws 30 with a softer picture, for gaming and older Macs.

Visualizers draw up to 60.

The real frame rate depends on your display and what else is running.

<br clear="right">

## Free and open source

Lyra is free: no daily limit, no codes, nothing to buy. The code is here under the [MIT license](LICENSE), so you can read it, change it and build your own. [BUILDING.md](BUILDING.md) explains how to build it and how it works inside. Found a problem or have an idea? [Open an issue](https://github.com/wakeupbrk/Lyra/issues).

## Controls

| Action | How |
|---|---|
| Open the panel | Click the quote mark in the menu bar |
| Lyrics on or off, from anywhere | **⌃ ⌥ ⌘ L** |
| Leave Cinema | Click the screen or press **Esc** |
| Change style, font, colors, background | The panel's **Lyrics** tab, or the Studio |
| Start with your Mac | **Preferences → Launch at login** |
| Quit | **Quit** in the panel (⌘Q while it's open) |

## Updates

Lyra checks for a new version once a day and asks before installing it. Under **Preferences → Update checks** (Medium and Pro) you can make that automatic or manual, and **Check for updates** at the top of the panel looks right away. After an update Lyra shows you what's new. Updates are signed, and Lyra refuses any that aren't.

After updating from 2.5 or earlier, macOS may ask for Lyra's permissions once more. Since 2.6 Lyra has a signature of its own, so macOS should remember them from then on.

## Privacy

- Lyra has no account, no ads and no tracking.
- To find lyrics it sends the song's title, artist, album and length to [LRCLIB](https://lrclib.net), a free lyrics database. If that has no word timing, Lyra looks in [AMLL TTML DB](https://github.com/amll-dev/amll-ttml-db), a public collection on GitHub: it searches a copy of the index on your Mac and downloads only the matching file. Turn off **Get lyrics automatically** to stop both.
- For a YouTube song it reads the video's page for the title, category and length. It also asks [SponsorBlock](https://sponsor.ajay.app/) which parts are not the song, and sends only the first four characters of a code made from the video's address. Turn off **Follow YouTube** in the Music tab (Medium and Pro) to stop this.
- **Lyra Sync** listens only to the browser that plays the song. The words are recognised on your Mac, and the sound is not saved and not sent anywhere.
- **Follow the beat** listens only to the player that plays the song, and only while a visualizer is on the screen. The sound is not saved and not sent anywhere.
- Album covers are loaded from your music service. Update checks fetch one small file from GitHub, and the optional language fonts come from Google's font collection there.
- Your settings stay on your Mac.

## Good to know

- Lyra is made and tested on an Apple silicon Mac. The Intel version is included but hasn't been tried on a real Intel Mac yet. If something looks off, please [open an issue](https://github.com/wakeupbrk/Lyra/issues).
- The pictures use Lyra's own sample words. The demo video plays a real song.
- Where the song starts in a music video comes from [SponsorBlock](https://sponsor.ajay.app/), used under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- YouTube was tried in Safari and Chrome. Edge, Brave, Arc, Vivaldi and Opera should work too but haven't been tested. Firefox isn't supported. **Lyra Sync** was tested with English songs only.
- Lyra isn't affiliated with Spotify, Apple, Google, LRCLIB or AMLL.

## Credits

Typefaces: [Inter](https://rsms.me/inter/), Anton, Archivo Black, Barlow Condensed, Bowlby One, Outfit, TASA Orbiter and Unbounded, all under the SIL Open Font License. Updates use [Sparkle](https://sparkle-project.org). Their licenses are in the [licenses](licenses) folder.

© 2026 wakeupbrk. Lyra's code is under the [MIT license](LICENSE). The typefaces, Sparkle and the demo song keep their own licenses.
