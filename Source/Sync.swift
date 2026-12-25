import AVFoundation
import MetalKit
import SwiftUI

// Settings and imported lyrics live with the user, so the app runs from anywhere. Vega goes by the name Lyra had inside
// macOS: that is what lets Lyra update into it and keeps its permissions. A build with another name stays out of these.
let family = "studio.lyra.desktop"
let root = URL.applicationSupportDirectory.appendingPathComponent(
  [nil, family, "studio.lyra.vega", "studio.lyra.vegadev"].contains(Bundle.main.bundleIdentifier) ? "Vega" : "Vega Test")
let lib: URL = {
  let u = root.appendingPathComponent("Library")
  try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
  return u
}()
struct Line {
  var t: Double, words: [String], times: [Double]
  var tight = [Bool]()  // which words follow the last one without a space
  var end: Double?  // when the singing stops, if the file says so
  var text: String { words.joined(separator: " ") }
}
// A line as it comes out of a file: its text, and the moments known for some of its characters.
struct Row {
  var t: Double, text = "", marks = [(at: Int, t: Double)](), end: Double? = nil
}
func seconds(_ s: String) -> Double? {
  var sum = 0.0
  for part in s.trimmingCharacters(in: CharacterSet(charactersIn: "s ")).split(separator: ":") {
    guard let v = Double(part) else { return nil }
    sum = sum * 60 + v
  }
  return s.isEmpty ? nil : sum
}
// Any kind of timed lyrics: LRC with or without word tags, LRCLIB's lyricsfile, or TTML.
func parse(_ s: String) -> [Line] {
  let head = s.prefix(400).drop { $0.isWhitespace || $0 == "\u{FEFF}" }
  if head.hasPrefix("<") { return staged(ttml(s)) }
  if head.hasPrefix("version:") { return staged(lyricsfile(s)) }
  return staged(lrc(s))
}
private let credit =
  /^\s*(作词|作詞|作曲|编曲|編曲|词|詞|曲|制作人|製作人|监制|監製|混音|母带|母帶|录音|錄音|和声|和聲|吉他|贝斯|鼓|出品|发行|發行|作词作曲|作詞作曲|작사|작곡|편곡|lyrics by|lyricist|written by|composed by|composer|arranged by|produced by|producer)\s*[:：]/.ignoresCase()
// Turns rows into lines of words, each with its own time where the file has one.
private func staged(_ all: [Row]) -> [Line] {
  var rows = [Row]()
  for var r in all.sorted(by: { $0.t < $1.t }) {
    if r.text.utf8.count < 200, r.text.contains(":") || r.text.contains("："), r.text.prefixMatch(of: credit) != nil { continue }
    // Notes and dots stand for music. An empty line means the same and is understood later.
    if !r.text.contains(where: sounded) { (r.text, r.marks) = ("", []) }
    rows.append(r)
  }
  let language = tongue(rows.map(\.text).joined(separator: "\n"))
  // Some files tag every word but leave the spaces out.
  let tagged = rows.filter { $0.marks.count > 2 }
  let bare = !tagged.isEmpty && !tagged.contains { $0.text.contains(" ") }
    && Script.of(tagged[0].text)?.spaced == true
  var out = [Line]()
  for var r in rows {
    if bare, r.marks.count > 1 {
      let cuts = r.marks.map(\.at) + [r.text.count]
      let c = Array(r.text)
      var text = String(c[0..<cuts[0]])
      for k in r.marks.indices {
        if !text.isEmpty { text += " " }
        r.marks[k].at = text.count
        text += String(c[cuts[k]..<cuts[k + 1]])
      }
      r.text = text
    }
    // A second line at the same moment is a translation, a transcription or a backing voice.
    if let last = out.last, abs(last.t - r.t) < 0.02 {
      if !last.words.isEmpty { continue }
      out.removeLast()
    }
    let cut = pieces(r.text, language)
    var line = Line(t: r.t, words: cut.map(\.text), times: [], tight: cut.map(\.tight), end: r.end)
    // One tag for a whole line says nothing about its words.
    if r.marks.count > 1 || !r.marks.isEmpty && cut.count < 3 {
      let clock = spread(r)
      line.times = cut.map { clock[$0.at] }
    }
    out.append(line)
  }
  // Some word times were made by a machine that lost its place: a dozen words in a third of a
  // second. Nobody sings that fast. Drop those lines, and all of them when they are not rare.
  let timed = out.indices.filter { out[$0].times.count > 2 }
  let broken = timed.filter { n in
    let l = out[n]
    let sung = l.words.dropLast().reduce(0) { $0 + beats($1, language) }
    return sung / max(0.01, l.times.last! - l.times[0]) > 11
  }
  let hopeless = Double(broken.count) > 0.12 * Double(timed.count)
  for n in hopeless ? Array(out.indices) : broken {
    out[n].times = []
    out[n].end = nil
  }
  return out
}
// A time for every character: known ones as given, the rest evenly in between.
private func spread(_ r: Row) -> [Double] {
  let n = r.text.count
  let c = Array(r.text)
  // A time belongs to the letter after it, not to a space in between.
  var marks = r.marks.map { m in (at: c[min(m.at, n)...].firstIndex { !$0.isWhitespace } ?? n, t: m.t) }
    .filter { $0.at < n }.sorted { $0.at < $1.at }
  if marks.first?.at != 0 { marks.insert((0, min(r.t, marks.first?.t ?? r.t)), at: 0) }
  let last = marks.last!
  let stop = max(last.t + 0.05, min(r.end ?? .infinity, last.t + 0.075 * Double(n - last.at)))
  marks.append((n, stop))
  var out = [Double]()
  for (a, b) in zip(marks, marks.dropFirst()) where b.at > a.at {
    // A tag that runs backwards is a typing error. Hold the time instead.
    let t = max(a.t, out.last ?? -.infinity)
    for k in 0..<b.at - a.at { out.append(t + max(0, b.t - t) * Double(k) / Double(b.at - a.at)) }
  }
  return out
}
// Reads "12:34.56" up to the closing bracket. Written out because it runs on thousands of lines.
private func stamp(_ s: Substring.UTF8View, _ close: UInt8) -> (Double, Substring.UTF8View.Index)? {
  var parts = [0.0]
  var scale = 0.0  // set once inside the fraction
  var digits = 0
  var i = s.startIndex
  while i < s.endIndex {
    let c = s[i]
    if c >= 48, c <= 57 {
      digits += 1
      if scale > 0 {
        parts[parts.count - 1] += Double(c - 48) * scale
        scale /= 10
      } else {
        parts[parts.count - 1] = parts[parts.count - 1] * 10 + Double(c - 48)
      }
    } else if digits == 0 || scale > 0 && c != close {
      return nil
    } else if c == 58, parts.count == 1 {
      parts.append(0)
      digits = 0
    } else if c == 46 || c == 58, parts.count == 2 {
      scale = 0.1
    } else if c == close, parts.count == 2 {
      return (parts[0] * 60 + parts[1], s.index(after: i))
    } else {
      return nil
    }
    i = s.index(after: i)
  }
  return nil
}
private func lrc(_ s: String) -> [Row] {
  var out = [Row]()
  var offset = 0.0
  for line in s.split(whereSeparator: \.isNewline) {
    if line.hasPrefix("[offset:") {
      offset = (Double(line.dropFirst(8).prefix { $0 != "]" }.trimmingCharacters(in: .whitespaces)) ?? 0) / 1000
      continue
    }
    var rest = line.drop { $0 == " " || $0 == "\u{FEFF}" }
    var starts = [Double]()
    while rest.first == "[", let (t, end) = stamp(rest.dropFirst().utf8, 93) {
      starts.append(t)
      rest = rest[end...]
      // Spaces between two time tags mean nothing.
      let next = rest.drop { $0 == " " }
      if next.first == "[" { rest = next }
    }
    guard let first = starts.first else { continue }
    var row = Row(t: 0)
    if rest.utf8.contains(60) {
      while let open = rest.firstIndex(of: "<") {
        row.text += String(rest[..<open])
        rest = rest[rest.index(after: open)...]
        if let (t, end) = stamp(rest.utf8, 62) {
          if row.marks.isEmpty { row.text = String(row.text.drop { $0.isWhitespace }) }
          row.marks.append((row.text.count, t))
          rest = rest[end...]
        } else {
          row.text += "<"
        }
      }
    }
    row.text += String(rest)
    // A tag with nothing after it says when the last word ends.
    if let m = row.marks.last, m.at >= row.text.trimmingCharacters(in: .whitespaces).count {
      row.end = m.t
      row.marks.removeLast()
    }
    for t in starts {
      var r = row
      r.t = t - offset
      r.end = row.end.map { $0 + t - first - offset }
      r.marks = row.marks.map { ($0.at, $0.t + t - first - offset) }
      out.append(r)
    }
  }
  return out
}
// The part of YAML that LRCLIB writes.
private func lyricsfile(_ s: String) -> [Row] {
  func scalar(_ v: Substring) -> String {
    guard v.count > 1, let q = v.first, q == v.last, q == "'" || q == "\"" else { return String(v) }
    let inner = String(v.dropFirst().dropLast())
    if q == "'" { return inner.replacingOccurrences(of: "''", with: "'") }
    return (try? JSONDecoder().decode(String.self, from: Data(v.utf8))) ?? inner
  }
  struct Entry { var text = "", start: Double?, end: Double? }
  var out = [Row]()
  var line = Entry()
  var words = [Entry]()
  var open = false
  func close() {
    defer { (line, words) = (Entry(), []) }
    guard open, let start = line.start ?? words.first?.start else { return }
    var row = Row(t: start, text: line.text, end: line.end)
    let sung = words.filter { $0.start != nil && !$0.text.isEmpty }
    let joined = sung.map(\.text).joined()
    func bare(_ s: String) -> String { s.filter { !$0.isWhitespace } }
    if !sung.isEmpty {
      if bare(joined) == bare(line.text) {
        // The line has the spacing, the words have the times.
        let place = line.text.enumerated().filter { !$0.element.isWhitespace }.map(\.offset)
        var n = 0
        for w in sung {
          if n < place.count { row.marks.append((place[n], w.start!)) }
          n += bare(w.text).count
        }
      } else {
        row.text = ""
        for w in sung {
          row.marks.append((row.text.count, w.start!))
          row.text += w.text
        }
      }
      row.end = sung.last?.end ?? line.end
    }
    out.append(row)
  }
  var inside = false
  for raw in s.split(whereSeparator: \.isNewline) {
    if !inside {
      inside = raw.hasPrefix("lines:")
      continue
    }
    guard let c = raw.first, c == " " || c == "-" else { break }
    var body = raw.drop { $0 == " " }
    var depth = raw.count - body.count
    if body.hasPrefix("- ") {
      if depth == 0 {
        close()
        open = true
      } else {
        words.append(Entry())
      }
      body = body.dropFirst(2).drop { $0 == " " }
      depth += 2
    }
    guard let colon = body.firstIndex(of: ":") else { continue }
    let value = body[body.index(after: colon)...].drop { $0 == " " }
    func set(_ e: inout Entry) {
      switch body[..<colon] {
      case "text": e.text = scalar(value)
      case "start_ms": e.start = Double(value).map { $0 / 1000 }
      case "end_ms": e.end = Double(value).map { $0 / 1000 }
      default: break
      }
    }
    if depth <= 2 { set(&line) } else if !words.isEmpty { set(&words[words.count - 1]) }
  }
  close()
  return out
}
// Timed Text, as word-by-word lyric editors save it.
private func ttml(_ s: String) -> [Row] {
  final class Reader: NSObject, XMLParserDelegate {
    var rows = [Row](), row: Row?
    var skipping = 0  // inside a translation, a transcription or a backing voice
    func parser(_ p: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
      if skipping > 0 {
        skipping += 1
      } else if name == "p" || name.hasSuffix(":p") {
        if let t = a["begin"].flatMap(seconds) { row = Row(t: t, end: a["end"].flatMap(seconds)) }
      } else if row != nil {
        if a["ttm:role"] != nil {
          skipping = 1
        } else if let t = a["begin"].flatMap(seconds) {
          row!.marks.append((row!.text.count, t))
        } else if name == "br" {
          row!.text += " "
        }
      }
    }
    func parser(_ p: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
      if skipping > 0 {
        skipping -= 1
      } else if name == "p" || name.hasSuffix(":p"), let r = row {
        rows.append(r)
        row = nil
      }
    }
    func parser(_ p: XMLParser, foundCharacters s: String) {
      if skipping == 0, row != nil { row!.text += s.contains(where: \.isNewline) && !s.contains(where: sounded) ? "" : s }
    }
  }
  let reader = Reader()
  let x = XMLParser(data: Data(s.utf8))
  x.delegate = reader
  _ = x.parse()
  return reader.rows
}
struct Track: Codable {
  var name: String, artist: String, album: String, source: String, time: Double, playing: Bool,
    rate: Double = 1
  var cover: String?
  var length: Double?  // seconds
  var at: Double?  // when the player gave this position, on the clock every app shares
  var uri: String?  // Spotify's own name for the song, or the video on YouTube
  var raw: [String]?  // a video's title and channel as they are
  var music: Bool?  // false for a video that is not a song
  var app: String?, pid: Int32?  // the browser, and the process that makes its sound
  // Whose lyrics are looked up without asking: titles that are real names of songs.
  var known: Bool { ["Spotify", "Music"].contains(source) || source == "YouTube" && music == true }
  var id: String { artist + " - " + name }
}
// The song's own clock. Players answer a few times a second and not always truthfully: Spotify
// stands still for the last second of a song, goes silent between two songs, or names the next one
// while still giving the last one's position. Following every answer made the words shake there.
struct Playhead {
  private(set) var song: Track?
  private var at = 0.0, lag = 0.0, held = false
  private var raw = -1.0, rawAt = -9.0  // the last answer as given
  private var doubt: Double?  // since when the answers have looked wrong
  private var ghost: (Double, Double)?  // the old song's position, still being reported for the new one
  private var starts = [Double]()  // when the song would have begun, by each of the last answers

  func time(_ now: Double) -> Double {
    guard let song else { return 0 }
    guard song.playing, !held else { return song.time }
    let d = now - at
    // A small correction is spread over half a second, so time never steps or runs backwards.
    return song.time + d * song.rate + lag * max(0, 1 - d / 0.6)
  }
  private mutating func wait(_ now: Double, _ limit: Double) -> Bool {
    if doubt == nil { doubt = now }
    return now - doubt! < limit
  }
  private mutating func adopt(_ next: Track?, _ now: Double, lag: Double = 0) {
    (song, at, self.lag, held, doubt) = (next, now, lag, false, nil)
    if lag == 0 { starts = [] }
  }
  mutating func hear(_ next: Track?, _ now: Double) {
    guard let old = song else {
      adopt(next, now)
      (raw, rawAt) = (next?.time ?? -1, now)
      return
    }
    let here = time(now)
    let ending = old.playing && old.length.map { here > $0 - 3 } ?? false
    guard var next else {
      if old.playing, wait(now, 1.6) { return }
      adopt(nil, now)
      return
    }
    let same = next.id == old.id && next.source == old.source && next.album == old.album
    if !same {
      if old.playing, !next.playing, wait(now, 1.2) { return }
      ghost = nil
      (raw, rawAt) = (next.time, now)
      if old.playing && here > 6 && abs(next.time - here) < 2 || next.length.map({ next.time > $0 }) == true {
        ghost = (next.time, now)
        next.time = 0
      }
      adopt(next, now)
      return
    }
    if let g = ghost {
      let stuck = abs(next.time - g.0) < 0.05 || abs(next.time - g.0 - (now - g.1)) < 1
      if stuck, now - g.1 < 4 { return }
      ghost = nil
    }
    if next.playing, old.playing {
      if abs(next.time - raw) < 0.01, now - rawAt > 0.15 {
        // Standing still. At the end the music plays on, so do the words; elsewhere it is loading.
        if !ending, !held { (song!.time, lag, held) = (here, 0, true) }
        return
      }
      // Back at the start: another round of the same song, once a second answer agrees.
      if ending, next.time < 2, doubt == nil {
        doubt = now
        return
      }
    } else if ending, !next.playing, wait(now, 1.2) {
      return
    }
    (raw, rawAt) = (next.time, now)
    var off = next.time - here
    if abs(off) < 0.4 {
      // One answer can be late by a few frames. The middle one of several is right.
      if next.playing, old.playing, next.rate == old.rate, !held {
        starts = starts.suffix(6) + [now * next.rate - next.time]
        next.time = now * next.rate - starts.sorted()[starts.count / 2]
        off = next.time - here
      }
      if next.playing == old.playing, next.rate == old.rate, !held, abs(off) < 0.012 {
        doubt = nil
        return
      }
      if next.playing {
        adopt(next, now, lag: -off)
      } else {
        next.time = here
        adopt(next, now)
      }
    } else {
      adopt(next, now)
    }
  }
}
// The helper answers a few times a second, and a cover can be half a megabyte. It goes along with the first answers
// about a song and then only now and then, in case it was missed; the app keeps what it has in between.
struct Postman {
  private var last = "", sent = 0
  mutating func pack(_ heard: Track?) -> Track? {
    guard var t = heard else {
      (last, sent) = ("", 0)
      return nil
    }
    let key = [t.source, t.id, t.album, t.uri ?? "", "\(t.cover?.utf8.count ?? 0)", String(t.cover?.suffix(48) ?? "")].joined(separator: "\n")
    if key != last { (last, sent) = (key, 0) }
    sent += 1
    if sent > 4, sent % 20 != 0 { t.cover = nil }
    return t
  }
}
private var coverID = ""
private var lastFetch = 0.0
private var hasArt = false
// Compiling a script costs far more than running it, so each one is compiled once.
private var scripts = [String: NSAppleScript]()
private func script(_ source: String) -> NSAppleScript? {
  if let s = scripts[source] { return s }
  let s = NSAppleScript(source: source)
  scripts[source] = s
  return s
}
func detect(_ chrome: Bool, tube: Track? = nil) -> Track? {
  // macOS names the player that was started last. A song there wins, even over a Spotify that says
  // it is playing while it is stuck; any other video waits its turn.
  if let tube, tube.playing, tube.music != false { return tube }
  var paused: Track?
  for (id, app) in [
    ("com.spotify.client", "Spotify"), ("com.apple.Music", "Music"),
    ("com.google.Chrome", "Google Chrome"),
  ] {
    let web = app == "Google Chrome"
    if web && !chrome || NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    {
      continue
    }
    let js =
      #"JSON.stringify(Array.from(document.querySelectorAll('audio,video')).filter(v=>v.currentTime>0).sort((a,b)=>a.paused-b.paused).map(v=>[navigator.mediaSession.metadata?.title||document.title,navigator.mediaSession.metadata?.artist||'',navigator.mediaSession.metadata?.album||'',v.currentTime,!v.paused,v.playbackRate])[0]||[])"#
    let body =
      web
      ? "return execute active tab of front window javascript \"" + js + "\""
      : "if player state is stopped then return\nreturn {name of current track, artist of current track, album of current track, (player state is playing), duration of current track, " + (app == "Spotify" ? "id of current track" : "\"\"") + ", player position}"
    var err: NSDictionary?
    let asked = CACurrentMediaTime()
    guard
      let a = script("tell application \"" + app + "\"\n" + body + "\nend tell")?
        .executeAndReturnError(&err)
    else { continue }
    // The position is asked for last, so it was true just before the answer came. What follows here,
    // such as fetching a cover, takes time that must not count.
    let heard = CACurrentMediaTime()
    let told = web ? (asked + heard) / 2 : heard
    var tr: Track
    if web {
      guard let d = a.stringValue?.data(using: .utf8),
        let b = try? JSONSerialization.jsonObject(with: d) as? [Any], b.count == 6,
        let t = b[3] as? Double
      else { continue }
      tr = Track(
        name: b[0] as? String ?? "", artist: b[1] as? String ?? "", album: b[2] as? String ?? "",
        source: app, time: t, playing: b[4] as? Bool ?? false, rate: b[5] as? Double ?? 1)
    } else {
      guard a.numberOfItems == 7 else { continue }
      tr = Track(
        name: a.atIndex(1)?.stringValue ?? "", artist: a.atIndex(2)?.stringValue ?? "",
        album: a.atIndex(3)?.stringValue ?? "", source: app, time: a.atIndex(7)?.doubleValue ?? 0,
        playing: a.atIndex(4)?.booleanValue ?? false)
      // Spotify reports milliseconds, Music reports seconds.
      if let d = a.atIndex(5)?.doubleValue, d > 0 { tr.length = app == "Spotify" ? d / 1000 : d }
      if let id = a.atIndex(6)?.stringValue, !id.isEmpty { tr.uri = id }
    }
    tr.at = told
    let key = [tr.source, tr.artist, tr.album, tr.name].joined(separator: "\u{1F}")
    let now = CACurrentMediaTime()
    if !web && (key != coverID || now - lastFetch > (hasArt ? 15 : 2)) {
      coverID = key
      lastFetch = now
      hasArt = false
      let prop =
        app == "Music" ? "raw data of artwork 1 of current track" : "artwork url of current track"
      if let item = script("tell application \"" + app + "\" to return " + prop)?
        .executeAndReturnError(&err)
      {
        if app == "Music" {
          tr.cover = "data:" + item.data.base64EncodedString()
        } else {
          tr.cover = item.stringValue
        }
      }
      hasArt = tr.cover?.isEmpty == false
    }
    if tr.playing { return tr }
    paused = tr
  }
  if paused == nil { coverID = "" }
  return tube ?? paused
}
struct Pulse { var bass = 0.0, hit = 0.0, voice = 0.0, power = 0.0 }
func analyze(_ url: URL) -> ([Pulse], Double) {
  guard let f = try? AVAudioFile(forReading: url),
    let b = AVAudioPCMBuffer(
      pcmFormat: f.processingFormat,
      frameCapacity: AVAudioFrameCount(f.processingFormat.sampleRate / 50))
  else { return ([], 0) }
  var result = [Pulse]()
  var low = 0.0
  var mid = 0.0
  var last = 0.0
  let k = 1 - exp(-750 / f.processingFormat.sampleRate)
  while (try? f.read(into: b)) != nil && b.frameLength > 0 {
    let x = b.floatChannelData![0]
    var l = 0.0
    var h = 0.0
    var m = 0.0
    var p = 0.0
    for i in 0..<Int(b.frameLength) {
      let v = Double(x[i])
      low += k * (v - low)
      mid += min(1, k * 24) * (v - mid)
      l += abs(low)
      m += abs(mid - low)
      h += abs(v - mid)
      p += abs(v)
    }
    let n = Double(b.frameLength)
    let a = (h * 3 + l) / n
    result.append(
      Pulse(
        bass: min(1, l * 8 / n), hit: min(1, max(0, a - last) * 15), voice: min(1, m * 8 / n),
        power: min(1, p * 6 / n)))
    last = a
  }
  var best = 0.0
  var bpm = 0.0
  if result.count > 100 {
    for lag in 17...43 {
      var score = 0.0
      for i in lag..<result.count { score += result[i].hit * result[i - lag].hit }
      if score > best {
        best = score
        bpm = 3000 / Double(lag)
      }
    }
  }
  return (result, bpm)
}
