import Foundation

// Raï and Algerian rap are written down by ear. One song is "Einehom Mesawsa" on Spotify and
// "3inehom Mesawsa" in the library, another is "لي يعرف ضري" here and "Li Yâref Dorri" there. What
// stays the same is the consonants, so those are what gets compared.
private let latinSound: [Character: String] = [
  "b": "b", "c": "k", "d": "d", "f": "f", "g": "g", "h": "h", "j": "j", "k": "k", "l": "l", "m": "m", "n": "n",
  "p": "b", "q": "k", "r": "r", "s": "s", "t": "t", "v": "f", "x": "ks", "z": "z",
  "5": "x", "6": "t", "7": "h", "8": "g", "9": "k",
]
private let arabicSound: [Character: String] = [
  "ب": "b", "پ": "b", "ت": "t", "ث": "t", "ط": "t", "ج": "j", "چ": "c", "ح": "h", "ه": "h", "خ": "x", "د": "d",
  "ذ": "d", "ض": "d", "ظ": "d", "ر": "r", "ز": "z", "س": "s", "ص": "s", "ش": "c", "غ": "g", "ف": "f", "ڤ": "f",
  "ڥ": "f", "ق": "k", "ك": "k", "ک": "k", "ڨ": "g", "گ": "g", "ل": "l", "م": "m", "ن": "n",
]
private func words(_ s: String) -> [String] {
  s.lowercased().folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    .replacing(/[’'`´]/, with: "").split { !$0.isLetter && !$0.isNumber }.map(String.init)
}
private let articles: Set<String> = ["el", "al", "il", "l", "ال"]
private func bones(_ word: String) -> String {
  var w = word
  if Script.of(w) == .arabic {
    if w.hasPrefix("ال"), w.count > 3 { w.removeFirst(2) }
    if let last = w.last, "هة".contains(last) { w.removeLast() }
    return w.compactMap { arabicSound[$0] }.joined()
  }
  // A year or "Part 2" is a number. Inside a word a digit is a letter.
  if w.allSatisfy(\.isNumber) { return w }
  for (a, b) in [("tch", "1"), ("sch", "1"), ("ch", "1"), ("sh", "1"), ("kh", "5"), ("gh", "8"), ("dj", "j"), ("ph", "f"), ("ck", "k"), ("ce", "se"), ("ci", "si")] {
    w = w.replacingOccurrences(of: a, with: b)
  }
  if w.hasSuffix("h"), w.count > 2 { w.removeLast() }
  return w.map { $0 == "1" ? "c" : latinSound[$0] ?? "" }.joined()
}
private func single(_ s: String) -> String { s.reduce(into: "") { if $0.last != $1 { $0.append($1) } } }
func skeleton(_ s: String) -> String { single(words(s).filter { !articles.contains($0) }.map(bones).joined()) }

// "Cheb Khaled", "Khaled" and "الشاب خالد" are one singer.
private let honors: Set<String> = [
  "cheb", "cheba", "chab", "chaba", "cheikh", "cheikha", "cheika", "chikh", "chikha", "topic", "official",
  "شاب", "الشاب", "شابة", "الشابة", "شابه", "الشابه", "الشيخ", "الشيخة",
]
func titled(_ artist: String) -> Bool { words(artist).contains { $0 != "topic" && $0 != "official" && honors.contains($0) } }
func singers(_ s: String) -> Set<String> {
  let bare = s.lowercased().replacing(/[\(\[][^\)\]]*[\)\]]/, with: "")
  let parts = bare.split(separator: #/,|&|;|\/|\s-\s|\sx\s|\sfeat\.?\s|\sft\.?\s|\sand\s|\swith\s|\set\s|\sy\s|\svs\.?\s/#)
  return Set(parts.compactMap { p in
    let w = words(String(p)).filter { !honors.contains($0) }
    // The sound alone is too little to go by in a short name such as Mami.
    let sound = single(w.map(bones).joined())
    return w.isEmpty ? nil : sound.count > 2 ? sound : w.joined()
  })
}
private let recut = ["live", "remix", "acoustic", "instrumental", "karaoke", "sped", "slowed", "cover", "reverb"]
// Whether two titles by one singer name one song, however it was spelled.
func sameSong(_ a: String, _ b: String, _ artist: String) -> Bool {
  func trim(_ s: String) -> String {
    // Video titles repeat the singer: "Didine Canon 16 - Tesla (Official Music Video)".
    var t = s.replacing(/[\(\[][^\)\]]*(official|officiel|clip|video|vidéo|lyric|audio|feat|ft\.|prod)[^\)\]]*[\)\]]/.ignoresCase(), with: "")
    if let r = t.range(of: artist, options: [.caseInsensitive, .diacriticInsensitive]), r.lowerBound == t.startIndex, r.upperBound < t.endIndex {
      t = String(t[r.upperBound...])
    }
    return t
  }
  let (x, y) = (trim(a), trim(b))
  for w in recut where words(x).contains(w) != words(y).contains(w) { return false }
  // Two numbered parts are two songs.
  func numbers(_ s: String) -> [String] { words(s).filter { $0.allSatisfy(\.isNumber) } }
  let (p, q) = (plainTitle(x), plainTitle(y))
  if !p.isEmpty, p == q { return true }
  if numbers(x) != numbers(y) { return false }
  let (s, t) = (skeleton(x), skeleton(y))
  let foreign = Script.of(x) != Script.of(y)
  if s == t, s.count >= (foreign || (x + y).contains(where: \.isNumber) ? 3 : 4) { return true }
  // "Taila" is "Til taila", "Tesla" is "Didine x Someone - Tesla".
  let (short, long) = p.count < q.count ? (p, q) : (q, p)
  return short.count > 4 && (long.hasPrefix(short) || long.hasSuffix(short))
}
// The same files under the name being looked for, so the careful choice between them stays in one
// place. Only a file with the same singer and the same length gets this benefit of the doubt.
func respelled(_ all: [Sheet], _ title: String, _ artist: String, _ length: Double?) -> [Sheet] {
  guard let length, length > 0 else { return [] }
  let who = singers(artist)
  return all.filter { s in
    abs((s.duration ?? .infinity) - length) <= 2.5 && !singers(s.artistName ?? "").isDisjoint(with: who)
      && sameSong(s.trackName ?? "", title, artist)
  }.map { s in
    var s = s
    (s.trackName, s.artistName) = (title, artist)
    return s
  }
}
// Words without times. Another recording has the same ones, so the length only breaks ties.
func pickWords(_ all: [Sheet], _ title: String, _ artist: String, _ length: Double?) -> String? {
  let who = singers(artist)
  let wanted = Script.of(title)
  var best: (cost: Double, text: String)?
  for s in all {
    guard let text = s.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines),
      Tapping(text).rows.count > 3, !singers(s.artistName ?? "").isDisjoint(with: who),
      sameSong(s.trackName ?? "", title, artist)
    else { continue }
    let off = length.flatMap { l in s.duration.map { abs($0 - l) } } ?? 30
    let cost = min(off, 60) + (wanted == .arabic && Script.of(text) != .arabic ? 20 : 0) - Double(min(text.count, 1500)) / 100
    if best.map({ cost < $0.cost }) ?? true { best = (cost, text) }
  }
  return best?.text
}

// Algerian Arabic in Latin letters. macOS takes it for Somali or Malay.
private let derja = Set(
  "rani raki rak rahi rah wach wesh wash kifach 3lach alach bezzaf bzaf hna nti nta ntia ntaya hbibi habibi galbi omri 3omri khouya khoya yemma mazal bghit nebghi nabghi nabghik nbghik ghir ghi kima besah besseh walah wallah wellah had hadi dima lyoum rouhi hadak chkoun win kayen makanch machi zahri zine zina ana"
    .split(separator: " ").map(String.init))
func arabizi(_ text: String) -> Bool {
  let all = text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
  guard all.count > 5 else { return false }
  let mixed = all.filter { w in
    w.contains { "23579".contains($0) } && w.contains(where: \.isLetter)
      && w.wholeMatch(of: /\d+(st|nd|rd|th|s|x|k|h|e|er|am|pm)/) == nil && w.allSatisfy { $0.isASCII }
  }.count
  let known = all.filter(derja.contains).count
  return Double(mixed * 2 + known) / Double(all.count) > 0.07 && Set(all.filter { derja.contains($0) }).count + mixed > 2
}

// Many raï songs have their words written down but nobody has said when each line is sung. Tapping
// along once is enough: the times are kept on this Mac like any imported lyrics.
struct Tapping {
  private(set) var rows: [String]
  private(set) var times = [Double]()
  static let reaction = 0.16  // a tap comes this long after the line is heard
  init(_ text: String) {
    rows = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { l in l.contains(where: sounded) && l.wholeMatch(of: /[\[\(].*[\]\)]/) == nil }.flatMap(Self.cut)
  }
  // Some people paste a whole verse as one line. Nobody can tap along to that.
  static func cut(_ row: String) -> [String] {
    let w = row.split(separator: " ").map(String.init)
    guard w.count > 14 else { return [row] }
    var out = [[String]](), part = [String]()
    for x in w {
      part.append(x)
      if part.count >= 8 || part.count > 3 && ",،.;!?؟".contains(x.last!) {
        out.append(part)
        part = []
      }
    }
    if part.count < 3, !out.isEmpty { out[out.count - 1] += part } else { out.append(part) }
    return out.map { $0.joined(separator: " ") }
  }
  var next: Int { times.count }
  var done: Bool { !rows.isEmpty && times.count == rows.count }
  // After going back in the song, the lines from there on are tapped again.
  mutating func tap(_ now: Double) {
    let t = max(0, now - Self.reaction)
    while let last = times.last, last >= t - 0.05 { times.removeLast() }
    if times.count < rows.count { times.append(t) }
  }
  mutating func back() { _ = times.popLast() }
  mutating func again() { times = [] }
  // The lines tapped so far, in the format every lyrics app reads.
  var file: String {
    zip(times, rows).map { t, r in
      let c = Int((t * 100).rounded())
      return String(format: "[%02d:%02d.%02d]", c / 6000, c / 100 % 60, c % 100) + r
    }.joined(separator: "\n") + "\n"
  }
}

// Words that were pasted together with their times: a transcript copied from YouTube, or an LRC file.
// The times belong to a video, whose intro may be longer or shorter, so all of them can be moved.
struct Lineup {
  private(set) var rows = [String](), starts = [Double]()
  var shift = 0.0
  // YouTube puts "1:07", then "1 minute, 7 seconds" for people who listen to the page, then the words,
  // and copying glues the three together.
  private static let clock = /^(?:(\d{1,2}):)?(\d{1,2}):(\d\d)(?!\d* *:)/
  private static let spoken =
    /^\s*(?:(?:1 (?:hour|heure|minute|seconde(?![a-z])|second)|(?!1 )\d+ (?:hours|minutes|seconds|heures?|minutes?|secondes?|ساعات|ساعة|دقائق|دقيقة|ثوانٍ|ثوان|ثانية))[,،]?\s*(?:and |et |و)?)+/
  init?(_ text: String) {
    let file = parse(text).filter { !$0.words.isEmpty }
    if file.count > 2 {
      (rows, starts) = (file.map(\.text), file.map(\.t))
      return
    }
    var all = [(t: Double, text: String)]()
    let plain = String(text.map { c in c.isNumber ? c.wholeNumberValue.flatMap { $0 < 10 ? Character(String($0)) : nil } ?? c : c })
    for line in plain.split(whereSeparator: \.isNewline) {
      var l = line.drop { $0.isWhitespace }
      if let m = l.prefixMatch(of: Self.clock) {
        let t = Double(m.1 ?? "0")! * 3600 + Double(m.2)! * 60 + Double(m.3)!
        l = l[m.range.upperBound...]
        all.append((t, ""))
      }
      guard !all.isEmpty else { continue }
      if all[all.count - 1].text.isEmpty, let m = l.prefixMatch(of: Self.spoken) { l = l[m.range.upperBound...] }
      if l.contains(where: { !$0.isWhitespace }) { all[all.count - 1].text += " " + l }
    }
    guard all.count > 2, zip(all, all.dropFirst()).allSatisfy({ $0.t <= $1.t }) else { return nil }
    for (k, a) in all.enumerated() {
      let bare = a.text.replacing(/[\[\(][^\]\)]*[\]\)]/, with: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
      guard bare.contains(where: sounded) else { continue }
      // A piece can hold two lines. The second starts part of the way to the next piece.
      let parts = Tapping.cut(bare)
      let total = Double(bare.split(separator: " ").count)
      let room = min(k + 1 < all.count ? all[k + 1].t - a.t : 9, total * 0.7)
      var sung = 0.0
      for p in parts {
        rows.append(p)
        starts.append(a.t + room * sung / total)
        sung += Double(p.split(separator: " ").count)
      }
    }
    if rows.count < 2 { return nil }
  }
  // Which line is being sung, or -1 before the first.
  func now(_ t: Double) -> Int { (starts.firstIndex { $0 + shift > t } ?? starts.count) - 1 }
  // The next line starts right now. Within half a second of the current one, that one is meant.
  mutating func here(_ t: Double) {
    let t = t - Tapping.reaction
    let k = now(t)
    let near = k >= 0 && (k + 1 == rows.count || t - starts[k] - shift < starts[k + 1] + shift - t) ? k : k + 1
    shift = t - starts[near]
  }
  var file: String {
    zip(starts, rows).compactMap { s, r in
      let c = Int(((s + shift) * 100).rounded())
      return c < 0 ? nil : String(format: "[%02d:%02d.%02d]", c / 6000, c / 100 % 60, c % 100) + r
    }.joined(separator: "\n") + "\n"
  }
}
