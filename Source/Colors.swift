import Foundation
import simd

// Colour reasoning happens in OKLCH: equal lightness looks equally bright, whatever the hue.
// Nothing here needs the app, so Tests/main.swift can check it.
typealias RGB = SIMD3<Double>
typealias Palette = [SIMD3<Float>]  // root, dominant, accent, high

struct LCH: Equatable {
  var l, c, h: Double  // lightness 0...1, chroma, hue in degrees
  init(_ l: Double, _ c: Double, _ h: Double) { (self.l, self.c, self.h) = (l, c, h) }
  init(_ rgb: RGB) {
    let v = oklab(rgb)
    let d = atan2(v.z, v.y) * 180 / .pi
    self.init(v.x, hypot(v.y, v.z), d < 0 ? d + 360 : d)
  }
  private var raw: RGB {
    let r = h * .pi / 180
    let a = c * cos(r)
    let b = c * sin(r)
    func cube(_ x: Double) -> Double { x * x * x }
    let p = cube(l + 0.3963377774 * a + 0.2158037573 * b)
    let q = cube(l - 0.1055613458 * a - 0.0638541728 * b)
    let s = cube(l - 0.0894841775 * a - 1.2914855480 * b)
    return [
      4.0767416621 * p - 3.3077115913 * q + 0.2309699292 * s,
      -1.2684380046 * p + 2.6097574011 * q - 0.3413193965 * s,
      -0.0041960863 * p - 0.7034186147 * q + 1.7076147010 * s,
    ]
  }
  private var fits: Bool {
    let v = raw
    return v.min() > -1e-4 && v.max() < 1.0001
  }
  // Too vivid for the screen: give up chroma, never hue or lightness.
  var fitted: LCH {
    var o = self
    o.l = clamp(l)
    if o.fits { return o }
    var lo = 0.0
    var hi = c
    for _ in 0..<14 {
      o.c = (lo + hi) / 2
      if o.fits { lo = o.c } else { hi = o.c }
    }
    o.c = lo
    return o
  }
  var rgb: RGB {
    let v = fitted.raw
    func g(_ x: Double) -> Double {
      let x = clamp(x)
      return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
    }
    return [g(v.x), g(v.y), g(v.z)]
  }
  static func peak(_ l: Double, _ h: Double) -> Double { LCH(l, 0.4, h).fitted.c }
}
func linear(_ c: RGB) -> RGB {
  func f(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
  return [f(clamp(c.x)), f(clamp(c.y)), f(clamp(c.z))]
}
func oklab(_ rgb: RGB) -> RGB {
  let c = linear(rgb)
  let p = cbrt(0.4122214708 * c.x + 0.5363325363 * c.y + 0.0514459929 * c.z)
  let q = cbrt(0.2119034982 * c.x + 0.6806995451 * c.y + 0.1073969566 * c.z)
  let s = cbrt(0.0883024619 * c.x + 0.2817188376 * c.y + 0.6299787005 * c.z)
  return [
    0.2104542553 * p + 0.7936177850 * q - 0.0040720468 * s,
    1.9779984951 * p - 2.4285922050 * q + 0.4505937099 * s,
    0.0259040371 * p + 0.7827717662 * q - 0.8086757660 * s,
  ]
}
func luminance(_ c: RGB) -> Double { simd_dot(linear(c), [0.2126, 0.7152, 0.0722]) }
func contrast(_ a: RGB, _ b: RGB) -> Double {
  let x = luminance(a) + 0.05
  let y = luminance(b) + 0.05
  return max(x, y) / min(x, y)
}
// Brightness ratio in the worst case of normal sight and full red, green or blue blindness
// (Machado 2009). Lead and support must stay apart even when their hues do not.
func apart(_ a: RGB, _ b: RGB) -> Double {
  let sights: [[RGB]] = [
    [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
    [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
    [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
    [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]],
  ]
  let x = linear(a)
  let y = linear(b)
  return sights.map { m in
    func see(_ c: RGB) -> Double {
      let v = RGB(simd_dot(m[0], c), simd_dot(m[1], c), simd_dot(m[2], c))
      return simd_dot(simd_clamp(v, .zero, .one), [0.2126, 0.7152, 0.0722]) + 0.05
    }
    let p = see(x)
    let q = see(y)
    return max(p, q) / min(p, q)
  }.min()!
}
func turnBetween(_ a: Double, _ b: Double) -> Double {
  (b - a + 540).truncatingRemainder(dividingBy: 360) - 180
}
// Travels around the wheel instead of through its grey middle.
func blend(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
  if t <= 0 || a == b { return a }
  if t >= 1 { return b }
  var x = LCH(a)
  var y = LCH(b)
  if x.c < 0.012 { x.h = y.h }
  if y.c < 0.012 { y.h = x.h }
  let d = turnBetween(x.h, y.h)
  let dip = 1 - 0.25 * sin(.pi * t) * abs(d) / 180
  return LCH(x.l + (y.l - x.l) * t, (x.c + (y.c - x.c) * t) * dip, x.h + d * t).rgb
}

struct Inks: Equatable {
  var main = RGB(1, 1, 1), second = RGB(1, 1, 1), card = RGB(1, 1, 1), paper = RGB(0, 0, 0)
  // Upcoming words: the lead at one fixed low lightness, so yellow and blue wait equally quietly.
  // Text on a card: the lead if it reads there, a deeper shade of it if that helps, else dark ink.
  // Both are worked out once, because the letters ask for them thousands of times a frame.
  var dim = RGB(0.42, 0.42, 0.42), onCard = RGB(0, 0, 0)
  init() {}
  init(main: RGB, second: RGB, card: RGB, paper: RGB) {
    (self.main, self.second, self.card, self.paper) = (main, second, card, paper)
    let m = LCH(main)
    dim = LCH(min(0.41, m.l * 0.6), m.c * 0.62, m.h).rgb
    if contrast(main, card) >= 3.2 {
      onCard = main
    } else {
      onCard = contrast(paper, card) > contrast(.one, card) ? paper : .one
      var deep = m
      while deep.l > max(0.45, m.l - 0.24), m.c > 0.08, !(75...135).contains(m.h) {
        deep.l -= 0.01
        if contrast(deep.rgb, card) >= 3.6 {
          onCard = deep.rgb
          break
        }
      }
    }
  }
  static func mix(_ a: Inks, _ b: Inks, _ t: Double) -> Inks {
    var o = Inks()
    o.main = blend(a.main, b.main, t)
    o.second = blend(a.second, b.second, t)
    o.card = blend(a.card, b.card, t)
    o.paper = blend(a.paper, b.paper, t)
    o.dim = blend(a.dim, b.dim, t)
    o.onCard = blend(a.onCard, b.onCard, t)
    return o
  }
}
// Everything one song or theme decides about colour.
struct Tone: Equatable {
  var glow: Palette, inks: Inks
  static func mix(_ a: Tone, _ b: Tone, _ t: Double) -> Tone {
    if t <= 0 { return a }
    if t >= 1 { return b }
    return Tone(
      glow: zip(a.glow, b.glow).map { SIMD3<Float>(blend(RGB($0), RGB($1), t)) },
      inks: .mix(a.inks, b.inks, t))
  }
}

// Where a hue looks both saturated and bright on black. Yellow needs light, blue needs depth.
private func ideal(_ h: Double) -> Double {
  let t: [(Double, Double)] = [
    (0, 0.66), (25, 0.65), (45, 0.71), (65, 0.78), (90, 0.85), (110, 0.87), (130, 0.84),
    (150, 0.79), (180, 0.80), (210, 0.78), (240, 0.72), (265, 0.66), (290, 0.66), (320, 0.68),
    (345, 0.67), (360, 0.66),
  ]
  let i = max(1, t.firstIndex { $0.0 >= h } ?? 1)
  let (a, b) = (t[i - 1], t[i])
  return a.1 + (b.1 - a.1) * (h - a.0) / (b.0 - a.0)
}
// The support to give a hue when its cover offers no second colour.
private func companion(_ h: Double) -> Double {
  let t: [(Double, Double)] = [
    (0, 68), (25, 78), (45, 86), (90, 56), (105, 62), (122, 152), (130, 168), (150, 192),
    (180, 238), (210, 256), (240, 208), (265, 226), (290, 340), (320, 12), (345, 52),
  ]
  return t.min { abs(turnBetween($0.0, h)) < abs(turnBetween($1.0, h)) }!.1
}
let moods = ["True", "Vivid", "Soft", "Mono"]

// What a cover says, before any mood is applied.
struct Cover {
  var lead, support, card: LCH
  var glow: [LCH]

  func tone(_ mood: Int = 0) -> Tone {
    var a = lead
    var b = support
    var k = card
    var g = glow
    switch mood {
    case 1:
      if a.c < 0.03 && b.c < 0.05 {
        // Nothing to amplify in a grey cover, so it earns one metal.
        b = LCH(0.77, 0.125, 80)
        g[2] = LCH(0.62, 0.11, 70)
        g[3] = LCH(0.80, 0.12, 82)
      } else {
        if a.c < 0.03 { (a, b) = (b, LCH(0.88, 0.02, b.h)) }
        // A support that sits above its lead must stay there, or gold and sand turn brown.
        let l = b.l > a.l ? min(0.75, ideal(a.h)) : ideal(a.h)
        a = LCH(l, LCH.peak(l, a.h) * 0.97, a.h)
        b.c = min(LCH.peak(b.l, b.h) * 0.95, max(0.12, b.c * 1.45))
        for i in 1...3 { g[i].c = max(g[i].c * 1.35, g[i].c > 0.03 ? 0.13 : 0) }
        g[2] = LCH(a.l * 0.94, a.c, a.h)
      }
    case 2:
      let above = b.l > a.l
      a = LCH(above ? min(0.76, a.l + 0.05) : a.l + (0.86 - a.l) * 0.5, a.c * 0.55, a.h)
      b = LCH(above ? 0.90 : b.l + (0.68 - b.l) * 0.5, b.c * 0.5, b.h)
      k.c *= 0.6
      for i in 1...3 { g[i] = LCH(g[i].l * 0.92, g[i].c * 0.5, g[i].h) }
    case 3:
      a = LCH(0.955, 0.008, a.h)
      b = LCH(0.68, 0.010, a.h)
      k = LCH(0.87, 0.008, a.h)
      for i in 0...3 { g[i].c *= 0.06 }
    default: break
    }
    return Tone(
      glow: g.map { SIMD3<Float>($0.rgb) }, inks: seal(a, b, k, LCH(0.15, min(0.03, g[0].c), g[0].h)))
  }
}
// Nudges lightness until every rule holds: both inks read on black and stay apart from each other.
func seal(_ lead: LCH, _ support: LCH, _ card: LCH, _ paper: LCH) -> Inks {
  var a = lead.fitted
  var b = support.fitted
  var k = card
  while contrast(a.rgb, .zero) < 5, a.l < 0.95 { a = LCH(a.l + 0.01, lead.c, a.h).fitted }
  func settle(_ step: Double) -> LCH? {
    var o = b
    for _ in 0..<60 {
      let c = o.rgb
      if contrast(c, .zero) >= 4.6, apart(a.rgb, c) >= 1.32 { return o }
      o = LCH(o.l + step, support.c, o.h).fitted
      if o.l > 0.94 || o.l < 0.56 { return nil }
    }
    return nil
  }
  let up = b.l >= a.l
  b = settle(up ? 0.01 : -0.01) ?? settle(up ? -0.01 : 0.01) ?? LCH(a.l > 0.76 ? 0.6 : 0.92, 0.03, b.h)
  // The card is the lightest thing on stage, unless the lead already is.
  if a.l > 0.93 { k.l = min(k.l, a.l - 0.08) } else if a.l > 0.82 { k.l = 0.985 }
  return Inks(main: a.rgb, second: b.rgb, card: k.rgb, paper: paper.rgb)
}

private struct Patch {
  var share: Double, lab: RGB
  var tone: LCH {
    let d = atan2(lab.z, lab.y) * 180 / .pi
    return LCH(lab.x, hypot(lab.y, lab.z), d < 0 ? d + 360 : d)
  }
}
// Square image, row by row, in sRGB. The same pixels always give the same answer.
func study(_ pixels: [RGB], _ n: Int) -> Cover {
  let labs = pixels.map(oklab)
  // Peel a flat frame off the picture. If the flatness never ends it is the picture.
  var frame = 0
  let limit = n / 5
  let first = labs[0]
  while frame < limit {
    var odd = 0
    for i in frame..<n - frame {
      for p in [frame * n + i, (n - 1 - frame) * n + i, i * n + frame, i * n + n - 1 - frame]
      where simd_distance(labs[p], first) > 0.07 { odd += 1 }
    }
    if odd * 50 > (n - 2 * frame) * 4 { break }
    frame += 1
  }
  if frame == limit { frame = 0 } else if frame > 0 { frame += 2 }  // the blurred edge goes too

  // Count colours in a coarse Lab grid, then let the big cells absorb their neighbours.
  var cells = [Int: (Double, RGB)]()
  var total = 0.0
  for y in frame..<n - frame {
    for x in frame..<n - frame {
      let c = labs[y * n + x]
      let dx = Double(x) / Double(n) - 0.5
      let dy = Double(y) / Double(n) - 0.5
      let w = 1 - 0.8 * (dx * dx + dy * dy)
      let key = Int(c.x * 14) * 10_000 + Int((c.y + 0.5) * 32) * 100 + Int((c.z + 0.5) * 32)
      let old = cells[key] ?? (0, .zero)
      cells[key] = (old.0 + w, old.1 + c * w)
      total += w
    }
  }
  func far(_ a: RGB, _ b: RGB) -> Double {
    let d = a - b
    return sqrt(d.x * d.x * 0.35 + d.y * d.y + d.z * d.z)
  }
  let order = cells.sorted { $0.value.0 != $1.value.0 ? $0.value.0 > $1.value.0 : $0.key < $1.key }
    .map { Patch(share: $0.value.0 / total, lab: $0.value.1 / $0.value.0) }
  var patches = [Patch]()
  for p in order {
    if let i = patches.indices.min(by: { far(patches[$0].lab, p.lab) < far(patches[$1].lab, p.lab) }),
      far(patches[i].lab, p.lab) < 0.055
    {
      let w = patches[i].share + p.share
      patches[i].lab = (patches[i].lab * patches[i].share + p.lab * p.share) / w
      patches[i].share = w
    } else {
      patches.append(p)
    }
  }
  patches = patches.filter { $0.share > 0.002 }

  func ramp(_ x: Double, _ a: Double, _ b: Double) -> Double { smooth((x - a) / (b - a)) }
  // How coloured something looks. Dark and pale tones cannot hold much chroma, so each is also
  // judged against the most its own lightness allows. Cream paper is still paper.
  func force(_ t: LCH) -> Double {
    guard t.l > 0.1, t.c > 0.012 else { return t.c * 0.5 }
    let v = 0.5 * t.c + 0.08 * min(1, t.c / max(0.03, LCH.peak(t.l, t.h)))
    return t.l > 0.8 && t.c < 0.06 && (50...110).contains(t.h) ? v * 0.6 : v
  }
  func area(_ h: Double) -> Double {
    patches.reduce(0) {
      let t = $1.tone
      return $0 + $1.share * ramp(force(t), 0.025, 0.055) * ramp(32 - abs(turnBetween(h, t.h)), 0, 20)
    }
  }
  func skin(_ t: LCH) -> Bool { (30...82).contains(t.h) && t.c < 0.125 && (0.42...0.9).contains(t.l) }
  func voice(_ p: Patch) -> Double {
    let t = p.tone
    let a = area(t.h)
    // A little weight for the patch itself keeps blurred edges between two colours from winning.
    let v = pow(a, 0.4) * pow(p.share / 0.1, 0.12) * min(1.35, force(t) / 0.14) * ramp(t.l, 0.12, 0.42)
    // A face is rarely the point, unless the whole cover is that colour.
    return skin(t) ? v * (0.35 + 0.65 * ramp(a, 0.45, 0.8)) : v
  }
  let dark = patches.min { $0.lab.x < $1.lab.x }!.tone
  let colored = patches.filter { force($0.tone) > 0.045 }
  let papers = patches.filter { $0.lab.x > 0.78 && $0.tone.c < 0.06 && force($0.tone) < 0.05 }
  let light = papers.reduce(0) { $0 + $1.share }
  // The ground: the largest thing that is not simply black, preferring colour to grey.
  let ground = patches.max {
    func pull(_ p: Patch) -> Double {
      p.share * (0.25 + min(1, p.tone.c / 0.1)) * (0.15 + ramp(p.lab.x, 0.1, 0.35))
    }
    return pull($0) < pull($1)
  }!.tone
  var root = LCH(min(0.15, dark.l * 0.6), min(0.045, max(dark.c, ground.c * 0.4)), dark.c > 0.02 ? dark.h : ground.h)
  root.l = max(0.09, root.l)
  func lit(_ t: LCH) -> LCH {
    t.c > 0.03 ? LCH(clamp(t.l, 0.40, 0.70), min(0.25, t.c * 1.2), t.h) : LCH(clamp(t.l, 0.3, 0.5), t.c, t.h)
  }

  func festive(_ a: Double, _ b: Double) -> Bool {
    let red = 5.0...50.0
    let green = 118.0...178.0
    return red.contains(a) && green.contains(b) || red.contains(b) && green.contains(a)
  }
  var pick = colored.max { voice($0) < voice($1) }
  if let p = pick, p.tone.h > 100,
    let red = colored.filter({ festive($0.tone.h, p.tone.h) && !skin($0.tone) }).max(by: { voice($0) < voice($1) }),
    voice(red) > voice(p) * 0.6
  {
    pick = red  // red and green in one cover: red speaks, green stays in the backdrop
  }
  let loud = pick.map(voice) ?? 0
  guard let pick, loud > 0.07 else {
    // Quiet covers: a cream or silver of their own temperature with a deeper metal beside it.
    var a = 0.0
    var b = 0.0
    for p in patches where p.lab.x > 0.25 { (a, b) = (a + p.lab.y * p.share, b + p.lab.z * p.share) }
    let c = hypot(a, b)
    var h = atan2(b, a) * 180 / .pi
    if h < 0 { h += 360 }
    if c < 0.011 {
      let warm = LCH(0.955, 0.012, 88)
      return Cover(
        lead: warm, support: LCH(0.68, 0.010, 80), card: LCH(0.87, 0.012, 88),
        glow: [LCH(root.l, 0.004, 80), LCH(0.40, 0.006, 80), LCH(0.56, 0.008, 80), LCH(0.76, 0.010, 85)])
    }
    let metal = LCH(0.68, clamp(c * 2.4, 0.05, 0.105), (40...110).contains(h) ? h - 14 : h)
    let cream = LCH(0.90, clamp(c * 1.2, 0.028, 0.062), h)
    return Cover(
      lead: cream, support: metal, card: LCH(0.985, 0.012, h),
      glow: [root, lit(ground), LCH(0.58, metal.c, metal.h), LCH(0.80, max(0.05, cream.c), h)])
  }

  var star = pick.tone
  // The hue is the family's average, so one odd patch cannot tint the lead.
  var lean = (0.0, 0.0)
  for p in colored where abs(turnBetween(star.h, p.tone.h)) < 24 {
    let d = turnBetween(star.h, p.tone.h)
    let w = p.share * force(p.tone)
    lean = (lean.0 + d * w, lean.1 + w)
  }
  star.h = (star.h + lean.0 / max(1e-9, lean.1) + 360).truncatingRemainder(dividingBy: 360)
  let share = area(star.h)
  func voiced(_ t: LCH) -> LCH {
    // Mostly the hue's best lightness, a little of the cover's own. Dusty covers stay dusty.
    let l = ideal(t.h) + clamp((t.l - ideal(t.h)) * 0.2, -0.03, 0.04)
    return LCH(l, min(LCH.peak(l, t.h) * 0.96, max(0.115, max(t.c, force(t)) * (t.l < 0.5 ? 1.65 : 1.35))), t.h)
  }
  var lead = voiced(star)
  if share < 0.012 && loud < 0.35 && colored.allSatisfy({ abs(turnBetween($0.tone.h, star.h)) < 40 }) {
    // One small spark on a grey cover stays one small spark.
    return Cover(
      lead: LCH(0.955, 0.010, 88), support: lead, card: LCH(0.87, 0.010, 88),
      glow: [root, lit(ground), LCH(lead.l * 0.94, lead.c, lead.h), LCH(0.74, 0.012, 85)])
  }

  let below = lead.l > 0.755
  func seat(_ h: Double) -> Double {
    below ? min(lead.l - 0.13, max(0.60, ideal(h))) : min(0.88, max(lead.l + 0.12, ideal(h)))
  }
  // A true second colour, if the cover has one that sits well next to the lead.
  func second(_ p: Patch) -> Double {
    let t = p.tone
    // Red with green is a holiday. The backdrop can hold both, the letters should not.
    if festive(star.h, t.h) && !skin(t) { return 0 }
    let d = abs(turnBetween(star.h, t.h))
    var v = voice(p) * (d < 28 ? 0 : d < 75 ? 1 : d < 105 ? 0.75 : 0.9)
    if (98...140).contains(t.h) && (t.c < 0.14 || star.h < 115) { v *= 0.35 }
    if (45...95).contains(t.h) { v *= 1.25 }
    v *= min(1, pow(p.share / 0.02, 0.4))  // slivers are usually the blur around an edge
    // Dark purple shown as pale lilac is no longer the cover's colour.
    return v * (1 - 0.8 * abs(t.l - seat(t.h)))
  }
  var support: LCH
  if let p = colored.max(by: { second($0) < second($1) }), second(p) > max(0.04, loud * 0.14) {
    let t = p.tone
    let clash = abs(turnBetween(star.h, t.h)) > 95 ? 0.72 : 0.95
    let l = seat(t.h)
    support = LCH(l, min(LCH.peak(l, t.h) * clash, clamp(max(t.c, force(t)) * 1.25, 0.075, 0.17)), t.h)
    if skin(t), t.h < 72 {
      support = LCH(0.88, 0.06, 74)  // skin beside a colour reads as warm sand, not as orange
    } else if below, (68...115).contains(t.h), !(68...115).contains(star.h) {
      support = LCH(0.88, min(support.c, 0.125), t.h)  // gold has to be light or it turns to mustard
    }
  } else if light > 0.035, let page = papers.max(by: { $0.share < $1.share })?.tone {
    // Colour with paper, white type or a pale dress: that is the partner.
    support = LCH(below ? 0.66 : 0.87, clamp(page.c, 0.006, 0.045), page.h)
  } else if (40...80).contains(star.h) {
    support = LCH(0.89, 0.065, 84)  // leather, wood and amber go with cream
  } else {
    let h = companion(star.h)
    let l = seat(h)
    support = LCH(l, min(LCH.peak(l, h) * 0.88, max(0.08, lead.c * 0.85)), h)
  }
  if below && support.l > lead.l { lead = LCH(min(lead.l, 0.745), lead.c, lead.h).fitted }
  let warmth = support.c > 0.03 ? support.h : 85
  return Cover(
    lead: lead, support: support, card: LCH(0.94, 0.035, warmth),
    glow: [
      root, lit(ground), LCH(lead.l * 0.94, lead.c, lead.h), LCH(max(0.74, support.l), support.c, support.h),
    ])
}
// A backdrop made from two chosen inks.
func halo(_ lead: RGB, _ support: RGB) -> Palette {
  let a = LCH(lead)
  let b = LCH(support)
  return [
    LCH(0.12, min(0.035, a.c), a.h), LCH(clamp(a.l * 0.72, 0.38, 0.6), a.c * 0.85, a.h),
    LCH(clamp(a.l * 0.94, 0.5, 0.8), a.c, a.h), LCH(clamp(b.l, 0.6, 0.84), b.c, b.h),
  ].map { SIMD3<Float>($0.rgb) }
}

struct Theme {
  let name: String, tone: Tone
  var colors: [[Double]] { [tone.inks.main, tone.inks.second].map { [$0.x, $0.y, $0.z] } }
  // Lead, support, card, then the glow: root, dominant, accent, high.
  init(_ name: String, _ hex: Int...) {
    func c(_ v: Int) -> RGB { RGB(Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)) / 255 }
    self.name = name
    let root = LCH(c(hex[3]))
    tone = Tone(
      glow: hex[3...].map { SIMD3<Float>(c($0)) },
      inks: Inks(
        main: c(hex[0]), second: c(hex[1]), card: c(hex[2]),
        paper: LCH(0.15, min(0.03, root.c), root.h).rgb))
  }
}
// Chosen like a theme, this one never stands still: see Model.journey.
let colorMix = "Color mix"
// Its stops, once around the colour wheel. Neighbours are close in hue, so every step between two
// of them is a clean colour too.
let wheel = ["Ember", "Sunset", "Gold", "Citrus", "Evergreen", "Lagoon", "Cobalt", "Violet", "Candy", "Cherry"]
  .map { n in themes.first { $0.name == n }!.tone }
let themes = [
  Theme("Ember", 0xF23D24, 0xE3A63A, 0xF9E4C2, 0x120503, 0xB4260F, 0xF0381C, 0xE8A033),
  Theme("Cherry", 0xF2355A, 0xF7B3AE, 0xFFE9E2, 0x12030A, 0x8E1038, 0xE82650, 0xF08A8A),
  Theme("Sunset", 0xFF9444, 0xDB569C, 0xFFE3CC, 0x12050F, 0x8A2A7A, 0xFF6A2B, 0xF24F86),
  Theme("Copper", 0xE07B4C, 0xEFCFA4, 0xFBEEDC, 0x0F0806, 0x7A3A22, 0xC9643A, 0xE0B07A),
  Theme("Gold", 0xEBC25A, 0xB07A2E, 0xFFF3D6, 0x0E0A04, 0x7A5316, 0xC98F2B, 0xF0D080),
  Theme("Taxi", 0xFFD21C, 0xF0701F, 0xFFF6D8, 0x0F0A02, 0xC97A06, 0xFFC400, 0xF0701F),
  Theme("Citrus", 0xCDEB3C, 0x3FA66A, 0xF5FADB, 0x050D06, 0x1F7A48, 0xB6DB2A, 0x4FC07A),
  Theme("Evergreen", 0x3FBF7A, 0xEBD9A2, 0xF7F0DA, 0x030D09, 0x0E5A3C, 0x2FA868, 0xD2B45E),
  Theme("Lagoon", 0x24D4C6, 0x4A8CF0, 0xDDF7F2, 0x020B12, 0x0B5C8A, 0x18BFB4, 0x3F7FF0),
  Theme("Glacier", 0xD4EEFF, 0x5CA0DA, 0xFBFDFF, 0x04090F, 0x2A5C8A, 0x7DBCE8, 0xD4EEFF),
  Theme("Cobalt", 0x4C80FF, 0xA9D6FF, 0xE6F2FF, 0x03061A, 0x1B39C8, 0x3B6CFF, 0x7FC0FF),
  Theme("Midnight", 0x7B86FF, 0xFFC36B, 0xFFF0D6, 0x050618, 0x2A2F96, 0x5B66F5, 0xF2A53F),
  Theme("Violet", 0x9C6CFF, 0xFFA6D6, 0xFBE6F5, 0x0A0418, 0x4E22B0, 0x8A55FF, 0xF27DC0),
  Theme("Candy", 0xFF4F98, 0xFFC46E, 0xFFEBD6, 0x15040E, 0xC02070, 0xFF3F8E, 0xFFB454),
  Theme("Signal", 0xF6F2E9, 0xF0402A, 0xD9D3C6, 0x0C0303, 0x8E1A10, 0xE83420, 0xC9C2B4),
  Theme("Bone", 0xF4F0E6, 0x98938A, 0xD6D1C5, 0x080807, 0x4A4843, 0x85817A, 0xD0CBBF),
]
