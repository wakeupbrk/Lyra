import AVFoundation
import SwiftUI

// The default with no artwork: red over gold on a warm dark ground.
let twilight = Cover(
  lead: LCH(0.645, 0.225, 30), support: LCH(0.77, 0.135, 78), card: LCH(0.925, 0.05, 82),
  glow: [LCH(0.13, 0.03, 45), LCH(0.65, 0.125, 66), LCH(0.63, 0.21, 31), LCH(0.79, 0.105, 68)])
struct Lighting: Codable {
  var backdrop: Int?
  var rotate: Bool? = true  // a new backdrop for every song; settings saved without it have it off
  // Optional, so settings saved before they existed still load. Defaults live in Backdrops.swift.
  var center: Double?, zoom: Double?, angle: Double?, mix: Double?, swell: Double?

  var speed = 0.55, vibrancy = 1.18, brightness = 0.92, blur = 0.52, opacity = 1.0
  var x = 0.0, y = 0.28, scale = 0.78
  var gaming = false  // before the power modes; still read from old settings
  var power: Int?  // see Power.swift
  var favorites = Set<Int>()
  var online: Bool?
  var output: Int?  // what the on/off switch turns on
  var level: Int?  // how many controls are shown, see Level.swift
  var follow: Bool?  // motion follows the song, see Feel.swift; on unless turned off
  var wireless: Bool?  // words wait for wireless headphones, see Speaker.swift; on unless turned off
  var fonts: Int?  // the language fonts: nil not asked yet, 1 no, 2 yes; see FontPack.swift
  var youtube: Bool?  // follow YouTube in the browser, see YouTube.swift; on unless turned off
  var nudges: [String: Double]?  // seconds the words come later, by song
  var vibes: [String: Int]?  // chosen by hand for one song, see Moods.swift
  var listen: Bool?  // line up the words by ear, see Listen.swift; off unless turned on
  var offered: Bool?  // the Vega Sync panel has been shown once
  var ears: [String: Double]?  // what listening found, by video and lyrics
  var visual: Int?  // for songs without words, see Visuals.swift: nil a new one every song, 0 none
  var shy: Bool?  // the window hides its controls while a song plays; on unless turned off
  var waves: Double?  // how much the words stir the backdrop, see Water.swift; half unless set
  var cursor: Bool?  // the backdrop follows the mouse, see Water.swift; off unless turned on
  var hear: Bool?  // visualizers listen to the player, see Beat.swift; unless set, the same as Vega Sync
}
// Colour state. Songs and themes cross-fade; dragging a control follows the hand at once.
final class Tint {
  struct Key: Equatable {
    var song = 0, act = 0, theme: String?, match: Bool?, mood: Int?, flip: Bool?, vibe: Vibe?
    var colors = [[Double]](), card: [Double]?, gain = 0.0
  }
  var cover = twilight, song = 0, key: Key?
  var from = twilight.tone(), to = twilight.tone(), start = 0.0, length = 1.6
  var plain = Inks()  // the target before support strength, which the colour wells show
  // The colour mix: its stops, and seconds of music heard since the song began. A jump in the song
  // or a pause never jumps the colours.
  var stops = [Tone](), heard = 0.0, last: Double?
}
extension Model {
  // Colours the user picked, as opposed to a theme or the album.
  var customInk: Bool { theme == nil && look.colors != Look().colors }
  var mixing: Bool { look.theme == colorMix }
  var theme: Theme? { look.theme.flatMap { n in themes.first { $0.name == n } } }
  // Whether the backdrop takes the lyric colours. Looks saved before themes keep the album glow.
  var matched: Bool { look.match ?? (theme != nil || mixing) }
  private func resolve() -> Tone {
    let own = reeling ? Showreel.all[onstage].theme.flatMap { n in themes.first { $0.name == n } } : nil
    let album = own?.tone ?? (reeling ? nil : wears(direction.id)) ?? tint.cover.tone(look.mood ?? 0).leaning(vibe)
    var tone = theme?.tone ?? album
    if customInk {
      func c(_ v: [Double]) -> RGB { RGB(clamp(v[0]), clamp(v[1]), clamp(v[2])) }
      let a = c(look.colors[0])
      let b = c(look.colors[1])
      let k = LCH(b)
      let root = LCH(RGB(album.glow[0]))
      tone.inks = Inks(
        main: a, second: b, card: look.card.map(c) ?? LCH(0.94, min(0.045, k.c * 0.5), k.h).rgb,
        paper: LCH(0.15, min(0.03, root.c), root.h).rgb)
      if matched { tone.glow = halo(a, b) }
    } else if look.flip == true {
      let i = tone.inks
      tone.inks = Inks(main: i.second, second: i.main, card: i.card, paper: i.paper)
    }
    if theme != nil && !matched { tone.glow = album.glow }
    tint.plain = tone.inks
    soften(&tone)
    tint.stops = mixing ? journey(tone, album) : []
    return tone
  }
  private func soften(_ tone: inout Tone) {
    tone.inks.second = blend(tone.inks.main, tone.inks.second, min(1, look.gain * 1.25))
  }
  // The mix starts in the album's own colours and travels around the wheel from there, back to them
  // and on. Every other song goes the other way round.
  private func journey(_ start: Tone, _ album: Tone) -> [Tone] {
    let hue = LCH(album.inks.main).h
    let near = wheel.indices.min {
      abs(turnBetween(LCH(wheel[$0].inks.main).h, hue)) < abs(turnBetween(LCH(wheel[$1].inks.main).h, hue))
    }!
    let way = tint.song % 2 == 0 ? 1 : wheel.count - 1
    return [start] + (1..<wheel.count).map { k in
      var t = wheel[(near + k * way) % wheel.count]
      if look.flip == true { t.inks = Inks(main: t.inks.second, second: t.inks.main, card: t.inks.card, paper: t.inks.paper) }
      if !matched { t.glow = album.glow }
      soften(&t)
      return t
    }
  }
  static let leg = 11.0  // seconds from one stop of the mix to the next
  private func goal(_ now: Double) -> Tone {
    guard !tint.stops.isEmpty else { return tint.to }
    var heard = tint.heard
    if reviewClock != nil {
      heard = reviewTime ?? 0
    } else {
      // Several stages ask in turn. A stage that was hidden for a while picks up where it left off.
      if let last = tint.last, now > last, active { tint.heard += min(0.1, now - last) }
      tint.last = max(now, tint.last ?? now)
      heard = tint.heard
    }
    let at = max(0, heard) / Self.leg
    let k = Int(at)
    return .mix(
      tint.stops[k % tint.stops.count], tint.stops[(k + 1) % tint.stops.count], smooth(at - Double(k)))
  }
  // Colours as they will be once any fade has finished.
  var tone: Tone {
    let l = look
    let key = Tint.Key(
      song: tint.song, act: reeling ? onstage : showreel && track == nil ? 100 + (directions.firstIndex { $0.id == direction.id } ?? 0) : 0, theme: l.theme, match: l.match, mood: l.mood, flip: l.flip, vibe: vibe,
      colors: l.colors, card: l.card, gain: l.gain)
    guard let old = tint.key, old != key else {
      if tint.key == nil {
        tint.key = key
        tint.to = resolve()
        tint.from = tint.to
      }
      return tint.to
    }
    let now = CACurrentMediaTime()
    let before = shown(now)  // asked first, because resolving lays out new stops
    let next = resolve()
    let song = old.song != key.song || old.act != key.act
    let choice = song || old.theme != l.theme || old.match != l.match || old.mood != l.mood
      || old.flip != l.flip || old.vibe != key.vibe
    if choice && (next != tint.to || !tint.stops.isEmpty || mixing) {
      tint.from = before
      if song || old.theme != l.theme { tint.heard = 0 }
      tint.length = song || old.vibe != key.vibe ? 1.6 : 0.45
      tint.start = now
      // Review sheets run on their own clock and want the finished colours.
      if reviewClock != nil && !song { tint.start = -10 }
    }
    tint.key = key
    tint.to = next
    return next
  }
  private func shown(_ now: Double) -> Tone {
    .mix(tint.from, goal(now), smooth((now - tint.start) / tint.length))
  }
  // Letters and backdrop share one clock, so they always change together. Both ends are finished
  // sets: picking inks from a half-faded palette would make hues jump on the way.
  func tone(_ now: Double) -> Tone {
    _ = tone
    return shown(now)
  }
  var target: Palette { tone.glow }
  func palette(_ now: Double) -> Palette { tone(now).glow }
  func adopt(_ cover: Cover) {
    _ = tone  // settle anything pending before the song changes
    tint.cover = cover
    tint.song += 1
    _ = tone
  }
  func sample(_ im: NSImage, _ source: String = "Album artwork") {
    let n = 96
    var bytes = [UInt8](repeating: 0, count: n * n * 4)
    let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
      guard
        let c = CGContext(
          data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
        let art = im.cgImage(forProposedRect: nil, context: nil, hints: nil)
      else { return false }
      c.interpolationQuality = .high
      c.draw(art, in: CGRect(x: 0, y: 0, width: n, height: n))
      return true
    }
    guard drawn, stride(from: 3, to: bytes.count, by: 4).contains(where: { bytes[$0] > 150 }) else {
      fallback()
      return
    }
    adopt(
      study(
        stride(from: 0, to: bytes.count, by: 4).map {
          RGB(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255
        }, n))
    coverImage = im
    artworkLabel = source
  }
  func fallback() {
    adopt(twilight)
    coverImage = nil
    artworkLabel = track == nil ? "Default palette" : "No artwork available"
  }
  func artwork(_ file: URL? = nil) {
    coverTask?.cancel()
    guard let tr = track else {
      fallback()
      return
    }
    coverImage = nil
    artworkLabel = "Loading artwork…"

    coverTask = Task { @MainActor in
      var data: Data?
      // The player often names a new song before it has the cover. Keep the colours until then
      // instead of flashing the default ones. A cover that arrives starts this over.
      if file == nil, tr.cover?.isEmpty != false, ["Spotify", "Music"].contains(tr.source) {
        try? await Task.sleep(for: .seconds(2.5))
      }
      if let file {
        let asset = AVURLAsset(url: file)
        if let items = try? await asset.load(.commonMetadata),
          let cover = items.first(where: { $0.commonKey == .commonKeyArtwork })
        {
          data = try? await cover.load(.dataValue)
        }
      } else if let ref = tr.cover, let u = URL(string: ref), u.scheme == "https",
        ["i.scdn.co", "image-cdn-ak.spotifycdn.com", "i.ytimg.com"].contains(u.host ?? "")
      {
        for attempt in 0..<3 {
          if Task.isCancelled { return }
          if attempt > 0 { try? await Task.sleep(for: .seconds(attempt)) }
          var req = URLRequest(url: u, timeoutInterval: 6)
          req.cachePolicy = .returnCacheDataElseLoad
          if let (bytes, response) = try? await URLSession.shared.data(for: req),
            let http = response as? HTTPURLResponse, http.statusCode == 200,
            bytes.count <= 16_000_000
          {
            data = bytes
            break
          }
        }
      } else if let ref = tr.cover, ref.hasPrefix("data:") {
        data = Data(base64Encoded: String(ref.dropFirst(5)))
      }
      guard !Task.isCancelled, track?.id == tr.id else { return }
      guard let data, let im = NSImage(data: data) else {
        fallback()
        return
      }
      sample(im, tr.source == "File" ? "Embedded cover" : tr.source + " cover")
    }
  }
}
