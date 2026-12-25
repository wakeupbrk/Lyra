import Foundation

struct Word {
  var text: String
  var time: Double
  var start = 0.0, length = 0.1  // the move into this word
  var phrase = 0
  var stress = 0.5  // 0 for "the", 1 for a long held word that ends a phrase
  var weight = 1.0  // how long it takes to sing, against other words
  var size = 0.9  // how large it is set, against the others: filler small, what matters large
  var held = 0.0  // 1 for a note that is held for a second or more
  var lead = 0.0  // how much of the way to it the word before has crept already
  var echo = false  // a backing voice, written in brackets
  var tight = false  // written against the word before it, as in Japanese
}
// A flat, seekable list of word cues. Every pose is a pure function of playback time.
final class Score {
  private(set) var words = [Word]()
  private(set) var phrases = [Range<Int>]()
  private(set) var mirrored = [Bool]()  // phrases that read right to left
  private(set) var feel = Feel.even
  private(set) var ramp = Ramp(Velocity.auto(nil, 0.5))  // the graph words move on
  private(set) var heard: Vibe?  // what the song sounds like by itself
  private(set) lazy var splashes = drenched()  // choruses that throw drops on the lens
  let estimated: Bool
  let language: String
  let pace: Double  // seconds a unit of weight usually takes in this song
  let rate: Double  // beats sung per second

  // Commas and full stops steer the timing but only add noise at this size.
  private static let quiet = CharacterSet.whitespaces.union(
    CharacterSet(charactersIn: ",.;:—–،؛۔।॥、。，．；：・…‥「」『』《》〈〉【】♪♫♬"))
  private static let brackets = CharacterSet(charactersIn: "()（）[]")
  private static let stops = Set(",.!?;،؛؟۔।॥、。，．！？；…")
  init(_ lines: [Line], follow: Bool = true, vibe: Vibe? = nil, curve: Curve? = nil, title: String = "", artist: String = "") {
    estimated = lines.contains { $0.times.isEmpty && !$0.words.isEmpty }
    let language = tongue(lines.map(\.text).joined(separator: "\n"))
    self.language = language
    let quietWords = connecting(language)
    let weights = lines.map { $0.words.map { Self.weight($0, language) } }
    (pace, rate) = Self.pace(lines, weights, language)
    for (n, raw) in lines.enumerated() {
      let next = n + 1 < lines.count ? lines[n + 1].t : raw.t + 6
      let line = Self.timed(raw, weights[n], until: next, pace: pace)
      var pack = [Word](), aside = false
      for (k, (word, time)) in zip(line.words, line.times).enumerated() {
        // Backing vocals stand in brackets. The brackets go, and those words sit back a little.
        if word.contains(where: { "(（[".contains($0) }) { aside = true }
        let echo = aside
        if word.contains(where: { ")）]".contains($0) }) { aside = false }
        let clean = word.trimmingCharacters(in: Self.quiet.union(Self.brackets)).filter { !"()（）[]".contains($0) }
        if clean.contains(where: { $0.isLetter || $0.isNumber || $0 == "✦" }) {
          let tight = line.tight.indices.contains(k) && line.tight[k]
          pack.append(Word(text: clean, time: time, weight: weights[n][k], echo: echo, tight: tight && !pack.isEmpty))
        }
      }
      // Long lines become short phrases that can be set large. Full-width letters fill a line
      // sooner, so those are counted by letter.
      let sizes = pack.map { w in w.text.reduce(0) { $0 + (Script.of(String($1))?.wide == true ? 1 : 0) } }
      let letters = sizes.reduce(0, +)
      let share = Double(letters) / Double(max(1, Int((Double(letters) / 11).rounded(.up))))
      var from = 0
      while from < pack.count {
        let left = pack.count - from
        var take = left <= 6 ? left : left <= 10 ? (left + 1) / 2 : 5
        if let stop = line.words.count == pack.count ? pack[from..<from + take].indices.dropLast().last(where: {
          Self.stops.contains(line.words[$0].last ?? " ") || pack[$0].echo != pack[$0 + 1].echo
        }) : nil, stop - from >= 1, left > 6 || letters > 11 { take = stop - from + 1 }
        var room = 0.0
        for k in from..<from + take where sizes[k] > 0 {
          if k > from, room + Double(sizes[k]) / 2 > share {
            take = k - from
            break
          }
          room += Double(sizes[k])
        }
        let first = words.count
        for w in pack[from..<from + take] {
          var w = w
          w.phrase = phrases.count
          words.append(w)
        }
        words[first].tight = false
        phrases.append(first..<words.count)
        from += take
      }
      // Clear the stage during instrumental breaks instead of parking a word on it.
      if let last = words.last, !last.text.isEmpty {
        let resume = lines[(n + 1)...].first { !$0.words.isEmpty }?.t ?? .infinity
        // Files that say when the singing stops can let go of the last word on time.
        let gone = min(max(last.time + 1.2, (line.end ?? last.time + 2.2) + 0.4), last.time + 6)
        if resume - last.time > 4, resume - gone > 1.4 {
          words.append(Word(text: "", time: gone, phrase: phrases.count))
          phrases.append(words.count - 1..<words.count)
        }
      }
    }
    mirrored = phrases.map { r in rightToLeft(words[r].map(\.text).joined()) }
    if follow { feel = Feel(words, phrases, drive: Feel.drive(rate), language: language) }
    heard = Sentiment.judge(words.map(\.text), drive: Feel.drive(rate), title: title, artist: artist)
    feel.tune(vibe ?? (follow ? heard : nil))
    // Words glide in a ballad and snap in a rap.
    for i in words.indices {
      let after = i + 1 < words.count ? words[i + 1].time - words[i].time : 1
      let text = words[i].text
      let held = clamp((after - 0.28) / 0.7)
      let last = i + 1 == words.count || words[i + 1].phrase != words[i].phrase
      let size = text.reduce(0) { $0 + (Script.of(String($1))?.wide == true ? 2 : 1) }
      words[i].stress =
        quietWords.contains(text.lowercased().trimmingCharacters(in: .punctuationCharacters))
        ? 0.45 * held : clamp(0.42 + 0.035 * Double(size) + 0.35 * held + (last ? 0.12 : 0))
      if words[i].echo { words[i].stress *= 0.5 }
      words[i].held = clamp((after - 0.40) / 0.9)
    }
    measure()
    retime(curve)
  }
  // When every move starts and how long it takes. A curve chosen by hand can be changed while it plays.
  func retime(_ curve: Curve?) {
    ramp = Ramp(curve ?? Velocity.auto(feel.vibe, feel.drive))
    let share = feel.slack > 1.2 ? 0.88 : 0.78
    for i in words.indices {
      let before = i > 0 ? words[i].time - words[i - 1].time : 1
      let after = i + 1 < words.count ? words[i + 1].time - words[i].time : 1
      let longest = Feel.pick(feel.heat(words[i].phrase), 0.30, 0.17, 0.13) * feel.slack * ramp.stretch
      let length = min(longest, max(0.03, share * min(before, after)))
      words[i].length = length
      words[i].start = words[i].time - length * ramp.anchor
      // Nothing creeps towards silence, and a word that is gone at once has no time to hang.
      let sung = i > 0 && !words[i].text.isEmpty && !words[i - 1].text.isEmpty
      words[i].lead = sung ? ramp.curve.hang * smooth((before - 0.16) / 0.5) : 0
    }
  }
  // The creep of a held word: next to nothing, then more and more.
  static func creep(_ u: Double) -> Double {
    let v = clamp(u), a = pow(v, 2.6), b = pow(1 - v, 1.6)
    return a / (a + b)
  }
  // Sizes follow the stress of a word. Said again right away it grows a little each time. In fast
  // passages the sizes stay close together, or the eye would be thrown about several times a second.
  private func measure() {
    var again = 0
    for i in words.indices where !words[i].text.isEmpty {
      again = i > 0 && words[i - 1].text.lowercased() == words[i].text.lowercased() ? min(3, again + 1) : 0
      let r = phrases[words[i].phrase]
      let near = max(r.lowerBound, i - 2)...min(r.upperBound - 1, i + 2)
      let span = near.count > 1 ? (words[near.upperBound].time - words[near.lowerBound].time) / Double(near.count - 1) : 1
      let calm = smooth((span - 0.13) / 0.24)
      let full = 0.66 + 0.42 * words[i].stress
      words[i].size = min(1.10, lerp(0.90 + 0.08 * words[i].stress, full, calm) + 0.05 * Double(again))
    }
  }
  static func weight(_ word: String, _ language: String) -> Double {
    0.55 + 0.62 * beats(word, language) + (stops.contains(word.last ?? " ") ? 0.7 : 0)
  }
  // Every song has its own speed. Lines that run straight into the next one give it away, the
  // others are followed by a rest.
  private static func pace(_ lines: [Line], _ weights: [[Double]], _ language: String) -> (Double, Double) {
    var all = [Double]()
    var rates = [Double]()
    for n in lines.indices.dropLast() where lines[n].words.count > 1 {
      let l = lines[n]
      var room = min(lines[n + 1].t, l.end ?? .infinity) - l.t
      let total = weights[n].reduce(0, +)
      guard room > 0.3, total > 1 else { continue }
      all.append(room / total)
      var sung = l.words.reduce(0) { $0 + beats($1, language) }
      if l.times.count == l.words.count, l.times.last! - l.t > 0.3 {
        sung -= beats(l.words.last!, language)
        room = l.times.last! - l.t
      }
      rates.append(sung / room)
    }
    // Beyond eight beats a second the file is wrong, not the singer fast.
    guard all.count > 3 else { return (0.34, 3.6) }
    all.sort()
    rates.sort()
    return (min(0.6, max(0.1, all[all.count * 2 / 5])), min(rates[rates.count * 3 / 5], 8) == 8 ? 3.6 : rates[rates.count * 3 / 5])
  }
  // Spread a line's words by how long they take to sing when the file only times the line.
  static func timed(_ line: Line, _ weights: [Double], until next: Double, pace: Double) -> Line {
    if line.times.count == line.words.count && !line.words.isEmpty { return line }
    var out = line
    // The last word is held and followed by a breath, which counts as two more.
    let total = weights.reduce(0, +) + 2
    let room = max(0.2, min(next, line.end ?? .infinity) - line.t)
    let span = min(room * 0.94, total * pace * 1.1)
    var at = line.t
    out.times = weights.map { w in
      defer { at += span * w / max(0.01, total) }
      return at
    }
    return out
  }
  func light(_ t: Double) -> Double {
    let i = index(t)
    guard i >= 0 else { return feel.light(0, 9) }
    let n = words[i].phrase
    return feel.light(n, t - words[phrases[n].lowerBound].start)
  }
  // The wave a chorus opens with: how long ago, and how strong. See backdropFragment.
  func surge(_ t: Double) -> (Double, Double) {
    let i = index(t)
    guard i >= 0 else { return (0, 0) }
    // It is over long before the line after the next.
    for n in stride(from: words[i].phrase, through: max(0, words[i].phrase - 2), by: -1) where opens(n) {
      let age = t - words[phrases[n].lowerBound].time + 0.04
      if age > 0, age < 1.7 {
        let force = [Vibe.sad: 0.45, .calm: 0.40, .happy: 0.85, .hyped: 1.25, .dark: 1.0][feel.vibe ?? .happy]!
        return (age, force * lerp(0.7, 1.1, feel.heat(n)))
      }
    }
    return (0, 0)
  }
  // Whether phrase n is where a chorus begins.
  func opens(_ n: Int) -> Bool {
    guard feel.hook.indices.contains(n), feel.hook[n], !words[phrases[n].lowerBound].text.isEmpty else { return false }
    return n == 0 || !feel.hook[n - 1]
  }
  // The choruses that splash: the first line of each, and then nothing for a while, so that it stays an event.
  func drenched() -> [Int] {
    var out = [Int](), last = -Double.infinity
    for n in phrases.indices where opens(n) {
      let at = words[phrases[n].lowerBound].time
      if at - last >= 25 { out.append(n); last = at }
    }
    return out
  }
  func index(_ t: Double) -> Int {
    var lo = 0
    var hi = words.count
    while lo < hi {
      let mid = (lo + hi) / 2
      if words[mid].start <= t { lo = mid + 1 } else { hi = mid }
    }
    return lo - 1
  }
  // Continuous position in the song measured in words. Whole numbers are holds.
  func position(_ t: Double) -> Double {
    let i = index(t)
    guard i >= 0 else { return -1 }
    let w = words[i], x = (t - w.start) / w.length
    func crept(_ k: Int) -> Double {
      guard words[k].lead > 0 else { return 0 }
      let from = words[k - 1].start + words[k - 1].length, to = words[k].start + words[k].length
      return words[k].lead * Self.creep((t - from) / max(0.01, to - from))
    }
    if x >= 1 { return Double(i) + (i + 1 < words.count ? crept(i + 1) : 0) }
    return Double(i - 1) + crept(i) + (1 - w.lead) * ramp.curve.value(x)
  }
}
func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(b, max(a, x)) }
func smooth(_ x: Double) -> Double {
  let v = clamp(x)
  return v * v * (3 - 2 * v)
}
// Slow departure, violent middle, soft landing.
func snap(_ x: Double) -> Double {
  let v = clamp(x)
  let a = pow(v, 2.3)
  let b = pow(1 - v, 2.9)
  return a / (a + b)
}
func bell(_ x: Double) -> Double { exp(-x * x) }
func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func dice(_ n: Int, _ salt: Int = 0) -> Double {
  let v = sin(Double(n) * 127.1 + Double(salt) * 311.7) * 43758.5453
  return v - floor(v)
}
