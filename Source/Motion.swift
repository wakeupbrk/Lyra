import Foundation
import simd

let styles = [
  "Smart mix", "Globe", "Stack", "Drum", "Helix", "Slam", "Trail", "Rail", "Climb", "Rubber",
  "Reel", "Dive", "Marker", "Poster", "Focus", "Swarm", "Halo", "Cascade", "Typist", "Pulse",
  "Card", "Outline", "Tunnel", "Pendulum", "Slice",
  "Stretch", "Melt", "Voyage", "Duet", "Ribbon", "Soak", "Squeeze", "Wave",
  "Inflate", "Droplets", "Orbit",
]
let styleNotes = [
  "Listens to the song and moves to match", "Words roll over a sphere", "Before, now and next",
  "A rolling cylinder", "A spiral staircase", "Full-screen impact, with a shockwave", "Echoes chase the word",
  "One long tracking shot", "Diagonal steps", "Letters stretch and settle", "Letters roll into place",
  "Fly through each word", "A block follows the voice", "Type fills the frame",
  "Racks into focus", "Letters gather", "A ring of words", "Letters drop in", "Typed as it is sung",
  "Rides the bass", "Hard-cut colour cards", "Stacked outlines", "Rows bend away",
  "Swings from the top", "Two halves lock together",
  "The line fills the frame and makes room for each word", "Words melt into each other like mercury",
  "Fly through a world made of the song", "Two typefaces, set like a magazine", "The line flows along a ribbon",
  "Ink soaking into paper", "Words push each other out of the frame", "A wave runs through the letters",
  "Every word is blown up as it is sung", "Drops gather into words and fall apart again", "The camera flies around every word",
]
// Saved looks hold the number of a style, so a retired one keeps its place and is never offered:
// Stack and Card. A look that still asks for one opens with Smart mix.
let retired: Set<Int> = [2, 20]
// These run through the frame on purpose, so words may cross its edges.
let passing: Set = [7, 21, 22, 29]
let moves = styles.indices.filter { !retired.contains($0) }
// Smart mix casts each phrase from the styles that suit its length and pace, and among those takes
// one whose temperature is close to the song's at that moment.
private let solo = [35, 34, 5, 26, 31, 32, 10, 17, 9, 6, 15, 14, 23, 24, 30]
private let brief = [33, 35, 34, 25, 26, 27, 28, 31, 32, 1, 13, 5, 24, 3, 10, 9, 11, 8, 17, 6, 21, 14, 16, 4, 23, 15, 30]
private let full = [33, 34, 25, 28, 27, 29, 26, 30, 32, 1, 13, 12, 3, 7, 14, 5, 4, 8, 16, 11, 18]
private let rapid = [33, 25, 13, 12, 28, 3, 7, 1, 18]
// 0 for a lullaby, 1 for a drop. In the order of the styles above.
private let temper = [
  0.5, 0.35, 0.42, 0.50, 0.28, 0.98, 0.45, 0.52, 0.42, 0.68, 0.60, 0.74, 0.58, 0.72, 0.05, 0.22, 0.14,
  0.60, 0.26, 0.80, 0.90, 0.74, 0.80, 0.18, 0.92,
  0.70, 0.40, 0.55, 0.30, 0.36, 0.08, 0.90, 0.48,
  0.66, 0.38, 0.80,
]

// Styles that keep moving while a word holds.
let restless: Set<Int> = [4, 16, 19, 22, 26, 27, 29, 32, 35]
// Made for letters with a body. Other looks don't get them by themselves.
let bodily: Set<Int> = [33, 34, 35]
// Letters one can fly through: how good the hole is, and where it sits between left and right, bottom and top.
let holes: [Character: (rank: Int, x: Double, y: Double)] = [
  "O": (20, 0.5, 0.5), "0": (19, 0.5, 0.5), "o": (18, 0.5, 0.5), "D": (17, 0.48, 0.5), "Q": (16, 0.5, 0.52), "d": (15, 0.42, 0.36), "b": (14, 0.58, 0.36), "p": (13, 0.58, 0.64), "q": (12, 0.42, 0.64),
  "P": (11, 0.54, 0.68), "R": (10, 0.50, 0.68), "g": (9, 0.44, 0.66), "A": (8, 0.5, 0.42), "e": (7, 0.5, 0.64), "a": (6, 0.46, 0.34), "B": (5, 0.52, 0.31), "4": (4, 0.42, 0.44), "9": (3, 0.5, 0.65), "6": (2, 0.5, 0.35), "8": (1, 0.5, 0.31),
]
// Echoes, cards and swarms run together into one lump there.
let airy: Set<Int> = [6, 11, 12, 15, 16, 21, 22, 30]
// Styles whose letters are one liquid.
let molten: Set<Int> = [26]

struct Glyph {
  var uv = SIMD4<Float>(), rect = SIMD4<Float>(), move = SIMD4<Float>(0, 0, 0, 1)
  var word = SIMD4<Float>(), turn = SIMD4<Float>(), warp = SIMD4<Float>(), ink = SIMD4<Float>()
  var fx = SIMD4<Float>(), more = SIMD4<Float>(), misc = SIMD4<Float>()
  var cam = SIMD4<Float>(0, 0, 1, 0)  // pan x y, zoom, roll
  var uv2 = SIMD4<Float>(), life = SIMD4<Float>(), body = SIMD4<Float>(1, 0, 0, 0)  // see Stage.metal
  var fly = SIMD4<Float>(), whirl = SIMD4<Float>(), shard = SIMD4<Float>()  // how it leaves, see Break.swift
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
  var x = 0.0, y = 0.0, z = 0.0, em = 1.0, sx = 1.0, sy = 1.0  // z: towards the camera, after every turn
  var rx = 0.0, ry = 0.0, rz = 0.0, shear = 0.0
  var globe = 0.0, tilt = 0.0, arc = 0.0, wave = 0.0, phase = 0.0, taper = 0.0
  var depth = 0.0, pivot = 0.0, low = -9.0, high = 9.0
  var ink = SIMD3<Double>(1, 1, 1), alpha = 1.0
  var weight = 0.0, soft = 0.0, outline = 0.0
  var front = true
  var bend: Double?  // how wide the letters are drawn, 0...1, in a face that can
  var pump = 1.0  // how hard it is blown up, where letters have a body
  var gone = 0.0, heat = 0.0  // ink that has not soaked in yet; how strongly it is being sung
}
struct Slot { var x = 0.0, y = 0.0, em = 1.0, row = 0 }

final class Choreographer {
  let type: TypeCase
  var out = [Glyph]()
  var score = Score([])
  var font = "" {
    didSet {
      face = mixes[font] == nil && font != directorsCut ? font : ""
      if font != oldValue { setFor = nil }
    }
  }
  var way = directions[0] {
    didSet {
      if way != oldValue { (setFor, castFor) = (nil, nil) }
      pair = way.pair
    }
  }
  var face = ""  // what the phrase being staged is set in
  var pair = ("Editorial Italic", "Flex")  // the two faces of Duet
  var bends: ((Int) -> Double)?  // for the next word: how wide each of its letters is
  var fluid = true  // sizes follow the song
  var weight = 0.0, inks = Inks(), asp = 1.78, bass = 0.0, hit = 0.0
  var share = 1.0  // alpha of this shutter sample
  var solid = false  // the letters have a body, see Body.swift
  var stuff = 0  // what they are made of
  var first = 0  // how many glyphs the first shutter sample has
  private var stay = 1.0  // fades everything out as an instrumental break begins
  private var plans = [String: [Slot]]()
  init(_ type: TypeCase) { self.type = type }

  private var cam = Cam()
  private var scope: Range<Int>?  // one phrase only, when Smart mix stages it by itself
  private var casting = [Int](), castFor: ObjectIdentifier?

  // Whether the letters are drawn as one liquid now, and how willing they are to run together:
  // high is a crisp letter, low is mercury.
  func runs(_ chosen: Int, _ t: Double) -> Bool { molten.contains(style(chosen, t)) }
  func surface(_ t: Double) -> Double {
    let i = score.index(t)
    guard score.words.indices.contains(i) else { return 100 }
    let w = score.words[i]
    let a = t - w.start, half = w.length * 0.5
    let calm = 105.0, loose = 21.0
    return a < half ? lerp(calm, loose, smooth(a / half)) : lerp(loose, calm, 1 - exp(-(a - half) * 9))
  }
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
        // The direction's own moves, louder ones for the chorus, as long as they suit the length and pace.
        let hook = feel.hook.indices.contains(n) && feel.hook[n]
        let real = finish(way.finish).body || finish(way.loud).body
        let suits = (r.count == 1 ? solo : quick ? rapid : r.count < 4 ? brief : full).filter { real ? !airy.contains($0) : !bodily.contains($0) }
        var pool = (hook ? way.hook : way.verse).filter { suits.contains($0) }
        if pool.count < 2 { pool += (way.verse + way.hook).filter { suits.contains($0) && !pool.contains($0) } }
        // Few of its own can carry a fast line. Then those closest to its character join in, or a rap
        // verse would swing between the same two.
        let enough = quick ? 4 : 3
        if pool.count < enough {
          let own = way.verse.reduce(0) { $0 + temper[$1] } / Double(way.verse.count)
          pool += suits.filter { !pool.contains($0) }.sorted { abs(temper[$0] - own) < abs(temper[$1] - own) }.prefix(enough - pool.count)
        }
        let cue = feel.cue.indices.contains(n) && !quick ? feel.cue[n] : -1
        if cue > 0, !pool.contains(cue), n % 4 == 1 { pool.append(cue) }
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
    if font == directorsCut {
      guard score.phrases.indices.contains(n) else { return way.faces[0] }
      if setFor != ObjectIdentifier(score) {
        setFor = ObjectIdentifier(score)
        // The verses share the first faces, four lines each, and the chorus has the last to itself.
        let need = Faces.alphabets[score.language] ?? ""
        let all = score.phrases.map { score.words[$0].map(\.text).joined() }
        let latin = all.contains { $0.unicodeScalars.contains { Script.of($0) == .latin } }
        let mine = way.faces.filter { f in !latin || Faces.covers(displayFace(f, 24), need) }
        let faces = mine.isEmpty ? ["Flex"] : mine
        setting = score.phrases.indices.map { k in
          let hook = score.feel.hook.indices.contains(k) && score.feel.hook[k]
          return hook ? faces.last! : faces[(k / 4) % max(1, faces.count - 1)]
        }
      }
      return setting[n]
    }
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
    let long = score.words[i].text.isEmpty ? 0.7 : clamp(room * 0.8, 0.05, Feel.pick(score.feel.heat(n), 0.62, 0.30, 0.24) * min(1.5, score.feel.slack) * min(1.7, score.ramp.stretch))
    // Through the hole of a letter it takes longer, and most of that inside it.
    // A line that breaks up has been sung first, and its pieces still fall when the next one is there.
    let kind = turning(n)
    if kind == 2 && dive(n) != nil || kind == 7 {
      let long = clamp(room * 0.8, long, kind == 7 ? 0.95 : 0.78), x = clamp((t - score.words[i].time + (kind == 7 ? 0.56 : 0.92) * long) / long)
      return lerp(score.ramp.flat.value(x), x, 0.72)
    }
    return score.ramp.flat.value((t - score.words[i].time + score.ramp.anchor * long) / long)
  }
  // A held frame never quite stops: a slow push or pull with a trace of roll.
  private func drift(_ n: Int, _ t: Double, _ style: Int) -> Cam {
    guard score.phrases.indices.contains(n) else { return Cam() }
    let r = score.phrases[n]
    let from = score.words[r.lowerBound].time
    let to = r.upperBound < score.words.count ? score.words[r.upperBound].time : from + 4
    let v = clamp((t - from) / max(0.4, to - from)) * 2 - 1
    let way = dice(n, 41) > 0.35 ? 1.0 : -1.0
    // The camera obeys the graph as well: it rushes in, hangs, and rushes on.
    let hang = clamp(score.ramp.curve.hang / 0.1), rush = lerp(v, v * v * v, hang)
    let far = Feel.pick(score.feel.heat(n), 0.75, 1, 1.35) * (1 + 0.7 * hang)
    return Cam(
      x: 0.05 * (dice(n, 42) - 0.5) * rush * far, y: 0.035 * (dice(n, 43) - 0.5) * rush * far,
      zoom: (0.985 - 0.014 * hang + 0.03 * rush * way * min(1.6, far)) * reach(n, (v + 1) / 2, style) * (solid ? 0.955 : 1), roll: 0.035 * (dice(n, 44) - 0.5) * rush * far)
  }
  // How much of the frame phrase n takes. Before a louder line it already starts to grow.
  private func reach(_ n: Int, _ through: Double, _ style: Int) -> Double {
    guard fluid else { return 1 }
    // Globe, Helix, Climb, Slam and the styles that lay out a whole line fill the frame already; others are close.
    // Squeeze and Inflate swell beyond their own size.
    let most = [31, 33].contains(style) ? 0.93 : [1, 4, 5, 8, 12, 13, 14, 18, 25, 27, 28, 32, 34, 35].contains(style) ? 1 : [6, 9, 10, 11, 21, 23, 24, 26].contains(style) ? 1.06 : 1.14
    let own = min(most, score.feel.size(n))
    guard n + 1 < score.phrases.count, !score.words[score.phrases[n + 1].lowerBound].text.isEmpty else { return own }
    return own + 0.35 * max(0, min(most, score.feel.size(n + 1)) - own) * smooth(through)
  }
  // The camera can dive through the hole of a letter, with the next line waiting inside. Not on somebody's desktop.
  var afloat = false
  var forced: Int?  // for the checks: every line hands over this way
  private var seek: String?  // the word whose hole is wanted
  private var found: (at: SIMD2<Double>, size: Double)?  // that hole on the screen, and how large its letter is
  private var dives = [Int: String?](), divesFor: ObjectIdentifier?
  private func dive(_ n: Int) -> String? {
    guard n > 0, !afloat else { return nil }
    if divesFor != ObjectIdentifier(score) { (dives, divesFor) = ([:], ObjectIdentifier(score)) }
    let key = n * 2 + (solid ? 1 : 0)
    if let old = dives[key] { return old }
    // A paper card (style 12) would close the hole, and squeezed letters (25, 31) hardly have one.
    let fits = score.feel.heat(n) >= 0.32 && !score.words[score.phrases[n].lowerBound].text.isEmpty && cast(n - 1) != 31 && (solid || ![12, 25].contains(cast(n - 1)))
    // Only the last word is sure to be on the screen then.
    let last = score.words[score.phrases[n - 1].upperBound - 1].text.lowercased(), word = fits && last.contains { holes[$0] != nil } ? last : nil
    dives[key] = .some(word)
    return word
  }
  private func look(_ text: String, _ letter: Letter, _ g: Glyph) {
    guard let h = holes[Array(text)[letter.unit]] else { return }
    let c = SIMD2(lerp(Double(g.rect.x), Double(g.rect.z), h.x) + Double(g.move.x), lerp(Double(g.rect.y), Double(g.rect.w), h.y) + Double(g.move.y))
    let p = SIMD2(c.x * Double(g.word.z), c.y * Double(g.word.w)), size = Double(g.word.w * g.cam.z * g.ink.w)
    guard size > (found?.size ?? 0.02) else { return }
    let q = (spun(p, Double(g.turn.z)) + SIMD2(Double(g.word.x), Double(g.word.y))) / max(0.2, 1 - Double(g.misc.w) * 0.42)
    found = (spun(q, Double(g.cam.w)) * Double(g.cam.z) + SIMD2(Double(g.cam.x), Double(g.cam.y)), size)
  }
  private func spun(_ p: SIMD2<Double>, _ a: Double) -> SIMD2<Double> { SIMD2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y) }
  // Moves the camera of everything drawn since `from` through that hole. Returns where the hole is then.
  private func plunge(_ from: Int, _ v: Double, _ side: Double) -> SIMD2<Double>? {
    guard let hole = found else {
      for i in from..<out.count { out[i].cam.z *= Float(exp(1.9 * v)) }
      return nil
    }
    let z = exp(3.2 * pow(v, 1.35)), a = side * 0.42 * v * v, to = hole.at * pow(1 - v, 1.6)
    for i in from..<out.count {
      let c = to + spun(SIMD2(Double(out[i].cam.x), Double(out[i].cam.y)) - hole.at, a) * z
      out[i].cam = [Float(c.x), Float(c.y), out[i].cam.z * Float(z), out[i].cam.w + Float(a)]
    }
    return to
  }
  // Whether the line before n can come apart: not over somebody's desktop, not on a globe or a paper card, not in a pool.
  private func parts(_ n: Int) -> Bool {
    guard n > 0, !afloat, !score.words[score.phrases[n].lowerBound - 1].text.isEmpty else { return false }
    return ![1, 12].contains(cast(n - 1)) && (solid || !molten.contains(cast(n - 1)) && !molten.contains(cast(n)))
  }
  // How the camera gets from the line before n to n.
  func turning(_ n: Int) -> Int {
    let i = score.phrases[n].lowerBound
    let room = i > 0 ? score.words[i].time - score.words[i - 1].time : 1
    // Quiet passages melt into each other. The camera only throws itself around when the song does,
    // and a chorus always opens by flying in.
    let heat = score.feel.heat(n)
    let hook = score.feel.hook
    let opens = hook.indices.contains(n) && hook[n] && !hook[n - 1]
    // A last word with a good round hole is too good to pass by.
    if forced == nil, room > 0.45, n % 2 == 0, let w = dive(n), w.contains(where: { "o0dbqp".contains($0) }) { return 2 }
    // Otherwise the line goes the way its material does.
    if forced == nil, parts(n), room > 0.42, solid ? n % 4 != 3 && heat >= 0.2 : n % 2 == 1 && heat >= ([4, 5].contains(stuff) ? 0 : 0.3) { return 7 }
    return forced ??
      (room < 0.2 ? 5 : heat < 0.32 ? [6, 6, 3, 6, 2][n % 5] : opens ? 2
      : heat > 0.72 ? [0, 5, 2, 1, 4, 2, 0, 3][n % 8] : [2, 0, 3, 1, 4, 0, 2, 5, 1, 3, 0, 4][n % 12])
  }
  private func cut(_ n: Int, _ v: Double) -> (Cam, Cam, String?) {
    let i = score.phrases[n].lowerBound
    let room = i > 0 ? score.words[i].time - score.words[i - 1].time : 1
    var out = Cam()
    var into = Cam()
    if score.words[i].text.isEmpty {
      if turning(n) == 7 { return (out, into, nil) }
      // Into an instrumental break: sink back and let go.
      out.zoom = 1 - 0.12 * v
      out.alpha = 1 - v
      return (out, into, nil)
    }
    let side = n % 2 == 0 ? 1.0 : -1.0
    let kind = turning(n)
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
      if let word = dive(n) {
        out.alpha = 1 - smooth((v - 0.72) / 0.22)
        into.zoom = exp(-4.0 * (1 - v))
        into.roll = -side * 0.42 * (1 - v) * (1 - v)
        into.alpha = smooth((v - 0.12) / 0.2)
        return (out, into, word)
      }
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
    case 7:  // break up, see Break.swift
      into.zoom = lerp(0.78, 1, smooth((v - 0.22) / 0.78))
      into.alpha = smooth((v - 0.26) / 0.34)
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
    return (out, into, nil)
  }
  // True while anything moves fast enough to need a real shutter.
  func busy(_ t: Double, _ shutter: Double) -> Bool {
    let i = score.index(t)
    if abs(score.position(t) - score.position(t - shutter)) > 0.0016 { return true }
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
    guard chosen == 0 || mixes[font] != nil || font == directorsCut else {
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
    let (away, into, hole) = cut(next, v)
    var inside = SIMD2<Double>()
    for (k, c) in [(next - 1, away), (next, into)] where c.alpha > 0.004 {
      scope = score.phrases[k]
      cam = drift(k, t, chosen == 0 ? cast(k) : chosen) + c
      face = face(k)
      let from = out.count
      if k < next { (seek, found) = (hole, nil) } else { (cam.x, cam.y) = (cam.x + inside.x, cam.y + inside.y) }
      perform(chosen == 0 ? cast(k) : chosen, t)
      if k < next, turning(next) == 7 { burst(from, v, next, stuff) }
      if hole != nil, k < next {
        seek = nil
        inside = plunge(from, v, next % 2 == 0 ? 1 : -1) ?? inside
      }
    }
  }
  // Where the camera of Orbit stands. It drifts while a word is sung, and swings to the next.
  func orbit(_ t: Double) -> Double {
    let P = score.position(t), base = max(0, Int(floor(P + 1e-9))), f = max(0, P - Double(base))
    func held(_ j: Int) -> Double {
      guard score.words.indices.contains(j) else { return 0 }
      let w = score.words[j], a = max(0, t - w.start - w.length * score.ramp.land)
      return -0.46 + 0.86 * (1 - exp(-a * 0.8))
    }
    let far = 1.36, v = f < 0.5 ? pow(f * 2, 1.6) : 1 - pow(2 - f * 2, 1.6)
    return f <= 0 ? held(base) : f < 0.5 ? lerp(held(base), far, v) : lerp(-far, held(base + 1), v)
  }
  func width(_ s: String) -> Double { type.shape(s, face, score.language).width }
  // How much taller a word stands in this face than in Vega's own. Tall faces are set that much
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
      (limit ?? asp * 1.5) / (shaped.width + (cutOf(face) == nil ? 0 : 0.2)))
  }
  func put(
    _ text: String, _ p: Pose, _ each: ((Int, Int, Letter, inout Glyph) -> Void)? = nil
  ) {
    guard p.alpha > 0.004, p.em > 0.004, !text.isEmpty, p.front || !solid else { return }
    let moves = (p.bend != nil || bends != nil) && cutOf(face)?.flex != nil
    let shaped = moves
      ? type.flexed(text, face, score.language) { i in self.bends?(i) ?? p.bend! } : type.shape(text, face, score.language)
    var g = Glyph()
    g.word = [Float(p.x), Float(p.y), Float(p.em * p.sx), Float(p.em * p.sy)]
    g.turn = [Float(p.rx), Float(p.ry), Float(p.rz), Float(p.shear)]
    g.warp = [Float(p.globe), Float(p.arc), Float(p.wave), Float(p.phase)]
    // Ink meant for a bright card is too dark for a letter without one.
    let ink = solid && simd_reduce_max(p.ink) < 0.22 ? inks.main : p.ink
    g.ink = [Float(ink.x), Float(ink.y), Float(ink.z), Float(p.alpha * share * stay * cam.alpha)]
    g.fx = [Float(weight + p.weight), Float(p.soft), Float(p.outline), 0]
    g.more = [Float(p.depth), Float(p.pivot), Float(p.low), Float(p.high)]
    g.misc = [p.front ? 1 : 0, Float(p.tilt), Float(p.taper), Float(p.z)]
    g.cam = cam.packed
    g.life = [0, Float(p.gone), Float(dice(text.count, 77) * 40), carries ? 1 : 0]
    g.body.x = Float(p.pump)
    let best = seek == nil || text.lowercased() != seek ? nil : text.enumerated().filter { holes[$0.1] != nil }.max { holes[$0.1]!.rank < holes[$1.1]!.rank }?.0
    let mark = text.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFF } * 32
    for letter in shaped.letters {
      var one = g
      one.shard.w = Float(mark + letter.unit)
      one.fx.x += Float(letter.weight)
      one.uv = letter.uv
      one.uv2 = letter.uv2
      one.life.x = letter.blend
      one.rect = letter.rect
      each?(letter.unit, shaped.units, letter, &one)
      if letter.unit == best { look(text, letter, one) }
      out.append(one)
    }
  }
  // A round drop of the same stuff as the letters.
  var dry = false  // for the checks: letters only
  func drop(_ x: Double, _ y: Double, _ r: Double, _ ink: SIMD3<Double>, _ alpha: Double = 1) {
    guard !dry else { return }
    guard r > 0.003, alpha > 0.02 else { return }
    var g = Glyph()
    g.rect = [-1, -1, 1, 1]
    g.word = [Float(x), Float(y), Float(r / 0.42), Float(r / 0.42)]
    g.ink = [Float(ink.x), Float(ink.y), Float(ink.z), Float(alpha * share * stay * cam.alpha)]
    g.fx = [0, 0, 0, 2]
    g.more = [0, 0, -99, 99]
    g.misc = [1, 0, 0, 0]
    g.cam = cam.packed
    g.body.x = 1.1
    out.append(g)
  }
  // Drops thrown off a word the moment it is sung. They fly in an arc and shrink away.
  private func splash(_ j: Int, _ a: Double, _ x: Double, _ y: Double, _ wide: Double, _ high: Double, _ ink: SIMD3<Double>, _ many: Int) {
    guard solid, a > 0, a < 1.1 else { return }
    for k in 0..<many {
      let side = dice(j * 31 + k, 11) * 2 - 1, lift = dice(j * 31 + k, 12), late = 0.06 * dice(j * 31 + k, 13)
      let u = a - late
      guard u > 0 else { continue }
      let out = 1 - exp(-u * 3.2)
      let px = x + side * wide * 0.5 + side * (0.10 + 0.45 * lift) * out
      let py = y + (lift > 0.45 ? 1 : -1) * high * 0.42 + (lift - 0.25) * 1.05 * out - 1.15 * u * u
      drop(px, py, (0.014 + 0.036 * dice(j * 31 + k, 14)) * (1 - smooth((u - 0.35) / 0.65)) * smooth(u / 0.05), ink)
    }
  }
  // A paper card. The rectangle is given in em so it follows the same pose as its word.
  func card(_ w: Double, _ h: Double, _ p: Pose) {
    guard p.alpha > 0.004, !solid else { return }  // it would swallow the word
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
  func plan(_ range: Range<Int>, _ w: Double, _ h: Double, _ cap: Double, _ justify: Bool, _ lead: Double = 0.86, loud: Bool = false) -> [Slot] {
    let texts = score.words[range].map { loud ? caps($0.text) : $0.text }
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

  // ---- Letters that stretch ----
  // The largest a word may be set before its highest or lowest mark leaves the frame. Marks above and
  // below the letters make some scripts far taller than Latin capitals.
  private func headroom(_ s: String) -> Double { 0.94 / max(0.1, type.shape(s, face, score.language).reach) }
  static let cap = 0.716  // height of a capital in the stretching face, em
  func caps(_ s: String) -> String {
    guard s.unicodeScalars.contains(where: { [.latin, .greek, .cyrillic].contains(Script.of($0)) }) else { return s }
    return s.uppercased(with: Locale(identifier: score.language.isEmpty ? "en" : score.language))
  }
  // Styles made of stretching letters need a face that can.
  private func supple(_ body: () -> Void) {
    let old = face
    if cutOf(face)?.flex == nil || cutName(face) == "Climate" { face = "Flex" }
    body()
    face = old
  }
  // The title of a song opens in the manner of its direction.
  private var spans = [String: [Double]]()
  // How wide a word is at a place on the axis, in em.
  func wide(_ s: String, _ f: Double) -> Double {
    let key = face + "|" + s
    let all = spans[key] ?? type.widths(s, face, score.language)
    if spans[key] == nil {
      if spans.count > 600 { spans = [:] }
      spans[key] = all
    }
    let at = clamp(f) * Double(flexSteps - 1)
    let k = min(flexSteps - 2, Int(at))
    return lerp(all[k], all[k + 1], at - Double(k))
  }
  // How far along the axis the whole row must sit so that it is exactly this wide.
  func level(_ target: Double, _ total: (Double) -> Double) -> Double {
    var lo = -1.0, hi = 1.0
    for _ in 0..<16 {
      let mid = (lo + hi) / 2
      if total(mid) < target { lo = mid } else { hi = mid }
    }
    return (lo + hi) / 2
  }
  // Rows of about the same number of letters, two or three at most.
  private func rows(_ texts: [String]) -> [[Int]] {
    let sizes = texts.map { Double(max(2, $0.count)) }
    let total = sizes.reduce(0, +)
    let count = max(1, min(4, texts.count, Int((total / (asp > 1 ? 6.4 : 4)).rounded())))
    var out = [[Int]](), row = [Int](), used = 0.0
    for i in texts.indices {
      let goal = total * Double(out.count + 1) / Double(count)
      if !row.isEmpty, out.count < count - 1, used + sizes[i] / 2 > goal {
        out.append(row)
        row = []
      }
      row.append(i)
      used += sizes[i]
    }
    return out + [row]
  }

  // Shutter samples of a fast letter sit far apart and would show as stripes. Soften each one
  // by the distance to the next so they melt into a single smear.
  // How far the letters get while the shutter is open, and how often they cover the frame.
  // How many times over the first n letters cover the screen, counting only what is on it.
  func cover(_ n: Int) -> Double {
    var sum = 0.0
    for g in out.prefix(n) where g.ink.w > 0.01 || solid {
      let (s, k) = (sin(g.turn.z), cos(g.turn.z)), deep = max(0.2, 1 - g.misc.w * 0.42)
      var low = SIMD2<Float>(repeating: 1e9), high = -low
      for c in [SIMD2(g.rect.x, g.rect.y), SIMD2(g.rect.z, g.rect.y), SIMD2(g.rect.x, g.rect.w), SIMD2(g.rect.z, g.rect.w)] {
        let q = c + SIMD2(g.move.x, g.move.y), p = SIMD2(q.x * g.word.z, q.y * g.word.w)
        let at = (SIMD2(k * p.x - s * p.y, s * p.x + k * p.y) + SIMD2(g.word.x, g.word.y)) / deep * g.cam.z + SIMD2(g.cam.x, g.cam.y)
        (low, high) = (simd_min(low, at), simd_max(high, at))
      }
      if g.whirl.y != 0 { (low, high) = (low + SIMD2(g.fly.z, g.fly.w), high + SIMD2(g.fly.z, g.fly.w)) }
      let edge = SIMD2(Float(asp), 1), size = simd_max(simd_min(high, edge) - simd_max(low, -edge), .zero)
      // Of a letter in pieces, a glyph is only one of them.
      let bit = g.whirl.w == 0 ? 1 : min(1, abs(g.whirl.y * g.whirl.z) * (g.whirl.w > 0 ? 6 * g.whirl.w * g.whirl.w / max(0.01, (g.rect.z - g.rect.x) * (g.rect.w - g.rect.y)) : -2 * g.whirl.w / max(0.1, g.rect.w - g.rect.y)))
      sum += Double(size.x * size.y * bit) / (4 * asp)
    }
    return sum
  }
  func travel(_ n: Int) -> (Double, Double) {
    var far = 0.0, area = 0.0
    func corner(_ g: Glyph, _ right: Bool) -> SIMD2<Float> {
      let c = SIMD2(right ? g.rect.z : g.rect.x, right ? g.rect.w : g.rect.y) + SIMD2(g.move.x, g.move.y)
      let p = SIMD2(c.x * g.word.z, c.y * g.word.w)
      let (s, k) = (sin(g.turn.z), cos(g.turn.z))
      let deep = max(0.2, 1 - g.misc.w * 0.42)
      return (SIMD2(k * p.x - s * p.y, s * p.x + k * p.y) + SIMD2(g.word.x, g.word.y)) / deep * g.cam.z + SIMD2(g.cam.x + g.fly.z, g.cam.y + g.fly.w)
    }
    for i in 0..<n {
      let a = out[i]
      area += Double(abs((a.rect.z - a.rect.x) * (a.rect.w - a.rect.y) * a.word.z * a.word.w) * a.cam.z * a.cam.z) / (4 * asp)
    }
    guard out.count == 2 * n else { return (1, area) }
    for i in 0..<n {
      let a = out[i], b = out[i + n]
      if a.ink.w < 0.01 && b.ink.w < 0.01 { continue }
      let turns = Double(abs(a.turn.x - b.turn.x) + abs(a.turn.y - b.turn.y) + abs(a.move.z - b.move.z)) * Double(a.word.w) * 0.5
      far = max(far, Double(max(simd_distance(corner(a, true), corner(b, true)), simd_distance(corner(a, false), corner(b, false)))) + turns)
      if abs(a.ink.w - b.ink.w) > 0.1 { far = max(far, 0.05) }
    }
    return (far, area)
  }
  var carries = true  // this sample brings the surface of the letters along
  func smear(_ marks: [Int]) {
    guard marks.count > 2 else { return }
    let n = marks[1] - marks[0]
    func spot(_ g: Glyph) -> SIMD2<Float> {
      let c = SIMD2((g.rect.x + g.rect.z) / 2 + g.move.x, (g.rect.y + g.rect.w) / 2 + g.move.y)
      let p = SIMD2(g.word.x + c.x * g.word.z, g.word.y + c.y * g.word.w)
      return p * g.cam.z + SIMD2(g.cam.x + g.fly.z, g.cam.y + g.fly.w)
    }
    for k in 1..<marks.count - 1 where marks[k + 1] - marks[k] == n && marks[k] - marks[k - 1] == n {
      for i in 0..<n {
        let a = marks[k - 1] + i
        let b = marks[k] + i
        guard out[a].fx.w < 0.5, out[b].fx.w < 0.5, out[b].word.w > 0 else { continue }
        // A letter that is being stretched moves at its edges, not in the middle.
        let grow = abs((out[a].rect.z - out[a].rect.x) * out[a].word.z - (out[b].rect.z - out[b].rect.x) * out[b].word.z) / 2
        let gap = simd_distance(spot(out[a]), spot(out[b])) + grow * out[a].cam.z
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
    func age(_ j: Int) -> Double { t - words[j].start - words[j].length * score.ramp.land }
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
      return a <= 0 ? 0 : size * score.feel.bounce * Feel.pick(score.feel.heat(words[j].phrase), 0.40, 1, 1.25) * exp(-a * damp) * sin(a * rate)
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
    case 25:  // Stretch: what has been sung fills the frame, and the word being sung takes the most room
      supple {
        phrases { n, r, enter, exit in
          let W = asp * 1.80, H = 1.72, space = 0.17, lead = 0.075
          let texts = r.map { caps(words[$0].text) }
          let here = r.map { sung($0) }
          // Everything lets go slowly while the next word pushes in, and a held note goes on growing.
          let on = r.enumerated().map { k, j in
            here[k] * (1 - 0.94 * clamp(P - Double(j))) * (1 + settle(j, 0.10, 19, 7))
          }
          let grid = rows(texts)
          let share = grid.map { row in
            row.map { here[$0] }.max()! * (0.60 + 0.62 * row.map { on[$0] }.max()!)
          }
          let sum = max(0.001, share.reduce(0, +))
          let live = grid.indices.filter { share[$0] > 0.002 }
          let room = H - lead * Double(max(0, live.count - 1))
          var set = [(row: [Int], em: Double, base: Double)]()
          for k in live {
            let row = grid[k].filter { here[$0] > 0.002 }
            func total(_ f: Double) -> Double {
              row.reduce(-space) { $0 + here[$1] * (wide(texts[$1], f + 0.80 * on[$1]) + space) }
            }
            let em = min(room * share[k] / sum / Self.cap, W / max(0.2, total(-0.34)))
            set.append((row, em, level(W / em, total)))
          }
          let tall = set.reduce(0) { $0 + $1.em * Self.cap } + lead * Double(max(0, set.count - 1))
          var y = tall / 2 + (1 - enter) * -0.5 + exit * 2.3
          for (k, s) in set.enumerated() {
            y -= s.em * Self.cap / 2
            let widths = s.row.map { here[$0] * wide(texts[$0], s.base + 0.80 * on[$0]) * s.em }
            let gap = space * s.em
            let full = widths.reduce(0, +) + gap * (s.row.reduce(0) { $0 + here[$1] } - 1)
            // A lone short word can't reach the edges by itself; then it is stretched a little more.
            let k2 = min(1.22, max(1, W / max(0.01, full)))
            var x = -full * k2 / 2 * way(r.lowerBound)
            for (m, i) in s.row.enumerated() {
              let j = r.lowerBound + i
              let f = s.base + 0.80 * on[i]
              var p = Pose(x: x + way(r.lowerBound) * widths[m] * k2 / 2, y: y, em: s.em, sx: k2 * max(0.02, here[i]))
              p.alpha = smooth(here[i] * 3) * (1 - smooth(exit * 1.6))
              p.ink = mix(k % 2 == 0 ? main : second, j == base || f > 0.5 && j == base + 1 ? main : second, 0.7 + 0.3 * on[i])
              if on[i] > 0.4 { p.ink = mix(p.ink, main, on[i] * 2 - 0.8) } else { p.ink = mix(second, main, k % 2 == 0 ? 0.0 : 0.35) }
              p.heat = on[i]
              let held = words[j].held * smooth(max(0, age(j)) / 0.5) * on[i]
              let letters = Double(max(1, texts[i].count - 1))
              bends = { q in clamp(f + 0.16 * held * sin(t * 5.2 - Double(q) / letters * 5)) }
              put(texts[i], p)
              bends = nil
              x += way(r.lowerBound) * (widths[m] * k2 + gap * k2 * here[i])
            }
            y -= s.em * Self.cap / 2 + lead
          }
        }
      }
    case 26:  // Melt: drawn as one liquid, see pourFragment
      let arriving = min(bounds.upperBound - 1, base + 1)
      near(1, 1) { j, s, d in
        let em = fit(s, weigh(j, 1.26), asp * 1.62)
        // Every letter sets off for a letter of the other word, and that one comes from there.
        let other = d <= 0 ? arriving : base
        let v = d <= 0 ? min(1, -d) : min(1, d)
        let there = other != j && words.indices.contains(other) && !words[other].text.isEmpty ? words[other].text : s
        let goal = type.shape(there, face, score.language)
        let reach = fit(there, weigh(min(words.count - 1, max(0, other)), 1.26), asp * 1.62)
        var p = Pose(em: em * breathe(j))
        p.ink = words[j].stress < 0.4 ? second : main
        p.alpha = pow(1 - v, 0.75)
        let mine = type.shape(s, face, score.language).units
        let spots = (0..<max(1, goal.units)).map { u in
          let l = goal.letters.filter { $0.unit == u }
          return l.isEmpty ? 0 : l.reduce(0) { $0 + $1.own } / Double(l.count) * reach
        }
        put(s, p) { i, n, l, g in
          let at = spots[min(spots.count - 1, Int((Double(i) + 0.5) / Double(max(1, mine)) * Double(spots.count)))]
          let go = smooth(v)
          let sway = 0.011 * sin(t * 1.9 + Double(i) * 1.3)
          g.move.x = Float((at - l.own * em) / em * go)
          g.move.y = Float(sway / em + 0.20 * sin(v * .pi) * (dice(i, j + 3) - 0.5) * 2 / em)
          g.move.z = Float(0.03 * sin(t * 1.3 + Double(i) * 2.1))
          g.move.w = Float(1 - 0.25 * go)
        }
        // Drops thrown out and pulled back in.
        if d <= 0, d > -0.5 {
          let a = max(0, t - words[j].start)
          let far = (1 - exp(-a * 7)) * exp(-a * 2.1) * 2.1
          if far > 0.02, !score.words[j].text.isEmpty {
            for k in 0..<6 {
              let way = dice(j, k + 60) * tau, size = 0.10 + 0.24 * dice(k, j + 8)
              let wideX = min(asp * 0.8, type.shape(s, face, score.language).width * em / 2)
              var q = Pose(x: cos(way) * (wideX * 0.7 + far * 0.5), y: sin(way) * (0.16 + far * 0.75), em: size * 1.6)
              q.ink = k % 2 == 0 ? p.ink : second
              q.alpha = clamp(far * 3)
              put("•", q)
            }
          }
        }
      }
    case 27:  // Voyage: the words stand in a deep space and the camera flies from one to the next
      func place(_ j: Int) -> (SIMD3<Double>, Double, Double) {
        let side = j % 2 == 0 ? 1.0 : -1.0
        let yaw = side * (0.30 + 0.42 * dice(j, 51))
        return ([side * asp * (0.42 + 0.35 * dice(j, 52)), (dice(j, 53) - 0.5) * 1.5, -2.25 * Double(j)], yaw, (dice(j, 54) - 0.5) * 0.34)
      }
      let last = bounds.upperBound - 1
      let a = place(min(last, max(bounds.lowerBound, base))), b = place(min(last, max(bounds.lowerBound, base) + 1))
      let v = base >= last ? 0 : f
      var eye = a.0 + (b.0 - a.0) * v
      let yaw = lerp(a.1, b.1, v), roll = lerp(a.2, b.2, v)
      // The camera keeps gliding while a word holds.
      let hold = 1 - exp(-max(0, age(min(last, max(bounds.lowerBound, base)))) * 0.9)
      eye.z -= 0.24 * hold - 0.12
      eye.x += 0.05 * sin(t * 0.5)
      eye.y += 0.03 * sin(t * 0.7)
      near(2, 5) { j, s, d in
        let (X, turn, lean) = place(j)
        var q = X - eye
        let c = cos(-yaw), si = sin(-yaw)
        q = [c * q.x + si * q.z, q.y, -si * q.x + c * q.z]
        let c2 = cos(-roll), s2 = sin(-roll)
        q = [c2 * q.x - s2 * q.y, s2 * q.x + c2 * q.y, q.z]
        guard q.z < 2.05 else { return }
        var p = Pose(x: q.x, y: q.y, z: q.z, em: fit(s, weigh(j, 1.12), asp * 1.42) * (d <= 0 && d > -0.5 ? breathe(j) : 1))
        p.ry = turn - yaw
        p.rz = lean - roll
        p.ink = d > 0 ? mix(main, second, d * 1.4) : mix(main, second, -d)
        let deep = max(0, -q.z)
        p.ink *= 0.16 + 0.84 * exp(-deep * 0.34)
        // Sharp where the camera looks, soft in front of it and behind.
        p.soft = min(0.11, 0.030 * deep) + min(0.12, 0.11 * max(0, q.z - 0.25))
        p.alpha = (1 - smooth((q.z - 1.2) / 0.8)) * (1 - smooth((deep - 8.5) / 2.5))
        p.front = abs(d) < 0.5
        p.heat = 1 - min(1, abs(d))
        put(s, p)
      }
    case 28:  // Duet: the words that matter in a large written face, the small ones beside them
      phrases { n, r, enter, exit in
        let (loudFace, softFace) = pair
        let old = face
        let W = asp * 1.62
        let peak = r.max { words[$0].stress < words[$1].stress }!
        func large(_ j: Int) -> Bool { j == peak || words[j].stress > 0.60 }
        func dressed(_ j: Int) { face = large(j) ? loudFace : softFace }
        func size(_ j: Int) -> Double { large(j) ? 1 : 0.44 }
        func span(_ j: Int) -> Double {
          dressed(j)
          return width(words[j].text) * size(j)
        }
        // Rows end after a large word, or when they are full.
        var grid = [[Int]](), row = [Int](), used = 0.0
        for j in r {
          let w = span(j) + 0.20
          if !row.isEmpty, used + w > 3.5 || (large(j) && row.contains { large($0) }) {
            grid.append(row)
            (row, used) = ([], 0)
          }
          row.append(j)
          used += w
        }
        grid.append(row)
        let lengths = grid.map { row in row.reduce(-0.16) { $0 + span($1) + 0.16 } }
        let sizes = zip(grid, lengths).map { row, long in min(row.contains { large($0) } ? 1.85 : 1.15, W / max(0.3, long)) }
        let heights = zip(grid, sizes).map { row, em in em * (row.contains { large($0) } ? 0.96 : 0.54) }
        let k = min(1, 1.70 / heights.reduce(0, +))
        var y = heights.reduce(0, +) * k / 2
        for (m, row) in grid.enumerated() {
          let em = sizes[m] * k, h = heights[m] * k
          let full = (row.reduce(-0.16) { $0 + span($1) + 0.16 }) * em
          let slack = max(0, asp * 1.70 - full)
          let lean = grid.count == 1 ? 0 : [-0.42, 0.42, -0.12, 0.30][(m + n) % 4] * slack
          var x = lean - full / 2 * way(r.lowerBound)
          for j in row {
            dressed(j)
            let own = size(j) * em, w = span(j) * em
            let on = sung(j), late = max(0, age(j))
            var p = Pose(x: x + way(j) * w / 2, y: y - h / 2 - (large(j) || !row.contains { large($0) } ? 0 : (em - own) * 0.36), em: own)
            let come = scope != nil && j == r.lowerBound ? 1 : on
            p.gone = max(0, 1 - come * 1.15)
            p.y -= (1 - come) * 0.10 * em
            p.em *= 1 + (large(j) ? 0.05 * (1 - exp(-late * 1.2)) + settle(j, 0.03) : 0)
            p.alpha = smooth(come * 2.5) * (1 - smooth(exit * 1.8))
            p.ink = large(j) ? main : mix(inks.card, second, 0.35)
            p.heat = on * (1 - clamp(P - Double(j)))
            p.front = large(j) || solid
            put(words[j].text, p)
            x += way(j) * (w + 0.16 * em)
          }
          y -= h
        }
        face = old
      }
    case 29:  // Ribbon
      let last = bounds.upperBound - 1
      let anchor = min(last, max(bounds.lowerBound, base))
      let em = 0.70
      let step = anchor + 1 <= last ? rail(anchor, anchor + 1) : 0
      let slide = f * step - settle(anchor, 0.10, 15, 6) * way(anchor)
      // A band hanging in space, seen from the front. Returns place and slope at a distance along it.
      func band(_ s: Double, _ lane: Double) -> (SIMD3<Double>, Double, Double) {
        func at(_ s: Double) -> SIMD3<Double> {
          let w = s * 0.82 + lane * 0.35
          return [s * 0.90, 0.30 * sin(w * 1.15 + t * 0.30 + lane) + 0.10 * sin(w * 2.3 - t * 0.42) - 0.16 * s,
            0.42 * cos(w * 1.05 + t * 0.22 + lane * 0.7) - 0.28]
        }
        let p = at(s), q = at(s + 0.02)
        let e = (q - p) / 0.02
        return (p, atan2(e.y, e.x), -atan2(e.z, abs(e.x)))
      }
      for lane in [-1.0, 1.0, 0.0] {
        near(7, 7) { j, s, d in
          let x = rail(anchor, j) - slide * (lane == 0 ? 1 : 0.55) + lane * 1.3
          let wideS = width(s) * em
          guard abs(x * em) - wideS / 2 < asp * 1.7 else { return }
          var p = Pose(em: em)
          p.ink = lane != 0 ? second * 0.55 : d < 0 ? mix(main, second, -d * 1.3) : mix(main, inks.dim * 1.3, d * 1.3)
          p.outline = lane == 0 ? 0 : 0.012
          p.alpha = lane == 0 ? 1 : 0.55
          p.front = lane == 0
          p.heat = lane == 0 ? 1 - min(1, abs(d)) : 0
          put(s, p) { i, _, l, g in
            let (at, rz, ry) = band((x + l.own) * em, lane)
            g.move.x = Float(-l.own)
            g.word.x = Float(at.x)
            g.word.y = Float(at.y + lane * 0.74)
            g.misc.w = Float(at.z)
            g.turn.z = Float(rz)
            g.turn.y = Float(ry)
            let glow = Float(0.42 + 0.58 * clamp((at.z + 0.75) / 0.85))
            g.ink.x *= glow
            g.ink.y *= glow
            g.ink.z *= glow
            let big = Float(1 + 0.16 * (lane == 0 ? max(0, 1 - abs(d)) : 0))
            g.move.w = big
          }
        }
      }
    case 30:  // Soak: every word seeps into the paper and dries out again
      phrases { n, r, enter, exit in
        let slots = plan(r, asp * 1.60, 1.62, 1.16, false, 0.96)
        for (m, j) in r.enumerated() {
          let s = slots[m]
          let a = scope != nil && j == r.lowerBound ? 9 : t - words[j].start
          let slow = min(1.5, 0.45 + words[j].length * 3)
          let wet = smooth(a / slow)
          let past = clamp(P - Double(j))
          var p = Pose(x: s.x, y: s.y, em: s.em * (0.97 + 0.03 * wet))
          p.gone = a < 0 ? 1 : max((1 - wet) * 0.60, smooth(exit * 1.4) * 0.8)
          p.alpha = a < 0 ? 0 : smooth(a * 30 + 0.32) * (1 - smooth((exit - 0.74) * 3.8))
          p.ink = mix(main, second, past * 0.85)
          p.heat = 1 - past
          put(words[j].text, p)
        }
      }
    case 31:  // Squeeze: two words share the frame, and the new one pushes the old one out
      supple {
        let W = asp * 1.86, H = 1.78
        near(1, 1) { j, s, d in
          let word = caps(s)
          let v = d <= 0 ? 1 + d : 1 - d  // how much of the frame is its own
          guard v > 0.004 else { return }
          let still = d == 0
          let a = max(0, age(j))
          let push = still ? exp(-a * 8) * sin(a * 24) * 0.035 : 0
          let part = W * v - 0.05 * (1 - v)
          guard part > 0.02 else { return }
          let em = min(H / Self.cap, W / max(0.2, wide(word, 0.02)), headroom(word))
          let f = level(part / em, { self.wide(word, $0) })
          let own = wide(word, clamp(f)) * em
          let sx = min(part / max(0.01, own), 1.25)
          let ways = way(j) * (d <= 0 ? -1.0 : 1.0)
          // Long words are drawn a little taller than they were cut, so every word is as high as the frame.
          let high = min(1.45, max(1, H / (em * Self.cap)), max(1, headroom(word) / em))
          var p = Pose(x: ways * (W / 2 - part / 2), em: em, sx: sx * (1 + push), sy: high * (1 - push * 1.2))
          if still { p.x = 0 }
          p.alpha = smooth(v * 5)
          p.ink = j % 2 == 0 ? main : words[j].stress < 0.4 ? second : inks.card
          p.heat = v
          let n = Double(max(1, word.count - 1)), held = words[j].held * smooth(a / 0.6)
          bends = { q in clamp(f + 0.10 * held * sin(t * 4.6 - Double(q) / n * 5)) }
          put(word, p)
          bends = nil
        }
      }
    case 32:  // Wave: the letter being sung is the widest, and the wave moves on with the voice
      supple {
        near(1, 1) { j, s, d in
          let word = caps(s)
          let n = Double(max(1, word.count))
          let next = j + 1 < words.count ? words[j + 1].start : words[j].start + 1.6
          let long = max(0.18, min(1.9, next - words[j].start))
          let u = clamp((t - words[j].start - words[j].length * 0.35) / (long * 0.86))
          let c = lerp(-0.4, n - 0.6, d > 0 ? 0 : u)
          let tight = max(1.05, n * 0.17)
          func bend(_ i: Int) -> Double { 0.10 + 0.90 * exp(-pow((Double(i) - c) / tight, 2)) }
          let W = asp * 1.72
          let wideAll = type.flexed(word, face, score.language, bend).width
          let em = min(1.92, W / max(0.3, wideAll), headroom(word))
          var p = Pose(em: em * (1 + 0.6 * max(0, d)))
          p.y = d > 0 ? -2.3 * d * d : 2.3 * d * d
          p.alpha = 1 - smooth((abs(d) - 0.25) / 0.45)
          p.ink = words[j].stress < 0.4 ? second : main
          bends = bend
          put(word, p) { i, _, _, g in
            let near = Float(exp(-pow((Double(i) - c) / tight, 2)))
            let dim = 0.80 + 0.20 * near
            g.ink.x *= dim
            g.ink.y *= dim
            g.ink.z *= dim
          }
          bends = nil
        }
      }
    case 33:  // Inflate: the whole line hangs there slack, and the voice blows up one word after the other
      phrases { n, r, enter, exit in
        let slots = plan(r, asp * 1.58, 1.24, 1.4, true, 0.92, loud: true)
        let live = max(r.lowerBound, min(base, r.upperBound - 1))
        let push = max(0, settle(live, 0.5, 15, 5.5))
        let star = r.max { words[$0].stress < words[$1].stress }!
        for (m, j) in r.enumerated() {
          let s = slots[m], on = sung(j), over = settle(j, 0.5, 15, 5.5)
          var p = Pose(x: s.x, y: s.y, em: s.em * (0.90 + 0.10 * on + 0.20 * over))
          if j != live {
            // Its neighbours are shoved aside while it swells.
            let c = slots[live - r.lowerBound]
            let dx = s.x - c.x, dy = s.y - c.y, far = max(0.15, (dx * dx + dy * dy).squareRoot())
            p.x += dx / far * 0.075 * push * exp(-far * 1.1)
            p.y += dy / far * 0.075 * push * exp(-far * 1.1)
          }
          let held = words[j].held * smooth(max(0, age(j)) / 0.6) * (j == live ? 1 : 0)
          let hold: Double = 0.45 * held * (0.6 + 0.4 * sin(t * 7))
          p.pump = 0.16 + 0.84 * smooth(on) + 1.9 * max(0, over) + hold
          p.weight = 0.020 * over
          p.rz = 0.05 * over * (j % 2 == 0 ? 1 : -1) + 0.012 * sin(t * 1.1 + Double(j) * 1.7)
          p.y += 0.010 * sin(t * 1.3 + Double(j) * 2.1)
          let slack = solid ? 0.60 : 0.30, there = smooth(enter * 2.2 - Double(m) * 0.05), gone = 1 - smooth(exit * 1.7)
          p.alpha = lerp(slack, 1, smooth(on * 1.5)) * there * gone
          p.ink = mix(mix(inks.dim, second, 0.5), j == star ? main : m % 2 == 0 ? second : main, on)
          p.heat = on
          put(caps(words[j].text), p)
          splash(j, age(j), s.x, s.y, width(caps(words[j].text)) * s.em, s.em, p.ink, 4 + Int(words[j].stress * 7))
        }
      }
    case 34:  // Droplets: every letter is poured together from drops, and rains down when it is over
      near(1, 1) { j, s, d in
        let word = caps(s)
        let em = fit(word, weigh(j, 1.50), asp * 1.58)
        let letters = type.shape(word, face, score.language).letters
        let n = Double(max(1, letters.count))
        let on = d > 0 ? 1 - d : 1, off = d < 0 ? -d : 0
        let ink = words[j].stress < 0.4 ? second : main
        var p = Pose(em: em * breathe(j))
        p.ink = ink
        p.pump = 1 + 0.9 * max(0, settle(j, 0.5, 15, 5))
        func came(_ i: Int) -> Double { clamp(on * 1.45 - 0.45 * Double(i) / n) }
        func left(_ i: Int) -> Double { clamp(off * 1.5 - 0.5 * dice(j * 17 + i, 3)) }
        put(word, p) { _, _, l, g in
          let i = letters.firstIndex { $0.rect == l.rect } ?? 0
          g.ink.w *= Float(smooth((came(i) - 0.42) / 0.5) * (1 - smooth(left(i) * 1.9)))
          g.move.y -= Float(0.10 * left(i) * left(i))
        }
        for (i, l) in letters.enumerated() {
          let cx = Double(l.rect.x + l.rect.z) / 2 * em, cy = Double(l.rect.y + l.rect.w) / 2 * em
          let high = Double(l.rect.w - l.rect.y) * em, broad = Double(l.rect.z - l.rect.x) * em
          for k in 0..<5 {
            let q = j * 101 + i * 7 + k
            let ax = cx + (dice(q, 1) - 0.5) * broad * 0.36, ay = cy + (dice(q, 2) - 0.5) * high * 0.36
            let r = em * (0.030 + 0.050 * dice(q, 3))
            if d > 0 {
              // In from all around, fast at first, then drawn in.
              let v = came(i), a = dice(q, 4) * tau, far = 0.55 + 0.9 * dice(q, 5)
              let pull = 1 - pow(1 - clamp(v / (0.62 + 0.25 * dice(q, 6))), 2.6)
              let bow = sin(pull * .pi) * 0.22 * (dice(q, 7) - 0.5) + (1 - pull) * 0.05 * sin(t * 1.7 + Double(q))
              let lift = (1 - pull) * 0.06 * sin(t * 1.3 + Double(q) * 2.3)
              drop(lerp(cos(a) * far * asp, ax, pull) - sin(a) * bow, lerp(sin(a) * far, ay, pull) + cos(a) * bow + lift, r * smooth(v * 5) * (1 - 0.75 * smooth((v - 0.7) / 0.3)), ink)
            } else if off > 0 {
              let v = left(i)
              drop(ax + (dice(q, 8) - 0.5) * 0.5 * v, ay + 0.18 * v * dice(q, 9) - 2.3 * v * v, r * smooth(v * 6) * (1 - 0.5 * v), ink)
            }
          }
        }
      }
    case 35:  // Orbit: the camera flies around the word, and on the far side it has become the next
      let next = f > 0.5 && base + 1 < bounds.upperBound
      let j = next ? base + 1 : base
      if words.indices.contains(j), !words[j].text.isEmpty {
        let word = caps(words[j].text)
        let away: Double = 1 - 0.16 * bell((f - 0.5) / 0.3)
        let size: Double = fit(word, weigh(j, 1.72), asp * 1.60)
        var p = Pose(em: size * breathe(j) * away)
        p.ink = words[j].stress < 0.4 ? second : main
        p.pump = 1 + 0.8 * max(0, settle(j, 0.5, 15, 5))
        if !solid { p.ry = orbit(t) }
        put(word, p)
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
// 
