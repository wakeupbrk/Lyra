import CryptoKit
import Foundation

// Matching is kept free of app state so it can be tested on its own.
struct Sheet: Decodable {
  var trackName: String?, artistName: String?, duration: Double?, instrumental: Bool?
  var syncedLyrics: String?
  var plainLyrics: String? = nil  // only the words
  var filmed: Bool? = nil  // named after a video
  var lyricsfile: String? = nil  // LRCLIB's own format, often with a time for every word
}
// Letters that are not an accented form of another, but get typed as one: "Sənə" is often "Sene".
private let typed: [Character: String] = ["ə": "e", "ı": "i", "ł": "l", "ø": "o", "đ": "d", "ð": "d", "æ": "ae", "œ": "oe", "ß": "ss", "þ": "th"]
func plainTitle(_ s: String) -> String {
  var t = s.lowercased().folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
  if t.contains(where: { typed[$0] != nil }) { t = t.map { typed[$0] ?? String($0) }.joined() }
  // "Song (feat. X)", "Song [Remastered]" and "Song - 2011 Remaster" are all "song". Patterns are slow
  // and this runs on thousands of titles, so each is only tried where it could apply.
  if t.utf8.contains(where: { $0 == 40 || $0 == 91 }) {
    t = t.replacing(/[\(\[](?![^\)\]]*(taylor|acoustic|live|remix|sped|slowed))[^\)\]]*(feat|ft\.|with |from |remaster|version|edit|explicit|prod)[^\)\]]*[\)\]]/, with: "")
  }
  if t.utf8.contains(45) { t = t.replacing(/\s-\s.*(remaster|version|edit|mono|stereo).*$/, with: "") }
  if t.contains("ft.") || t.contains("feat.") { t = t.replacing(/\s(feat\.|ft\.) .*$/, with: "") }
  return String(t.filter { $0.isLetter || $0.isNumber })
}
func names(_ s: String) -> Set<String> {
  let low = s.lowercased()
  // Most names are one name.
  guard low.utf8.contains(where: { $0 == 44 || $0 == 38 || $0 == 59 })
    || low.split(whereSeparator: \.isWhitespace).contains(where: { ["x", "feat", "feat.", "ft", "ft.", "and", "with"].contains($0) })
  else {
    let one = plainTitle(low)
    return one.isEmpty ? [] : [one]
  }
  let parts = low.split(separator: #/,|&|;|\sx\s|\sfeat\.?\s|\sft\.?\s|\sand\s|\swith\s/#)
  return Set(parts.map { plainTitle(String($0)) }.filter { !$0.isEmpty })
}
// Whether two artist names could be one person spelled in different scripts, such as 米津玄師 and
// Kenshi Yonezu. Only ever used together with the title and the exact length.
private func foreign(_ a: String, _ b: String) -> Bool {
  guard let x = Script.of(a), let y = Script.of(b) else { return false }
  return x != y && !(x.wide && y.wide)
}
struct Pick {
  var lines: [Line]
  var worded: Bool  // most lines have real word times
}
private func worded(_ lines: [Line]) -> Bool {
  let sung = lines.filter { $0.words.count > 1 }
  return !sung.isEmpty && Double(sung.filter { $0.times.count == $0.words.count }.count) > 0.6 * Double(sung.count)
}
// When each line of a song starts, leaving out lines that come more than once.
private func cues(_ lines: [Line]) -> [String: Double] {
  var out = [String: Double]()
  var twice = Set<String>()
  for l in lines where !l.words.isEmpty {
    let key = String(String.UnicodeScalarView(l.words.joined().lowercased().unicodeScalars.filter { $0.properties.isAlphabetic }))
    if out.updateValue(l.t, forKey: key) != nil { twice.insert(key) }
  }
  return out.filter { !twice.contains($0.key) }
}
private func median(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
// How far a file is from what the others agree on, in seconds. Nil without enough lines to compare.
private func drift(_ lines: [Line], _ agreed: [String: Double]) -> Double? {
  let off = cues(lines).compactMap { k, t in agreed[k].map { abs(t - $0) } }
  return off.count < 3 ? nil : median(off)
}
private func agreement(_ all: [[Line]]) -> [String: Double] {
  var times = [String: [Double]]()
  for l in all { for (k, t) in cues(l) { times[k, default: []].append(t) } }
  return times.mapValues(median)
}
// The script most of a text is in. Japanese and Chinese share letters, so they count as one.
private func hand(_ s: String) -> Script? {
  var n = [Script: Int]()
  for u in s.unicodeScalars.prefix(1500) { if let k = Script.of(u) { n[k == .kana ? .han : k, default: 0] += k.wide ? 2 : 1 } }
  return n.max { $0.value < $1.value }?.key
}
// People upload the same song many times, and not all of them were careful. The best file fits the
// length, starts its lines when most others do, is complete, and has a time for every word.
func pickSheet(_ all: [Sheet], _ title: String, _ artist: String, _ length: Double?) -> Pick? {
  let want = plainTitle(title)
  let who = names(artist)
  var seen = Set<String>()
  var good = [(lines: [Line], off: Double)]()
  for s in all {
    guard plainTitle(s.trackName ?? "") == want else { continue }
    // A different length means a different recording, and its timing would drift.
    let off = length.flatMap { l in l > 0 ? abs((s.duration ?? .infinity) - l) : nil } ?? 0
    let name = s.artistName ?? ""
    guard !names(name).isDisjoint(with: who) || length != nil && off <= 1.5 && foreign(name, artist), off <= 4
    else { continue }
    for text in [s.lyricsfile, s.syncedLyrics].compactMap({ $0 }) where !text.isEmpty {
      // Copies of a file agree with each other for the wrong reason, so each counts once.
      guard seen.insert(text).inserted else { continue }
      let lines = parse(text)
      if lines.contains(where: { !$0.words.isEmpty }) { good.append((lines, off)) }
    }
  }
  guard !good.isEmpty else { return nil }
  let agreed = good.count > 2 ? agreement(good.map(\.lines)) : [:]
  let most = good.map { $0.lines.filter { !$0.words.isEmpty }.count }.max()!
  // Many songs also exist spelled out in Latin letters. The title says which one is the original,
  // and if it doesn't, most uploads do.
  let hands = good.map { hand($0.lines.map(\.text).joined()) }
  var votes = [Script: Int]()
  for case let h? in hands { votes[h, default: 0] += 1 }
  let native = hand(title).flatMap { $0 != .latin && votes[$0] != nil ? $0 : nil } ?? votes.max { $0.value < $1.value }?.key
  func cost(_ g: (lines: [Line], off: Double), _ h: Script?) -> Double {
    let full = Double(g.lines.filter { !$0.words.isEmpty }.count) / Double(most)
    return g.off * 0.15 + 2 * (drift(g.lines, agreed) ?? (agreed.isEmpty ? 0 : 0.6)) + 2 * (1 - full)
      + (worded(g.lines) ? 0 : 1) + (h == native ? 0 : 3)
  }
  let best = zip(good, hands).map { ($0.lines, cost($0, $1)) }.min { $0.1 < $1.1 }!.0
  return Pick(lines: best, worded: worded(best))
}
enum Found { case lyrics([Line], String), words(String), instrumental, none, offline }

private func fetch(_ url: URL) async throws -> Data? {
  var r = URLRequest(url: url, timeoutInterval: 12)
  r.setValue("Lyra/\(version) (macOS)", forHTTPHeaderField: "User-Agent")
  let (data, reply) = try await URLSession.shared.data(for: r)
  let code = (reply as? HTTPURLResponse)?.statusCode ?? 0
  if code == 404 { return nil }
  guard code == 200 else { throw URLError(.badServerResponse) }
  return data
}
private func ask(_ path: String, _ items: [(String, String)]) async throws -> Data? {
  var c = URLComponents(string: "https://lrclib.net/api/" + path)!
  c.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) }
  // URLComponents leaves a plus sign alone, but servers read it as a space.
  c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
  return try await fetch(c.url!)
}
// The title as people type it into a search box.
func shortTitle(_ s: String) -> String {
  var t = s.replacing(/\s*[\(\[][^\)\]]*[\)\]]/, with: "")
  t = t.replacing(/\s-\s.*$/, with: "").replacing(/\s(feat\.|ft\.) .*$/.ignoresCase(), with: "")
  t = t.trimmingCharacters(in: .whitespaces)
  return t.isEmpty ? s : t
}
func findLyrics(_ title: String, _ artist: String, _ album: String, _ length: Double?, _ spotify: String? = nil, video: [Gap]? = nil) async -> Found {
  let gaps = video ?? []
  // How long the song itself is.
  let span = length.map { $0 - gaps.reduce(0) { $0 + $1.length } }
  @Sendable func search(_ items: [(String, String)]) async throws -> [Sheet] {
    guard let data = try await ask("search", items) else { return [] }
    return (try? JSONDecoder().decode([Sheet].self, from: data)) ?? []
  }
  @Sendable func exact() async throws -> Sheet? {
    guard let span, span > 0 else { return nil }
    let q = [("track_name", title), ("artist_name", artist), ("album_name", album), ("duration", String(Int(span.rounded())))]
    return try await ask("get", q).flatMap { try? JSONDecoder().decode(Sheet.self, from: $0) }
  }
  var pool = [Sheet]()
  var sure = true  // whether the words are known to start when the video sings them
  func choose() -> Pick? {
    guard video != nil else { return pickSheet(pool, title, artist, length) }
    let v = pickVideo(pool, title, artist, length, gaps)
    sure = v?.sure ?? true
    return v?.pick
  }
  func byEar() -> Pick? {
    // The video's whole length first: then nothing needs to move.
    if let p = pickSheet(respelled(pool, title, artist, length), title, artist, length) { return p }
    return gaps.isEmpty ? nil
      : pickSheet(respelled(pool, title, artist, span), title, artist, span).map { Pick(lines: spread($0.lines, gaps), worded: $0.worded) }
  }
  var failed = 0
  var instrumental = false
  async let one = exact()
  async let many = search([("track_name", title), ("artist_name", artist)])
  // Files made for the video carry its whole name, which only the search box finds.
  async let more = video != nil ? search([("q", artist + " " + shortTitle(title))]) : []
  do {
    if let s = try await one {
      instrumental = s.instrumental == true
      pool.append(s)
    }
  } catch { failed += 1 }
  do { pool += try await many } catch { failed += 1 }
  if let found = try? await more { pool += found }
  // Some songs are marked as instrumental by mistake. Somebody else having the words settles it, and
  // whoever is called Cheb or Cheikha sings.
  if instrumental, titled(artist) || pickWords(pool, title, artist, length) != nil || choose() != nil {
    instrumental = false
  }
  var best = choose()
  // Not found under that name: try the plain title, then the search box, then any artist, which
  // finds names written in another script.
  let short = shortTitle(title)
  let lead = artist.split(separator: /,|&|;|\sfeat\.?\s/).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? artist
  var tries = [[("q", short + " " + lead)], [("track_name", short)]]
  if short != title || lead != artist { tries.insert([("track_name", short), ("artist_name", lead)], at: 0) }
  // Azerbaijani songs are often listed without their ə, which the library does not see through.
  if title.allSatisfy(\.isASCII), short.contains(where: { "eE".contains($0) }) {
    tries.append([("track_name", String(short.map { $0 == "e" ? "ə" : $0 == "E" ? "Ə" : $0 }))])
  }
  tries.append([("q", lead)])
  for q in tries where best == nil && failed < 2 && !instrumental {
    if Task.isCancelled { return .none }
    do {
      pool += try await search(q)
      best = choose()
    } catch { failed += 1 }
  }
  // Written another way: ask for the singer with one word of the title at a time, and go by sound.
  if best == nil { best = byEar() }
  if best == nil, failed < 2, !instrumental {
    let name = lead.replacing(/^(cheb|cheba|chab|chaba|cheikh|cheikha)\s+/.ignoresCase(), with: "")
    let telling = short.split { !$0.isLetter && !$0.isNumber && !"'’".contains($0) }.map(String.init).filter { $0.count > 2 }
      .sorted { $0.count > $1.count }.prefix(3)
    for w in telling where best == nil && failed < 2 {
      if Task.isCancelled { return .none }
      do {
        pool += try await search([("q", name + " " + w)])
        best = byEar()
      } catch { failed += 1 }
    }
  }
  if Task.isCancelled { return .none }
  if best?.worded != true, !instrumental,
    let lines = await WordBook.shared.find(title, artist, span, spotify, like: best?.lines, slide: video != nil)
  {
    if best == nil, video != nil { return .lyrics(spread(lines, gaps), "AMLL" + (gaps.isEmpty ? unsure : "")) }
    return .lyrics(lines, "AMLL" + (sure ? "" : unsure))
  }
  if let best { return .lyrics(best.lines, "LRCLIB" + (sure ? "" : unsure)) }
  if !instrumental, let text = pickWords(pool, title, artist, length) { return .words(text) }
  return instrumental ? .instrumental : failed > 0 ? .offline : .none
}

private let unsure = ", may start early or late"
// A part of a video that is not the song: a film before it, credits after it.
struct Gap: Equatable {
  var from: Double, to: Double
  var agreed = true  // somebody besides the one who marked it says it is right
  var length: Double { to - from }
  // Marks made by different people can overlap.
  static func joined(_ all: [Gap]) -> [Gap] {
    all.filter { $0.length > 0 }.sorted { $0.from < $1.from }.reduce(into: []) { out, g in
      if let last = out.last, g.from <= last.to + 0.3 { (out[out.count - 1].to, out[out.count - 1].agreed) = (max(last.to, g.to), last.agreed || g.agreed) } else { out.append(g) }
    }
  }
}
private func later(_ lines: [Line], _ by: Double) -> [Line] {
  lines.map { l in
    var l = l
    (l.t, l.times, l.end) = (l.t + by, l.times.map { $0 + by }, l.end.map { $0 + by })
    return l
  }
}
// The song's own times, moved to where the video plays them.
func spread(_ lines: [Line], _ gaps: [Gap]) -> [Line] {
  guard !gaps.isEmpty else { return lines }
  func at(_ t: Double) -> Double { gaps.reduce(t) { $0 >= $1.from - 0.05 ? $0 + $1.length : $0 } }
  return lines.map { l in
    var l = l
    (l.t, l.times, l.end) = (at(l.t), l.times.map(at), l.end.map(at))
    return l
  }
}
// Files made for a video are called "Artist - Song (Official Video)". This gives them the name being
// looked for, and leaves out everything else.
func renamed(_ all: [Sheet], _ title: String, _ artist: String) -> [Sheet] {
  let want = plainTitle(shortTitle(title))
  let who = names(artist)
  let whole = plainTitle(title)
  return all.compactMap { s in
    guard let t = s.trackName, let a = s.artistName else { return nil }
    if plainTitle(t) != whole || names(a).isDisjoint(with: who) {
      guard songNames(t, a).contains(where: { plainTitle(shortTitle($0.title)) == want && !names($0.artist).isDisjoint(with: who) }),
        !["live", "remix", "acoustic", "karaoke", "cover", "slowed", "sped", "instrumental"].contains(where: {
          t.localizedCaseInsensitiveContains($0) != title.localizedCaseInsensitiveContains($0)
        })
      else { return nil }
    }
    var s = s
    (s.trackName, s.artistName, s.filmed) = (title, artist, soundsLikeSong(t, ""))
    return s
  }
}
// Files for one recording don't always agree on its timing. Each upload is a vote, and those that
// say something else than most are left out. For a video, one named after it counts for three.
func settled(_ all: [Sheet], filmed: Bool) -> [Sheet] {
  let mine = all.map { s in s.syncedLyrics.map { parse($0) } ?? [] }
  func near(_ a: [Line], _ b: [String: Double]) -> Bool? { drift(a, b).map { $0 < 0.7 } }
  let best = mine.filter { !$0.isEmpty }.map { l -> (cues: [String: Double], votes: Int) in
    let c = cues(l)
    return (c, zip(all, mine).reduce(0) { $0 + (near($1.1, c) == true ? filmed && $1.0.filmed == true ? 3 : 1 : 0) })
  }.max { $0.votes < $1.votes }
  guard let best else { return all }
  return zip(all, mine).filter { near($0.1, best.cues) != false }.map(\.0)
}
// How much later the first lines of one file come in another.
private func start(_ lines: [Line], in other: [Line]) -> Double? {
  let there = cues(other)
  let first = cues(lines).compactMap { k, t in there[k].map { (t, $0 - t) } }.sorted { $0.0 < $1.0 }.prefix(5)
  return first.count < 3 ? nil : median(first.map(\.1))
}
// How long the album version is, going by what most files say.
func usual(_ all: [Sheet]) -> Double? {
  let d = all.filter { $0.filmed != true }.compactMap(\.duration)
  func votes(_ x: Double) -> Int { d.filter { abs($0 - x) <= 1.5 }.count }
  return d.max { votes($0) < votes($1) }.flatMap { votes($0) > 2 ? $0 : nil }
}
// People also mark a quiet opening that belongs to the song. By ear, the marks others voted for were
// right, even where the length says otherwise. One without votes only counts if the video is nearer
// to the album version without that part.
func trusted(_ marks: [Gap], _ length: Double, _ all: [Sheet]) -> [Gap] {
  let agreed = marks.filter(\.agreed)
  guard agreed.count < marks.count, let album = usual(all) else { return marks }
  func off(_ g: [Gap]) -> Double { abs(length - g.reduce(0) { $0 + $1.length } - album) }
  return off(agreed) > 2.5 && off(marks) < off(agreed) ? marks : agreed
}
// The words of a video. Its files can't be trusted by their length alone: people upload the album's
// timing for it, although the video opens with a film. What is known about the parts that are not the
// song decides; without that, a video longer than the song is a guess.
func pickVideo(_ all: [Sheet], _ title: String, _ artist: String, _ length: Double?, _ marks: [Gap]) -> (pick: Pick, sure: Bool)? {
  let mine = renamed(all, title, artist)
  let gaps = length.map { trusted(marks, $0, mine) } ?? []
  guard let length, length > 0 else { return pickSheet(settled(mine, filmed: false), title, artist, nil).map { ($0, false) } }
  func close(_ s: Sheet, _ to: Double) -> Bool { abs((s.duration ?? .infinity) - to) <= 4 }
  let here = mine.filter { close($0, length) }
  let filmed = pickSheet(settled(here, filmed: true), title, artist, length)
  func moved(_ p: Pick) -> Pick { Pick(lines: spread(p.lines, gaps), worded: p.worded) }
  let span = length - gaps.reduce(0) { $0 + $1.length }
  let rest = mine.filter { !close($0, length) }
  if !gaps.isEmpty {
    if let p = pickSheet(settled(mine.filter { close($0, span) }, filmed: false), title, artist, span) {
      let out = moved(p)
      // The marks are set by hand and can be a second off. Files that were timed to the video itself
      // come that close to them, while copies of the album's timing are as far off as the film is long.
      let known = cues(out.lines)
      let off = gaps[0].from < 1 && gaps[0].length > 3
        ? here.compactMap { s -> Double? in
          let d = cues(parse(s.syncedLyrics ?? "")).compactMap { k, t in known[k].map { t - $0 } }
          return d.count < 5 ? nil : median(d)
        }.filter { abs($0) < 1.5 } : []
      return (off.isEmpty ? out : Pick(lines: later(out.lines, median(off)), worded: out.worded), true)
    }
    // The video has another cut of the song. A file that starts as much later as the video does was
    // made for it.
    let lead = gaps[0].from < 1 ? gaps[0].to : 0
    if let album = pickSheet(settled(rest, filmed: false), title, artist, nil) {
      let right = here.filter { s in s.syncedLyrics.flatMap { start(album.lines, in: parse($0)) }.map { abs($0 - lead) < 1.5 } ?? false }
      if let p = pickSheet(settled(right, filmed: true), title, artist, length) { return (p, true) }
      return (moved(album), false)
    }
    return filmed.map { ($0, false) }
  }
  guard let filmed else {
    let some = mine.filter { abs(($0.duration ?? .infinity) - length) <= 20 }
    return pickSheet(settled(some, filmed: false), title, artist, nil).map { ($0, false) }
  }
  // Most files are for a shorter recording and start at the same moment: probably a copy.
  let shorter = rest.filter { ($0.duration ?? 0) < length && start(filmed.lines, in: parse($0.syncedLyrics ?? "")).map { abs($0) < 0.7 } ?? false }
  return (filmed, shorter.count <= here.count || usual(mine).map { abs($0 - length) <= 2.5 } ?? false)
}
// How much later the lines of one file come than the same lines of another, if it is the same for
// nearly all of them.
func slide(_ lines: [Line], onto known: [Line]) -> Double? {
  let there = cues(known)
  let off = cues(lines).compactMap { k, t in there[k].map { $0 - t } }
  guard off.count > 4 else { return nil }
  let mid = median(off)
  return Double(off.filter { abs($0 - mid) < 0.5 }.count) > 0.8 * Double(off.count) ? mid : nil
}
// Which parts of a music video are not music, marked by people for the SponsorBlock extension. It is
// asked for all videos whose hashed name begins alike, so it doesn't learn which one is playing.
enum SponsorBlock {
  struct Entry: Decodable {
    struct Mark: Decodable { var category: String, segment: [Double], votes: Int?, videoDuration: Double? }
    var videoID: String, segments: [Mark]
  }
  static func read(_ data: Data, _ id: String, _ length: Double?) -> [Gap] {
    let all = (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    return Gap.joined(all.filter { $0.videoID == id }.flatMap(\.segments).compactMap { m in
      guard m.category == "music_offtopic", m.votes ?? 0 >= 0, m.segment.count == 2 else { return nil }
      // Marks for an earlier upload under the same address.
      if let d = m.videoDuration, d > 0, let length, abs(d - length) > 2.5 { return nil }
      return Gap(from: max(0, m.segment[0]), to: length.map { min($0, m.segment[1]) } ?? m.segment[1], agreed: m.votes ?? 0 > 0)
    })
  }
  static func gaps(_ uri: String?, _ length: Double?) async -> [Gap] {
    guard let id = uri?.split(separator: ":").last.map(String.init) else { return [] }
    let hash = SHA256.hash(data: Data(id.utf8)).prefix(2).map { String(format: "%02x", $0) }.joined()
    let url = URL(string: "https://sponsor.ajay.app/api/skipSegments/\(hash)?category=music_offtopic")!
    guard let data = try? await fetch(url) else { return [] }
    return read(data, id, length)
  }
}
extension Track {
  func lyrics() async -> Found {
    guard source == "YouTube", let raw, raw.count == 2 else { return await findLyrics(name, artist, album, length, uri) }
    var other = Found.none
    let gaps = await SponsorBlock.gaps(uri, length)
    var names = songNames(raw[0], raw[1])
    if names[0].title != name { names.insert((name, artist), at: 0) }
    for n in names {
      if Task.isCancelled { return .none }
      let found = await findLyrics(n.title, n.artist, album, length, nil, video: gaps)
      switch (found, other) {
      case (.lyrics, _), (.offline, _): return found
      case (.words, _), (.instrumental, .none): other = found
      default: break
      }
    }
    return other
  }
}
// A public collection of lyrics timed word by word, strong on Asian songs. Its index is kept on this
// Mac and searched here, so nobody learns what is playing beyond the one file that gets fetched.
actor WordBook {
  static let shared = WordBook()
  private static let home = "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/"
  struct Entry { var file: String, titles: Set<String>, artists: Set<String>, spotify: Set<String> }
  private var entries = [Entry](), tried = -Double.infinity
  private var store: URL {
    URL.cachesDirectory.appendingPathComponent("studio.lyra.desktop/WordBook.jsonl")
  }
  static func read(_ data: Data) -> [Entry] {
    data.split(separator: 10).compactMap { row in
      guard let all = try? JSONSerialization.jsonObject(with: row) as? [String: Any],
        let file = all["rawLyricFile"] as? String, file.count > 5, file.hasSuffix(".ttml"), file.allSatisfy({ $0.isLetter || $0.isNumber || "_.-".contains($0) }),
        let meta = all["metadata"] as? [[Any]]
      else { return nil }
      var e = Entry(file: file, titles: [], artists: [], spotify: [])
      for m in meta where m.count == 2 {
        guard let key = m[0] as? String, let v = m[1] as? [String] else { continue }
        switch key {
        case "musicName": e.titles = Set(v.map(plainTitle))
        case "artists": e.artists = v.reduce(into: []) { $0.formUnion(names($1)) }
        case "spotifyId": e.spotify = Set(v)
        default: break
        }
      }
      return e
    }
  }
  private func open() async {
    let now = ProcessInfo.processInfo.systemUptime
    guard entries.isEmpty, now - tried > 600 else { return }
    tried = now
    let age = (try? store.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSinceNow ?? -.infinity
    if age > -4 * 86400, let data = try? Data(contentsOf: store) { entries = Self.read(data) }
    if !entries.isEmpty { return }
    if let data = try? await fetch(URL(string: Self.home + "metadata/raw-lyrics-index.jsonl")!) {
      entries = Self.read(data)
      if !entries.isEmpty {
        try? FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: store, options: .atomic)
      }
    } else if let data = try? Data(contentsOf: store) {
      entries = Self.read(data)
    }
  }
  func find(_ title: String, _ artist: String, _ length: Double?, _ spotify: String?, like known: [Line]?, slide moved: Bool = false) async -> [Line]? {
    await open()
    let id = spotify?.split(separator: ":").last.map(String.init) ?? ""
    let want = plainTitle(title)
    let who = names(artist)
    let sure = entries.last { $0.spotify.contains(id) }
    guard let e = sure ?? entries.last(where: { $0.titles.contains(want) && !$0.artists.isDisjoint(with: who) }),
      let data = try? await fetch(URL(string: Self.home + "raw-lyrics/" + e.file)!)
    else { return nil }
    let lines = parse(String(decoding: data, as: UTF8.self))
    guard worded(lines), let end = lines.last?.t else { return nil }
    // The name alone could be another recording. Its lines have to fall where the others do.
    if sure == nil {
      if let known {
        guard let off = drift(lines, cues(known)) else { return nil }
        if off >= 0.7 {
          guard moved, let by = slide(lines, onto: known) else { return nil }
          return later(lines, by)
        }
      } else {
        guard let length, end < length, end > length * 0.55 else { return nil }
      }
    }
    return lines
  }
}
let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
