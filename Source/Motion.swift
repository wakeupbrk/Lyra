import Foundation
import simd

let styles = [
  "Smart mix", "Globe", "Stack", "Drum", "Helix", "Slam", "Trail", "Rail", "Climb", "Rubber",
  "Reel", "Dive", "Marker", "Poster", "Focus", "Swarm", "Halo", "Cascade", "Typist", "Pulse",
  "Card", "Outline", "Tunnel", "Pendulum", "Slice",
]
let styleNotes = [
  "Listens to the song and moves to match", "Words roll over a sphere", "Before, now and next",
  "A rolling cylinder", "A spiral staircase", "Full-screen impact, with a shockwave", "Echoes chase the word",
  "One long tracking shot", "Diagonal steps", "Letters stretch and settle", "Letters roll into place",
  "Fly through each word", "A block follows the voice", "Type fills the frame",
  "Racks into focus", "Letters gather", "A ring of words", "Letters drop in", "Typed as it is sung",
  "Rides the bass", "Hard-cut colour cards", "Stacked outlines", "Rows bend away",
  "Swings from the top", "Two halves lock together",
]
// Saved looks hold the number of a style, so a retired one keeps its place and is never offered:
// Stack and Card. A look that still asks for one opens with Smart mix.
let retired: Set<Int> = [2, 20]
let moves = styles.indices.filter { !retired.contains($0) }
// Smart mix casts each phrase from the styles that suit its length and pace, and among those takes
// one whose temperature is close to the song's at that moment.
private let solo = [5, 10, 17, 9, 6, 15, 14, 1, 23, 24]
private let brief = [1, 13, 5, 24, 3, 10, 9, 11, 8, 17, 6, 21, 14, 16, 4, 23, 15]
private let full = [1, 13, 12, 3, 7, 14, 5, 4, 8, 16, 11, 18]
private let rapid = [13, 12, 3, 7, 1, 18]
// 0 for a lullaby, 1 for a drop. In the order of the styles above.
private let temper = [
  0.5, 0.35, 0.42, 0.50, 0.28, 0.98, 0.45, 0.52, 0.42, 0.68, 0.60, 0.74, 0.58, 0.72, 0.05, 0.22, 0.14,
  0.60, 0.26, 0.80, 0.90, 0.74, 0.80, 0.18, 0.92,
]

// Styles that keep moving while a word holds.
let restless: Set<Int> = [4, 16, 19, 22]

struct Glyph {
  var uv = SIMD4<Float>(), rect = SIMD4<Float>(), move = SIMD4<Float>(0, 0, 0, 1)
  var word = SIMD4<Float>(), turn = SIMD4<Float>(), warp = SIMD4<Float>(), ink = SIMD4<Float>()
  var fx = SIMD4<Float>(), more = SIMD4<Float>(), misc = SIMD4<Float>()
  var cam = SIMD4<Float>(0, 0, 1, 0)  // pan x y, zoom, roll
}
// The camera carries whole phrases on and off and keeps a held frame alive.
struct Cam {
  var x = 0.0, y = 0.0, zoom = 1.0, roll = 0.0, alpha = 1.0
  var packed: SIMD4<Float> { [Float(x), Float(y), Float(zoom), Float(roll)] }
  static func + (a: Cam, b: Cam) -> Cam {
    Cam(x: a.x + b.x, y: a.y + b.y, zoom: a.zoom * b.zoom, roll: a.roll + b.roll, alpha: a.alpha * b.alpha)
  }
}
struct Pose {
  var x = 0.0, y = 0.0, em = 1.0, sx = 1.0, sy = 1.0
  var rx = 0.0, ry = 0.0, rz = 0.0, shear = 0.0
  var globe = 0.0, tilt = 0.0, arc = 0.0, wave = 0.0, phase = 0.0, taper = 0.0
  var depth = 0.0, pivot = 0.0, low = -9.0, high = 9.0
  var ink = SIMD3<Double>(1, 1, 1), alpha = 1.0
  var weight = 0.0, soft = 0.0, outline = 0.0
  var front = true
}
struct Slot { var x = 0.0, y = 0.0, em = 1.0, row = 0 }

final class Choreographer {
  let type: TypeCase
  var out = [Glyph]()
  var score = Score([])
  var font = "" {
    didSet {
      face = mixes[font] == nil ? font : ""
      if font != oldValue { setFor = nil }
    }
  }
  private var face = ""  // what the phrase being staged is set in
  var fluid = true  // sizes follow the song
  var weight = 0.0, inks = Inks(), asp = 1.78, bass = 0.0, hit = 0.0
  var share = 1.0  // alpha of this shutter sample
  private var stay = 1.0  // fades everything out as an instrumental break begins
  private var plans = [String: [Slot]]()
  init(_ type: TypeCase) { self.type = type }

  private var cam = Cam()
  private var scope: Range<Int>?  // one phrase only, when Smart mix stages it by itself
  private var casting = [Int](), castFor: ObjectIdentifier?

  func style(_ chosen: Int, _ t: Double) -> Int {
    guard chosen == 0 else { return chosen }
    let i = max(0, score.index(t))
    guard score.words.indices.contains(i) else { return 1 }
    return cast(score.words[i].phrase)
  }
  // A repeated line gets the same treatment every time, so a chorus is recognisable.
  private func cast(_ n: Int) -> Int {
    if castFor != ObjectIdentifier(score) {
      castFor = ObjectIdentifier(score)
      casting = []
      var known = [String: Int]()
      for r in score.phrases {
        let words = score.words[r]
        let text = words.map { $0.text.lowercased() }.joined(separator: " ")
        let recent = casting.suffix(5)
        if let old = known[text], old != casting.last {
          casting.append(old)
          continue
        }
        let span = r.count > 1 ? (words.last!.time - words.first!.time) / Double(r.count - 1) : 1
        let quick = r.count > 1 && span < 0.23
        let feel = score.feel
        let n = casting.count
        let heat = feel.heat(n)
        var pool = r.count == 1 ? solo : quick ? rapid : r.count < 4 ? brief : full
        let cue = feel.cue.indices.contains(n) && !quick ? feel.cue[n] : -1
        if cue > 0, !pool.contains(cue) { pool.append(cue) }
        func cost(_ s: Int) -> Double {
          let seen = recent.lastIndex(of: s).map { Double($0 - recent.startIndex + 1) } ?? 0
          return 1.7 * abs(temper[s] - heat) + 0.55 * seen + 0.36 * dice(feel.seed % 9973, s) + 0.22 * dice(n, s)
            - (s == cue ? 0.9 : 0)
        }
        let pick = pool.filter { $0 != casting.last }.min { cost($0) < cost($1) } ?? 1
        casting.append(pick)
        known[text] = pick
      }
    }
    return casting.indices.contains(n) ? casting[n] : 1
  }
  private var setting = [String](), setFor: ObjectIdentifier?
  // The typeface of phrase n. The mix deals the faces like Smart mix deals the moves: not one of
  // the last three again, but the same face whenever a line comes back. Lines that say the same
  // words keep theirs too, however often they return.
  func face(_ n: Int) -> String {
    guard let faces = mixes[font] else { return font }
    if setFor != ObjectIdentifier(score) {
      setFor = ObjectIdentifier(score)
      setting = []
      var known = [Set<String>: String](), before = Set<String>(), dealt = [String]()
      for r in score.phrases {
        let words = score.words[r]
        let text = words.map { $0.text.lowercased() }.joined(separator: " ")
        let said = Set(words.map { $0.text.lowercased().filter { $0.isLetter || $0.isNumber } }).subtracting([""])
        // An instrumental break says nothing and changes nothing.
        if said.isEmpty {
          setting.append(setting.last ?? "")
          continue
        }
        defer {
          before = said
          known[said] = known[said] ?? setting.last!
          if dealt.last != setting.last! { dealt.append(setting.last!) }
        }
        // "Do it again" and then "again": an echo of the line before stays in its face.
        if !before.isEmpty, said.isSubset(of: before) {
          setting.append(setting.last!)
          continue
        }
        if let old = known[said] {
          setting.append(old)
          continue
        }
        // Broad faces would shrink a long line. Scripts the display faces don't draw take turns
        // between the three partners they have.
        let long = r.count > 7 || words.contains { $0.text.count > 9 }
        let mine = faces.filter { Faces.covers(displayFace($0, 24), text + (Faces.alphabets[score.language] ?? "")) }
        let all = mine.count > 3 ? mine : ["", font == boldMix ? "Bowlby One" : "Gill Sans UltraBold", "Anton"]
        let recent = dealt.suffix(min(3, all.count - 1))
        let pool = all.filter {
          !recent.contains($0) && !(long && mine.count > 3 && ["Unbounded Black", "Gill Sans UltraBold", "Bowlby One"].contains($0))
        }
        let seed = text.unicodeScalars.reduce(setting.count &* 7) { ($0 &* 33 &+ Int($1.value)) & 0xFFFF }
        setting.append(pool.isEmpty ? all.first { $0 != setting.last } ?? "" : pool[seed % pool.count])
      }
    }
    return setting.indices.contains(n) ? setting[n] : ""
  }
  // When phrase n takes over from the one before it, and how far along that is.
  func handover(_ n: Int, _ t: Double) -> Double {
    guard score.phrases.indices.contains(n) else { return 0 }
    let i = score.phrases[n].lowerBound
    guard i > 0 else { return t >= score.words[i].start ? 1 : 0 }
    let room = score.words[i].time - score.words[i - 1].time
    let long = score.words[i].text.isEmpty ? 0.7 : clamp(room * 0.8, 0.05, Feel.pick(score.feel.heat(n), 0.62, 0.30, 0.24))
    return snap((t - score.words[i].time + 0.62 * long) / long)
  }
  // A held frame never quite stops: a slow push or pull with a trace of roll.
  private func drift(_ n: Int, _ t: Double, _ style: Int) -> Cam {
    guard score.phrases.indices.contains(n) else { return Cam() }
    let r = score.phrases[n]
    let from = score.words[r.lowerBound].time
    let to = r.upperBound < score.words.count ? score.words[r.upperBound].time : from + 4
    let v = clamp((t - from) / max(0.4, to - from)) * 2 - 1
    let way = dice(n, 41) > 0.35 ? 1.0 : -1.0
    let far = Feel.pick(score.feel.heat(n), 0.75, 1, 1.35)
    return Cam(
      x: 0.05 * (dice(n, 42) - 0.5) * v * far, y: 0.035 * (dice(n, 43) - 0.5) * v * far,
      zoom: (0.985 + 0.03 * v * way * min(1, far)) * reach(n, (v + 1) / 2, style), roll: 0.035 * (dice(n, 44) - 0.5) * v * far)
  }
  // How much of the frame phrase n takes. Before a louder line it already starts to grow.
  private func reach(_ n: Int, _ through: Double, _ style: Int) -> Double {
    guard fluid else { return 1 }
    // Globe, Helix, Climb, Slam and the styles that lay out a whole line fill the frame already; others are close.
    let most = [1, 4, 5, 8, 12, 13, 14, 18].contains(style) ? 1 : [9, 10, 21, 24].contains(style) ? 1.06 : 1.14
    let own = min(most, score.feel.size(n))
    guard n + 1 < score.phrases.count, !score.words[score.phrases[n + 1].lowerBound].text.isEmpty else { return own }
    return own + 0.35 * max(0, min(most, score.feel.size(n + 1)) - own) * smooth(through)
  }
  private func cut(_ n: Int, _ v: Double) -> (Cam, Cam) {
    let i = score.phrases[n].lowerBound
    let room = i > 0 ? score.words[i].time - score.words[i - 1].time : 1
    var out = Cam()
    var into = Cam()
    if score.words[i].text.isEmpty {
      // Into an instrumental break: sink back and let go.
      out.zoom = 1 - 0.12 * v
      out.alpha = 1 - v
      return (out, into)
    }
    let side = n % 2 == 0 ? 1.0 : -1.0
    // Quiet passages melt into each other. The camera only throws itself around when the song does,
    // and a chorus always opens by flying in.
    let heat = score.feel.heat(n)
    let hook = score.feel.hook
    let opens = hook.indices.contains(n) && hook[n] && !hook[n - 1]
    let kind =
      room < 0.2 ? 5 : heat < 0.32 ? [6, 6, 3, 6, 2][n % 5] : opens ? 2
      : heat > 0.72 ? [0, 5, 2, 1, 4, 5, 0, 3][n % 8] : [2, 0, 3, 1, 4, 0, 2, 5, 1, 3, 0, 4][n % 12]
    switch kind {
    case 0:  // whip pan
      out.x = -side * v * 2.3 * asp
      into.x = side * (1 - v) * 2.3 * asp
      out.roll = -side * 0.10 * v
      into.roll = side * 0.10 * (1 - v)
    case 1:  // whip tilt
      out.y = v * 2.4
      into.y = -(1 - v) * 2.4
    case 2:  // fly through
      out.zoom = exp(1.9 * v)
      out.alpha = 1 - smooth((v - 0.30) / 0.40)
      into.zoom = exp(-1.7 * (1 - v))
      into.alpha = smooth((v - 0.30) / 0.40)
    case 3:  // pull back
      out.zoom = exp(-2.2 * v)
      out.alpha = 1 - smooth((v - 0.35) / 0.40)
      into.zoom = exp(1.5 * (1 - v))
      into.alpha = smooth((v - 0.25) / 0.40)
    case 4:  // barrel roll
      out.roll = side * 1.25 * v
      out.zoom = 1 + 0.9 * v
      out.alpha = 1 - smooth((v - 0.35) / 0.3)
      into.roll = -side * 1.25 * (1 - v)
      into.zoom = 1 + 0.9 * (1 - v)
      into.alpha = smooth((v - 0.35) / 0.3)
    case 6:  // dissolve
      out.zoom = 1 + 0.10 * v
      out.alpha = 1 - smooth(v / 0.72)
      into.zoom = 0.92 + 0.08 * v
      into.alpha = smooth((v - 0.28) / 0.72)
    default:  // hard cut with a kick
      out.alpha = v < 0.5 ? 1 : 0
      into.alpha = 1 - out.alpha
      into.zoom = 1 + 0.30 * (1 - v)
    }
    return (out, into)
  }
  // True while anything moves fast enough to need a real shutter.
  func busy(_ t: Double, _ shutter: Double) -> Bool {
    let i = score.index(t)
    if abs(score.position(t) - score.position(t - shutter)) > 1e-5 { return true }
    if i >= 0, t - score.words[i].start < 0.55 { return true }
    guard score.words.indices.contains(max(0, i)) else { return false }
    let n = score.words[max(0, i)].phrase
    return [n, n + 1].contains { k in
      let v = handover(k, t)
      return v > 0 && v < 1 || abs(v - handover(k, t - shutter)) > 1e-6
    }
  }
  func emit(_ chosen: Int, _ t: Double) {
    let i = score.index(t)
    let n = score.words.indices.contains(max(0, i)) ? score.words[max(0, i)].phrase : 0
    // Mixed type also stages each phrase by itself, so a face never changes in mid-line.
    guard chosen == 0 || mixes[font] != nil else {
      // One style throughout: the camera eases from one phrase's drift into the next.
      scope = nil
      let v = i >= 0 ? handover(n, t) : 1
      let a = drift(n - 1, t, chosen)
      let b = drift(n, t, chosen)
      cam = Cam(
        x: lerp(a.x, b.x, v), y: lerp(a.y, b.y, v), zoom: lerp(a.zoom, b.zoom, v),
        roll: lerp(a.roll, b.roll, v))
      perform(chosen, t)
      return
    }
    defer {
      scope = nil
      cam = Cam()
    }
    // The next phrase can start to arrive just before its first word is due.
    let next = handover(n + 1, t) > 0 ? n + 1 : n
    guard score.phrases.indices.contains(next) else { return }
    let v = handover(next, t)
    if v >= 1 || next == 0 {
      guard v > 0 else { return }
      scope = score.phrases[next]
      cam = drift(next, t, chosen == 0 ? cast(next) : chosen)
      face = face(next)
      perform(chosen == 0 ? cast(next) : chosen, t)
      return
    }
    let (out, into) = cut(next, v)
    for (k, c) in [(next - 1, out), (next, into)] where c.alpha > 0.004 {
      scope = score.phrases[k]
      cam = drift(k, t, chosen == 0 ? cast(k) : chosen) + c
      face = face(k)
      perform(chosen == 0 ? cast(k) : chosen, t)
    }
  }
  func width(_ s: String) -> Double { type.shape(s, face, score.language).width }
  // How much taller a word stands in this face than in Lyra's own. Tall faces are set that much
  // smaller, so they neither leave the screen nor run into the row below.
  private func tallness(_ s: String) -> Double {
    guard !face.isEmpty else { return 1 }
    let house = type.shape(s, "", score.language).reach
    return max(1, type.shape(s, face, score.language).reach / max(0.1, house * 1.04))
  }
  // The largest a word may be set so its tails stay within a given distance of its middle.
  private func depth(_ s: String, _ most: Double) -> Double {
    face.isEmpty ? .infinity : most / max(0.1, type.shape(s, face, score.language).reach)
  }
  func fit(_ s: String, _ em: Double, _ limit: Double? = nil) -> Double {
    // Tall marks above and below need headroom.
    let shaped = type.shape(s, face, score.language)
    return min(shaped.airy > 1.2 ? min(em * 0.84, 0.86 / shaped.reach) : min(em / tallness(s), depth(s, 0.74)),
      // Slanted and written faces lean out of their own width.
      (limit ?? asp * 1.5) / (shaped.width + (systemCuts[face] == nil ? 0 : 0.2)))
  }
  func put(
    _ text: String, _ p: Pose, _ each: ((Int, Int, Letter, inout Glyph) -> Void)? = nil
  ) {
    guard p.alpha > 0.004, p.em > 0.004, !text.isEmpty else { return }
    let shaped = type.shape(text, face, score.language)
    var g = Glyph()
    g.word = [Float(p.x), Float(p.y), Float(p.em * p.sx), Float(p.em * p.sy)]
    g.turn = [Float(p.rx), Float(p.ry), Float(p.rz), Float(p.shear)]
    g.warp = [Float(p.globe), Float(p.arc), Float(p.wave), Float(p.phase)]
    g.ink = [Float(p.ink.x), Float(p.ink.y), Float(p.ink.z), Float(p.alpha * share * stay * cam.alpha)]
    g.fx = [Float(weight + p.weight), Float(p.soft), Float(p.outline), 0]
    g.more = [Float(p.depth), Float(p.pivot), Float(p.low), Float(p.high)]
    g.misc = [p.front ? 1 : 0, Float(p.tilt), Float(p.taper), 0]
    g.cam = cam.packed
    for letter in shaped.letters {
      var one = g
      one.fx.x += Float(letter.weight)
      one.uv = letter.uv
      one.rect = letter.rect
      each?(letter.unit, shaped.units, letter, &one)
      out.append(one)
    }
  }
  // A paper card. The rectangle is given in em so it follows the same pose as its word.
  func card(_ w: Double, _ h: Double, _ p: Pose) {
    guard p.alpha > 0.004 else { return }
    var g = Glyph()
    g.rect = [Float(-w / 2), Float(-h / 2), Float(w / 2), Float(h / 2)]
    g.word = [Float(p.x), Float(p.y), Float(p.em * p.sx), Float(p.em * p.sy)]
    g.turn = [Float(p.rx), Float(p.ry), Float(p.rz), Float(p.shear)]
    g.warp = [Float(p.globe), Float(p.arc), 0, 0]
    g.ink = [Float(p.ink.x), Float(p.ink.y), Float(p.ink.z), Float(p.alpha * share * stay * cam.alpha)]
    g.fx = [0, 0, 0, 1]
    g.more = [Float(p.depth), Float(p.pivot), -99, 99]
    g.misc = [0, Float(p.tilt), 0, 0]
    g.cam = cam.packed
    out.append(g)
  }
  // Break a phrase into rows and set it as large as the frame allows.
  func plan(_ range: Range<Int>, _ w: Double, _ h: Double, _ cap: Double, _ justify: Bool, _ lead: Double = 0.86) -> [Slot] {
    let texts = score.words[range].map(\.text)
    let key = "\(FontPack.version)|\(face)|\(Int(asp * 200))|\(Int(w * 100))|\(Int(h * 100))|\(cap)|\(justify)|\(lead)|" + texts.joined(separator: " ")
    if let hit = plans[key] { return hit }
    let widths = texts.map { width($0) }
    // Words written against each other stay close, and some lines fill from the right.
    let gaps = range.map { score.words[$0].tight ? 0.05 : 0.24 }
    let high = airy(texts.joined()) > 1.2 ? 1 : texts.map { tallness($0) }.max()!
    let (lead, cap) = (lead * airy(texts.joined()) * high, cap / high)
    let mirror = score.mirrored[score.words[range.lowerBound].phrase]
    var best = [Slot]()
    var top = -1.0
    for count in 1...min(3, texts.count) {
      func long(_ r: [Int]) -> Double { r.reduce(0) { $0 + widths[$1] + gaps[$1] } - (r.first.map { gaps[$0] } ?? 0) }
      let total = long(Array(texts.indices))
      var rows = [[Int]]()
      var row = [Int]()
      var used = 0.0
      for i in texts.indices {
        let goal = (total - used) / Double(count - rows.count)
        let now = row.isEmpty ? 0 : long(row) + gaps[i]
        if !row.isEmpty, rows.count < count - 1, now + widths[i] / 2 > goal {
          rows.append(row)
          used += now
          row = []
        }
        row.append(i)
      }
      rows.append(row)
      let sizes = rows.map(long)
      var ems = sizes.map { min(cap, w / $0) }
      if !justify { ems = ems.map { _ in ems.min()! } }
      let tall = ems.reduce(0) { $0 + $1 * lead }
      let k = min(1, h / tall)
      ems = ems.map { $0 * k }
      let value = zip(ems, sizes).reduce(0) { $0 + $1.0 * $1.0 * $1.1 }
      if value > top * 1.02 {
        top = value
        best = Array(repeating: Slot(), count: texts.count)
        var y = tall * k / 2
        for (n, r) in rows.enumerated() {
          let em = ems[n]
          y -= em * lead / 2
          var x = -sizes[n] * em / 2
          for i in r {
            if i != r[0] { x += gaps[i] * em }
            let at = x + widths[i] * em / 2
            best[i] = Slot(x: mirror ? -at : at, y: y, em: em, row: n)
            x += widths[i] * em
          }
          y -= em * lead / 2
        }
      }
    }
    let marks = airy(texts.joined()) > 1.2
    if marks || !face.isEmpty {
      let far = texts.indices.map { abs(best[$0].y) + type.shape(texts[$0], face, self.score.language).reach * best[$0].em }.max()!
      let k = min(1, (marks ? 0.90 : 0.86) / far)
      for i in best.indices { (best[i].x, best[i].y, best[i].em) = (best[i].x * k, best[i].y * k, best[i].em * k) }
    }
    if plans.count > 400 { plans = [:] }
    plans[key] = best
    return best
  }
  // Distance along one endless line of type, in em.
  private func rail(_ a: Int, _ b: Int) -> Double {
    if a == b { return 0 }
    let (lo, hi) = a < b ? (a, b) : (b, a)
    var x = 0.0
    for i in lo..<hi {
      x += (width(score.words[i].text) + width(score.words[i + 1].text)) / 2 + (score.words[i + 1].tight ? 0.10 : 0.3)
    }
    // Lines that read right to left run the other way.
    return (a < b) != (score.mirrored[score.words[a].phrase]) ? x : -x
  }

  // Shutter samples of a fast letter sit far apart and would show as stripes. Soften each one
  // by the distance to the next so they melt into a single smear.
  func smear(_ marks: [Int]) {
    guard marks.count > 2 else { return }
    let n = marks[1] - marks[0]
    func spot(_ g: Glyph) -> SIMD2<Float> {
      let c = SIMD2((g.rect.x + g.rect.z) / 2 + g.move.x, (g.rect.y + g.rect.w) / 2 + g.move.y)
      let p = SIMD2(g.word.x + c.x * g.word.z, g.word.y + c.y * g.word.w)
      return p * g.cam.z + SIMD2(g.cam.x, g.cam.y)
    }
    for k in 1..<marks.count - 1 where marks[k + 1] - marks[k] == n && marks[k] - marks[k - 1] == n {
      for i in 0..<n {
        let a = marks[k - 1] + i
        let b = marks[k] + i
        guard out[a].fx.w < 0.5, out[b].uv == out[a].uv else { continue }
        let gap = simd_distance(spot(out[a]), spot(out[b]))
        let em = max(0.05, out[a].word.w * out[a].cam.z)
        let soft = min(0.075, gap / em * 0.55)
        if soft > 0.006 { out[a].fx.y = max(out[a].fx.y, soft) }
      }
    }
  }

  private func perform(_ chosen: Int, _ t: Double) {
    let words = score.words
    guard score.index(t) >= 0 || scope != nil else { return }
    let bounds = scope ?? 0..<words.count
    // A phrase staged by itself opens on its first word and holds its last.
    let P =
      scope == nil
      ? score.position(t) : clamp(score.position(t), Double(bounds.lowerBound), Double(bounds.upperBound - 1))
    let base = Int(floor(P + 1e-9))
    let f = P - Double(base)
    let main = inks.main
    let second = inks.second
    let tau = 2 * Double.pi
    func blank(_ j: Int) -> Bool { words.indices.contains(j) && words[j].text.isEmpty }
    stay = scope != nil ? 1 : blank(base) ? clamp(f * 3) : blank(base + 1) ? 1 - smooth(f) : 1
    func age(_ j: Int) -> Double { t - words[j].start - words[j].length * 0.7 }
    func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ v: Double) -> SIMD3<Double> {
      a + (b - a) * clamp(v)
    }
    func near(_ back: Int, _ ahead: Int, _ body: (Int, String, Double) -> Void) {
      // Words from before a break never come back after it.
      var lo = max(bounds.lowerBound, base - back)
      if base >= lo, let gap = (lo...base).last(where: blank) { lo = gap }
      let hi = min(bounds.upperBound - 1, base + ahead)
      guard lo <= hi else { return }
      for j in lo...hi where !words[j].text.isEmpty { body(j, words[j].text, Double(j) - P) }
    }
    // Phrases on stage: index, words, how far in, how far out.
    func phrases(_ body: (Int, Range<Int>, Double, Double) -> Void) {
      if let scope {
        if !words[scope.lowerBound].text.isEmpty { body(words[scope.lowerBound].phrase, scope, 1, 0) }
        return
      }
      var seen = Set<Int>()
      for j in [base, base + 1] where words.indices.contains(j) {
        let n = words[j].phrase
        guard seen.insert(n).inserted, !words[j].text.isEmpty else { continue }
        let r = score.phrases[n]
        body(n, r, clamp(P - Double(r.lowerBound) + 1), clamp(P - Double(r.upperBound - 1)))
      }
    }
    // How far word j has been sung. The opening word of a staged phrase arrives with the camera.
    func sung(_ j: Int) -> Double { clamp(P - Double(j) + 1) }
    // A held note keeps growing for as long as it is sung, where the style leaves room for it.
    let room = fluid && ![1, 4, 5].contains(chosen)
    func breathe(_ j: Int) -> Double {
      1 + 0.045 * (1 - exp(-max(0, age(j)) * 0.7))
        + (room ? 0.07 * words[j].held * smooth(max(0, age(j)) / 1.4) : 0)
    }
    // Follow-through: overshoot the mark, then ring down.
    func settle(_ j: Int, _ size: Double, _ rate: Double = 26, _ damp: Double = 11) -> Double {
      let a = age(j)
      return a <= 0 ? 0 : size * Feel.pick(score.feel.heat(words[j].phrase), 0.40, 1, 1.25) * exp(-a * damp) * sin(a * rate)
    }
    func way(_ j: Int) -> Double { score.mirrored[words[j].phrase] ? -1 : 1 }
    // Little words step back so the ones that matter can hit.
    func weigh(_ j: Int, _ em: Double) -> Double { em * (fluid ? words[j].size : 0.84 + 0.24 * words[j].stress) }
    func loud(_ j: Int) -> Bool {
      words[j].stress > 0.72 && (j == bounds.lowerBound || words[j - 1].stress <= 0.72)
    }

    switch chosen {
    case 3:  // Drum
      near(3, 3) { j, s, d in
        let a = d * 0.80 - settle(max(bounds.lowerBound, base), 0.10, 22, 9)
        guard abs(a) < 1.6 else { return }
        var p = Pose(em: fit(s, weigh(j, 0.84), asp * 1.45), rx: -a, pivot: 0.86)
        let face = pow(max(0, cos(a)), 1.1)
        p.ink = d < 0 ? mix(main, second, -d) : mix(main, inks.dim, d)
        p.ink *= 0.25 + 0.75 * face
        p.alpha = smooth(face * 4)
        p.arc = 0.03 * d
        put(s, p)
      }
    case 4:  // Helix: the current word faces you, the rest wind away around the column
      let rock = 0.09 * sin(max(0, age(max(bounds.lowerBound, base))) * 0.9)
      near(3, 3) { j, s, d in
        let turnBy = d * -0.88 + rock + settle(max(bounds.lowerBound, base), 0.20, 16, 6)
        let q = min(1, abs(d))
        var p = Pose(
          y: -d * 0.42 - 0.02, em: fit(s, lerp(weigh(j, 1.0), 0.52, q), asp * lerp(1.45, 0.95, q)),
          ry: turnBy, rz: -0.09, pivot: 0.78)
        let facing = 0.5 + 0.5 * cos(turnBy)
        p.ink = (d < 0 ? mix(main, second, q) : mix(main, second * 0.75, q)) * lerp(1, 0.12 + 0.88 * pow(facing, 2.2), q)
        p.alpha = 1 - smooth((abs(d) - 2) / 0.8)
        p.front = cos(turnBy) > 0
        put(s, p)
      }
    case 5:  // Slam
      near(1, 1) { j, s, d in
        let a = max(0, age(j))
        let force = 0.35 + 0.65 * words[j].stress
        let shake = age(j) > 0 ? 0.055 * force * exp(-a * 12) : 0
        var p = Pose(em: fit(s, weigh(j, 1.62), asp * 1.80) * breathe(j))
        p.x = shake * sin(a * 92)
        p.y = shake * cos(a * 77)
        p.rz = 0.06 * (dice(j) - 0.5) * 2 * (1 - min(1, abs(d)))
        p.ink = words[j].stress < 0.4 ? second : j % 2 == 0 ? main : inks.card
        if d > 0 {
          p.em *= 1 + 2.6 * d
          p.alpha = 1 - smooth(d * 1.1)
        } else {
          p.em *= 1 + 0.55 * d
          p.alpha = 1 - smooth(-d * 2.2)
        }
        // A ring of outline leaves the point of impact.
        if d <= 0, a > 0, a < 0.22 {
          let u = a / 0.22
          var q = p
          q.em *= 1 + (0.35 + 0.35 * force) * (1 - pow(1 - u, 2.2))
          q.outline = 0.026 * (1 - u)
          q.ink = p.ink == second ? main : second
          q.alpha = p.alpha * pow(1 - u, 1.3) * force
          q.front = false
          put(s, q)
        }
        put(s, p)
      }
    case 6:  // Trail
      near(1, 1) { j, s, d in
        let side = j % 2 == 0 ? 1.0 : -1.0
        let em = fit(s, weigh(j, 0.94), asp * 1.28)
        let a = max(0, age(j))
        // The word sits off centre so that word and echoes together are centred.
        var p = Pose(
          x: side * (d * asp * 1.5 - 0.11), y: -0.10 - 0.12 * d, em: em * breathe(j), shear: 0.10)
        p.x -= side * 0.09 * exp(-a * 8) * sin(a * 20) * (d <= 0 ? 1 : 0)
        p.ink = main
        p.alpha = 1 - smooth((abs(d) - 0.7) / 0.3)
        let spread = 0.05 + 0.16 * exp(-a * 5)
        for k in (1...6).reversed() {
          var q = p
          let n = Double(k)
          q.x += side * n * spread * 0.75
          q.y += n * spread * 0.5
          q.outline = 0.017 - 0.0012 * n
          q.ink = mix(main, second, n / 3)
          q.alpha *= 0.95 - n * 0.12
          q.front = false
          put(s, q)
        }
        put(s, p)
      }
    case 7:  // Rail
      let em = 0.98
      let last = bounds.upperBound - 1
      let anchor = min(last, max(bounds.lowerBound, base))
      func room(_ j: Int) -> Double { min(1.12, asp * 1.62 / (max(0.6, width(words[j].text)) * em)) }
      let step = anchor + 1 <= last ? rail(anchor, anchor + 1) : 0
      // Frame the current word, and pull back a touch at full speed.
      let zoom =
        lerp(room(anchor), room(min(last, anchor + 1)), f) * (1 - 0.14 * sin(f * .pi))
      let slip = settle(anchor, 0.07, 20, 8) * way(anchor)
      near(4, 4) { j, s, d in
        let x = ((rail(anchor, j) - f * step) * em - slip) * zoom
        guard abs(x) < asp * 1.2 + width(s) * em / 2 else { return }
        var p = Pose(x: x, em: em * zoom, shear: 0.14)
        p.y = -0.10 * x
        p.rz = -0.10
        p.ink = d < 0 ? mix(main, second * 0.55, -d) : mix(main, inks.dim, d)
        put(s, p)
      }
    case 8:  // Climb
      near(3, 1) { j, s, d in
        let em = fit(s, weigh(j, 0.74) * pow(0.82, max(0, -d)), asp * 1.15)
        var p = Pose(x: 0.44 * d + 0.12, y: -0.46 * d - 0.22, em: em * (1 + settle(j, 0.09)))
        p.rz = 0.17 - settle(j, 0.08, 20, 9)
        p.shear = 0.12
        p.ink = d < 0 ? mix(main, second * (1 + 0.3 * (d + 1)), -d) : main
        p.alpha = d > 0 ? 1 - smooth(d * 1.3 - 0.2) : 1 - smooth((-d - 1.7) / 0.7)
        if d > 0 { p.x += 0.9 * d }
        put(s, p)
      }
    case 9:  // Rubber
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.22), asp * 1.6)
        let a = age(j)
        var p = Pose(y: d > 0 ? -1.5 * d : -1.9 * d, em: em)
        p.ink = words[j].stress < 0.4 ? second : main
        p.alpha = 1 - smooth((abs(d) - 0.75) / 0.25)
        let give = 0.45 + 0.35 * words[j].stress
        let wide = width(s)
        put(s, p) { i, _, l, g in
          let late = a - Double(i) * 0.022
          let wob = late > 0 ? exp(-late * 6.5) * cos(late * 23) : 1
          let sy = Float(1 + give * wob * (d == 0 ? 1 : 1 - min(1, abs(d))))
          let foot: Float = -0.36
          g.rect.y = foot + (g.rect.y - foot) * sy
          g.rect.w = foot + (g.rect.w - foot) * sy
          g.move.x = Float(0.10 * wob * l.x / max(0.3, wide))
        }
      }
    case 10:  // Reel: each letter rolls up behind a slot, one after the next
      near(1, 1) { j, s, d in
        var p = Pose(em: fit(s, weigh(j, 1.22), asp * 1.6) * breathe(j))
        p.ink = words[j].stress < 0.4 ? second : main
        let arrive = t - words[j].start
        let next = j + 1 < bounds.upperBound ? t - words[j + 1].start : -1
        let opening = scope != nil && j == bounds.lowerBound
        let slot = type.shape(s, face, score.language).airy
        put(s, p) { i, n, _, g in
          let k = Double(i) * min(0.024, 0.16 / Double(max(1, n)))
          let u = opening ? 9 : arrive - k
          let roll = u <= 0 ? 1 : exp(-u * 17) * cos(u * 20)
          let away = snap((next - k * 0.5) / 0.13)
          let y = (1.30 * away - 1.30 * roll) * slot
          g.move.y = Float(y)
          // The slot stays still while the letter moves through it.
          g.more.z = Float(-0.62 * slot - y)
          g.more.w = Float(0.60 * slot - y)
          if u <= 0 || away >= 1 { g.ink.w = 0 }
        }
      }
    case 11:  // Dive: the next word waits at the vanishing point
      near(1, 2) { j, s, d in
        let em = fit(s, weigh(j, 1.12), asp * 1.45)
        var p = Pose(em: em * exp(-d * 1.75) * breathe(j) * (1 + settle(j, 0.05)))
        let far = 1 - exp(-max(0, d) * 1.6)
        p.y = d > 0 ? 0.80 * far : d * 0.9
        p.rz = min(0, d) * 0.22 * (j % 2 == 0 ? 1 : -1)
        p.ink = d > 0 ? mix(main, second, d * 1.2) * (1 - 0.35 * min(1, d)) : main
        p.alpha = d > 0 ? 1 - smooth((d - 1.15) / 0.6) : 1 - smooth((-d - 0.25) / 0.6)
        put(s, p)
      }
    case 12:  // Marker
      phrases { n, r, enter, exit in
        let slots = plan(r, asp * 1.66, 1.66, 0.96, false, 1.04)
        let lift = (1 - enter) * -1.9 + exit * 1.9
        let shown = smooth(enter * 2.5 - 0.6) * (1 - smooth(exit * 2.2 - 0.4))
        let at = clamp(P, Double(r.lowerBound), Double(r.upperBound - 1))
        let i = Int(at) - r.lowerBound
        let k = min(slots.count - 1, i + 1)
        let g = at - floor(at)
        func edges(_ m: Int) -> (Double, Double) {
          let close = words[r.lowerBound + m].tight || r.lowerBound + m + 1 < r.upperBound && words[r.lowerBound + m + 1].tight
          let half = (width(words[r.lowerBound + m].text) / 2 + (close ? 0.05 : 0.10)) * slots[m].em
          return (slots[m].x - half, slots[m].x + half)
        }
        let tall = 0.5 + 0.5 * airy(words[r].map(\.text).joined())
        func bar(_ x0: Double, _ x1: Double, _ m: Int) {
          guard x1 - x0 > 0.01 else { return }
          var c = Pose(x: (x0 + x1) / 2, y: slots[m].y + lift - 0.03 * slots[m].em, em: slots[m].em)
          c.ink = inks.card
          c.alpha = shown
          card((x1 - x0) / slots[m].em, tall, c)
        }
        let (a0, a1) = edges(i)
        let (b0, b1) = edges(k)
        // The leading edge runs ahead and the trailing one catches up.
        let lead = smooth(g * 1.7)
        let trail = smooth(g * 1.7 - 0.7)
        if slots[i].row == slots[k].row {
          bar(lerp(a0, b0, way(r.lowerBound) > 0 ? trail : lead), lerp(a1, b1, way(r.lowerBound) > 0 ? lead : trail), i)
        } else if way(r.lowerBound) < 0 {
          bar(a0, lerp(a1, a0, lead), i)
          bar(lerp(b1, b0, trail), b1, k)
        } else {
          bar(lerp(a0, a1, lead), a1, i)
          bar(b0, lerp(b0, b1, trail), k)
        }
        for (m, j) in r.enumerated() {
          let past = clamp(P - Double(j))
          var p = Pose(x: slots[m].x, y: slots[m].y + lift, em: slots[m].em)
          p.em *= 1 + settle(j, 0.05)
          p.ink = mix(mix(inks.dim, inks.onCard, sung(j)), second, past * 1.6)
          p.alpha = shown
          put(words[j].text, p)
        }
      }
    case 13:  // Poster: the frame opens up as the line is written
      phrases { n, r, enter, exit in
        let slots = plan(r, asp * 1.74, 1.72, 1.7, true)
        var frame: (SIMD4<Double>)?
        for (m, j) in r.enumerated() {
          let s = slots[m]
          let half = width(words[j].text) * s.em / 2
          // Tails count too, or a "y" in a narrow face would hang out of the frame.
          let low = face.isEmpty ? 0.42 : max(0.42, type.shape(words[j].text, face, score.language).reach)
          let box = SIMD4(s.x - half, s.y - s.em * low, s.x + half, s.y + s.em * 0.42)
          guard let old = frame else {
            frame = box
            continue
          }
          let wide = SIMD4(min(old.x, box.x), min(old.y, box.y), max(old.z, box.z), max(old.w, box.w))
          frame = old + (wide - old) * sung(j)
        }
        let b = frame!
        let zoom = min(1.9, asp * 1.74 / (b.z - b.x), 1.70 / (b.w - b.y))
        let cx = (b.x + b.z) / 2
        let cy = (b.y + b.w) / 2
        let star = r.max { words[$0].stress < words[$1].stress }!
        let tones = n % 3 == 1 ? [inks.card, main] : [second, main]
        for (m, j) in r.enumerated() {
          let on = sung(j)
          guard on > 0 else { continue }
          let s = slots[m]
          var p = Pose(x: (s.x - cx) * zoom, y: (s.y - cy) * zoom, em: s.em * zoom)
          p.em *= 1 + 0.8 * (1 - on) + settle(j, 0.05)
          p.y += (j % 2 == 0 ? 0.40 : -0.40) * (1 - on)
          p.rz = (dice(j, 7) - 0.5) * 0.5 * (1 - on)
          p.alpha = smooth(on * 1.8) * (1 - smooth(exit * 1.8))
          p.x *= 1 + exit * 1.2
          p.y *= 1 + exit * 1.2
          p.em *= 1 + exit * 0.5
          p.ink = j == star ? tones[1] : tones[0]
          put(words[j].text, p)
        }
      }
    case 14:  // Focus
      phrases { n, r, enter, exit in
        let slots = plan(r, asp * 1.58, 1.6, 1.0, false, 0.94)
        for (m, j) in r.enumerated() {
          let on = sung(j)
          let past = clamp(P - Double(j))
          let s = slots[m]
          var p = Pose(x: s.x, y: s.y, em: s.em * (0.90 + 0.18 * on - 0.12 * past + settle(j, 0.03)))
          p.soft = 0.075 * (1 - on) + 0.022 * past + 0.10 * exit
          p.ink = mix(mix(inks.dim * 1.15, main, on), second, past)
          p.alpha = enter * (1 - exit)
          put(words[j].text, p)
        }
      }
    case 15:  // Swarm
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.14), asp * 1.5)
        var p = Pose(em: em * breathe(j) * (1 + settle(j, 0.05)))
        p.ink = words[j].stress < 0.4 ? second : main
        let q = min(1, abs(d))
        p.alpha = 1 - smooth((q - 0.62) / 0.38)
        put(s, p) { i, n, l, g in
          let a = dice(j * 31 + i, d > 0 ? 1 : 2) * tau
          let own = pow(q, 0.8 + 0.6 * dice(i, j + 5))
          let reach = (0.6 + 0.8 * dice(j * 17 + i, 4)) * own / em
          g.move.x = Float(cos(a) * reach * 1.4 + l.x * own * 0.5)
          g.move.y = Float(sin(a) * reach)
          g.move.z = Float((dice(i, j) - 0.5) * 5 * own)
          g.move.w = Float(1 + (dice(i, 9) - 0.3) * own)
        }
      }
    case 16:  // Halo
      let radius = asp * 0.74
      let last = bounds.upperBound - 1
      let anchor = min(last, max(bounds.lowerBound, base))
      func room(_ j: Int) -> Double { min(0.92, depth(words[j].text, 0.46), 1.95 * radius / max(0.6, width(words[j].text))) }
      let em = lerp(room(anchor), room(min(last, anchor + 1)), f)
      let step = anchor + 1 <= last ? rail(anchor, anchor + 1) : 0
      let spin = f * step - settle(anchor, 0.12, 17, 6) * way(anchor)
      near(9, 9) { j, s, d in
        let x = rail(anchor, j) - spin
        guard abs(x * em / radius) < 3.3 else { return }
        var p = Pose(em: em, pivot: radius)
        p.ink = d < 0 ? mix(main, second, -d) : mix(main, second * 0.8, d)
        let tip = 0.05 * sin(t * 0.7)
        put(s, p) { i, n, l, g in
          let phi = (x + l.own) * em / radius
          let front = 0.5 + 0.5 * cos(phi)
          g.move.x = Float(-l.own)
          g.turn.y = Float(phi)
          g.word.y = Float(-0.30 * cos(phi) + 0.10 + tip * sin(phi) * 3)
          let shade = Float(0.10 + 0.90 * pow(front, 2.2))
          g.ink.x *= shade
          g.ink.y *= shade
          g.ink.z *= shade
          g.misc.x = cos(phi) > 0 ? 1 : 0
          g.ink.w *= Float(clamp((3.1 - abs(phi)) * 4))
        }
      }
    case 17:  // Cascade
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.16), asp * 1.55)
        var p = Pose(em: em)
        p.ink = words[j].stress < 0.4 ? second : main
        let a = scope != nil && j == bounds.lowerBound ? 9 : t - words[j].start
        let leave = j + 1 < bounds.upperBound ? t - words[j + 1].start : -1
        put(s, p) { i, n, l, g in
          let k = Double(i) / Double(max(1, n))
          let late = clamp((a - k * 0.10) / 0.13)
          let fall = 1 - pow(1 - late, 3)
          let after = max(0, a - k * 0.10 - 0.11)
          let hop = abs(sin(after * 15)) * exp(-after * 9) * 0.16
          let out = clamp((leave - (1 - k) * 0.03) / 0.12)
          g.move.y = Float((1 - fall) * 1.8 + hop * (late >= 1 ? 1 : 0) - out * out * 2.2)
          g.move.z = Float((1 - fall) * (dice(i, j) - 0.5) * 1.6 + out * (dice(j, i) - 0.5) * 1.4)
          g.ink.w *= a > 0 ? 1 : 0
          if out >= 1 { g.ink.w = 0 }
        }
      }
    case 18:  // Typist
      phrases { n, r, enter, exit in
        guard exit < 0.5 else { return }
        let slots = plan(r, asp * 1.55, 1.45, 0.80, false, 0.98)
        var cursor: Pose?
        for (m, j) in r.enumerated() {
          // The first letter of a staged phrase arrives with the camera, so the stage is never empty.
          let a = scope != nil && m == 0 ? max(0.0001, t - words[j].start) : t - words[j].start
          guard a > 0 else { continue }
          let text = words[j].text
          let gap = j + 1 < words.count ? words[j + 1].start - words[j].start : 0.5
          let units = type.shape(text, face, score.language).units
          // Some files give two words the same moment. Then there is no time to type, and all of it is there.
          let pace = max(0.0005, min(0.035 * Double(text.count), gap * 0.7) / Double(max(1, units)))
          let shown = Int(a / pace) + 1
          let s = slots[m]
          var p = Pose(x: s.x, y: s.y, em: s.em)
          p.ink = j == base || j == base + 1 && f > 0 ? main : second
          let back = way(j) < 0
          var edge = (back ? 1 : -1) * width(text) / 2
          put(text, p) { i, _, l, g in
            // Each key lands a little heavy.
            let hit = a - Double(i) * pace
            g.move.w = Float(1 + 0.28 * exp(-max(0, hit) * 26))
            if i >= shown { g.ink.w = 0 } else { edge = back ? min(edge, Double(l.rect.x) + 0.11) : max(edge, Double(l.rect.z) - 0.11) }
          }
          p.x += (edge + (back ? -0.14 : 0.14)) * s.em
          p.ink = inks.card
          cursor = p
        }
        if let c = cursor, Int(t * 2.4) % 2 == 0 || f > 0 { card(0.12, 0.86, c) }
      }
    case 19:  // Pulse
      near(1, 1) { j, s, d in
        let a = max(0, age(j))
        let em = min(depth(s, 0.60), fit(s, weigh(j, 1.12) + 0.10 * bass, asp * 1.5))
        var p = Pose(x: d * asp * 1.7 * way(j), em: em * (1 + 0.10 * hit))
        p.wave = 0.045 + 0.17 * exp(-a * 4) + 0.10 * bass
        p.phase = -t * 7
        p.ink = main
        p.alpha = 1 - smooth((abs(d) - 0.7) / 0.3)
        for k in 1...2 {
          var q = p
          q.phase -= Double(k) * 0.55
          q.y -= 0.055 * Double(k)
          q.ink = second * (1 - 0.35 * Double(k - 1))
          q.front = false
          put(s, q)
        }
        put(s, p)
      }
    case 21:  // Outline
      near(1, 1) { j, s, d in
        let em = fit(s, 0.80, asp * 1.6)
        for row in -2...2 {
          let n = Double(row)
          let dir = row % 2 == 0 ? 1.0 : -1.0
          var p = Pose(x: dir * d * asp * 2.1, y: -n * em * 0.80, em: em)
          p.x += dir * (0.03 * sin(t * 0.8 + n) - (d <= 0 ? settle(j, 0.10, 20, 8) : 0))
          p.ink = row == 0 ? main : second
          p.outline = row == 0 ? 0 : 0.018
          p.alpha = row == 0 ? 1 : 1.1 - 0.28 * abs(n)
          put(s, p)
        }
      }
    case 22:  // Tunnel
      near(1, 1) { j, s, d in
        let em = fit(s, 0.56, asp * 1.25)
        let roll = age(j) * 0.12
        for row in -4...4 {
          let a = (Double(row) + d * 3) * 0.40 + roll * 0.4
          guard abs(a) < 1.5 else { continue }
          let far = abs(a) / 1.5
          var p = Pose(em: em, rx: a, pivot: -1.05)
          p.ink = mix(main, second, far * 1.6)
          p.alpha = (1 - smooth((abs(d) - 0.4) / 0.6)) * (1 - 0.35 * far)
          put(s, p)
        }
      }
    case 23:  // Pendulum
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.10), asp * 1.4)
        let a = max(0, age(j))
        let sign = j % 2 == 0 ? 1.0 : -1.0
        var swing = sign * 0.34 * exp(-a * 3.4) * cos(a * 8.5)
        var drop = 0.0
        if d > 0 { swing = sign * (0.34 + 1.1 * d) }
        if d < 0 {
          swing -= sign * d * 0.8
          drop = d * d * 2.2
        }
        let arm = 1.15
        var p = Pose(x: sin(swing) * arm, y: arm - cos(swing) * arm - drop, em: em, rz: swing)
        p.ink = words[j].stress < 0.4 ? second : main
        p.alpha = 1 - smooth((abs(d) - 0.7) / 0.3)
        put(s, p)
      }
    case 24:  // Slice
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.30), asp * 1.6)
        for half in 0...1 {
          let side = half == 0 ? 1.0 : -1.0
          var p = Pose(x: side * d * asp * 1.9, em: em * breathe(j), shear: 0.06)
          // The halves shoot past each other, then lock with a hairline of offset.
          p.x += side * (0.012 - (d <= 0 ? settle(j, 0.16, 22, 9) : 0))
          if half == 0 { p.low = 0.02 } else { p.high = 0.02 }
          p.ink = half == 0 ? main : second
          p.alpha = 1 - smooth((abs(d) - 0.75) / 0.25)
          put(s, p)
        }
      }
    default:  // Globe
      near(3, 1) { j, s, d in
        let u = max(0, -d)
        let em = fit(s, weigh(j, 1.16), asp * 1.55) * pow(0.40, u)
        var p = Pose(em: em * (d > -0.5 ? breathe(j) : 1), globe: 0.62, tilt: 0.34)
        p.y = d > 0 ? -0.20 - 1.35 * d : -0.20 + 1.36 * (1 - pow(0.5, u))
        // Roll a little past the mark and back.
        p.y += d <= 0 && d > -1 ? settle(j, 0.09, 21, 9) : 0
        p.taper = 0.10 * (1 - min(1, u))
        p.ink = mix(main, second, u)
        p.alpha = d > 0 ? 1 - smooth((d - 0.6) / 0.4) : 1 - smooth((u - 2) / 0.7)
        p.em *= 1 + (d == 0 ? settle(j, 0.05) : 0)
        put(s, p)
      }
    }
  }
}
