import AVFoundation
import AppKit
import MetalKit
import SwiftUI
import simd

extension Model {
  // --promo ui: Vega's own window over black and over grey, for the see-through controls in the film.
  func snapUI(_ out: URL) throws {
    typealias Grab = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { print("no capture"); return }
    let grab = unsafeBitCast(sym, to: Grab.self)
    NSApplication.shared.setActivationPolicy(.accessory)
    light.level = 2
    light.rotate = nil
    track = Track(name: "Midnight Drive", artist: "Vega", album: "", source: "Spotify", time: 30, playing: false)
    if let art = option("--cover") { coverImage = NSImage(contentsOfFile: art) }
    lines = parse("[00:01.00]City lights are calling")
    let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 1280, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    w.titleVisibility = .hidden
    w.titlebarAppearsTransparent = true
    w.appearance = NSAppearance(named: .darkAqua)
    w.contentView = NSHostingView(rootView: Studio())
    w.orderFront(nil)
    func stages(_ v: NSView) -> [Stage] { v.subviews.flatMap { ($0 as? Stage).map { [$0] } ?? stages($0) } }
    RunLoop.main.run(until: Date().addingTimeInterval(2.5))
    w.backgroundColor = .black
    for (name, mood) in [("auto", nil), ("hyped", 3)] as [(String, Int?)] {
      look.vibe = mood
      RunLoop.main.run(until: Date().addingTimeInterval(1.0))
      for s in stages(w.contentView!) where s.tile == nil { s.isHidden = true }
      RunLoop.main.run(until: Date().addingTimeInterval(0.3))
      guard let im = grab(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0 | 1 << 3)?.takeRetainedValue() else { print("nothing captured"); return }
      print(name, im.width, im.height)
      let d = CGImageDestinationCreateWithURL(out.appendingPathComponent("ui-\(name).png") as CFURL, "public.png" as CFString, 1, nil)!
      CGImageDestinationAddImage(d, im, nil)
      CGImageDestinationFinalize(d)
    }
    w.close()
  }
  func checkPromo(_ out: URL) throws {
    let what = option("--promo") ?? "sheet"
    if what == "ui" { return try snapUI(out) }
    let W = option("--width").flatMap { Int($0) } ?? 1920, H = option("--tall").flatMap { Int($0) } ?? 1080
    let promo = try Promo(W, H, URL(fileURLWithPath: option("--parts") ?? "."))
    let shots = option("--shots").flatMap { Int($0) } ?? 16
    if what == "sheet" {
      // --at takes beats
      let at = (option("--at") ?? "0").split(separator: ",").compactMap { Double($0) }
      let cols = option("--cols").flatMap { Int($0) } ?? 4, cw = option("--cell").flatMap { Int($0) } ?? 480, ch = cw * H / W
      let rows = (at.count + cols - 1) / cols
      let c = CGContext(data: nil, width: cols * (cw + 4), height: rows * (ch + 4), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.setFillColor(gray: 0.35, alpha: 1)
      c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
      c.interpolationQuality = .high
      for (k, b) in at.enumerated() {
        let im = autoreleasepool { promo.still(b * beat, shots) }
        c.draw(im, in: CGRect(x: k % cols * (cw + 4), y: (rows - 1 - k / cols) * (ch + 4), width: cw, height: ch))
      }
      try save(c.makeImage()!, out.appendingPathComponent((option("--name") ?? "sheet") + ".jpg"))
      return
    }
    // --promo film --at from,to (frames) --name part
    let span = (option("--at") ?? "0,\(Int((Promo.beats * beat * 60).rounded()))").split(separator: ",").compactMap { Int($0) }
    try promo.film(span[0], span[1], out.appendingPathComponent((option("--name") ?? "promo") + ".mp4"), shots)
  }
}

let beat = 60.0 / 140
func outExpo(_ x: Double) -> Double { x >= 1 ? 1 : x <= 0 ? 0 : (1 - pow(2, -10 * x)) / (1 - pow(2, -10)) }
func inExpo(_ x: Double) -> Double { 1 - outExpo(1 - x) }
func inOutExpo(_ x: Double) -> Double { x < 0.5 ? inExpo(2 * x) / 2 : 0.5 + outExpo(2 * x - 1) / 2 }
func inOut(_ x: Double) -> Double { let x = clamp(x); return x * x * x * (x * (6 * x - 15) + 10) }
func outBack(_ x: Double, _ s: Double = 1.7) -> Double { let u = clamp(x) - 1; return 1 + (s + 1) * u * u * u + s * u * u }
func spring(_ t: Double, _ f: Double = 9, _ d: Double = 5) -> Double { t <= 0 ? 0 : 1 - exp(-d * t) * (cos(f * t) + d / f * sin(f * t)) }
func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
func part(_ x: Double, _ a: Double, _ b: Double) -> Double { clamp((x - a) / (b - a)) }
func rnd(_ i: Int) -> Double { let v = sin(Double(i) * 127.1 + 311.7) * 43758.5453; return v - floor(v) }

final class Promo {
  private let art: CGImage
  static let beats = 104.0
  private static let cuts: [Double] = [8, 9, 10, 12, 16, 16.5, 17, 17.5, 20, 36, 48, 56, 57, 58, 59, 60, 66, 71, 72, 73, 74, 76, 84, 85, 86, 87, 88, 89, 90, 92]
  let r: Film, w: Double, h: Double, u: Double, tall: Bool
  private var plates = [String: Plate](), T = 0.0
  private let auto: MTLTexture, hyped: MTLTexture, icon: MTLTexture, arrow: MTLTexture
  private var strips = [String: (MTLTexture, Double, Double)]()

  init(_ W: Int, _ H: Int, _ parts: URL) throws {
    r = try Film(W, H)
    (w, h, tall) = (Double(W), Double(H), H > W)
    u = Double(min(W, H)) / 1080
    let film = r
    func load(_ n: String) -> CGImage {
      let s = CGImageSourceCreateWithURL(parts.appendingPathComponent(n) as CFURL, nil)!
      return CGImageSourceCreateImageAtIndex(s, 0, nil)!
    }
    auto = film.picture(Self.matte(load("ui-auto.png")))
    hyped = film.picture(Self.matte(load("ui-hyped.png")))
    icon = film.picture(load("icon.png"))
    art = load("cover.jpg")
    let c = CGContext(data: nil, width: 200, height: 280, bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let p = CGMutablePath()
    p.addLines(between: [(20, 262), (20, 52), (68, 96), (100, 22), (136, 38), (104, 110), (170, 112)].map { CGPoint(x: $0.0, y: $0.1) })
    p.closeSubpath()
    c.setLineJoin(.round)
    c.addPath(p); c.setStrokeColor(gray: 1, alpha: 1); c.setLineWidth(22); c.strokePath()
    c.addPath(p); c.setFillColor(gray: 0.02, alpha: 1); c.fillPath()
    arrow = film.picture(c)
  }
  // The controls were caught over black: what is dark there lets the picture through.
  private static func matte(_ im: CGImage) -> CGContext {
    let c = CGContext(data: nil, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: im.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
    let p = c.data!.assumingMemoryBound(to: UInt8.self)
    for y in 0..<im.height {
      for x in 0..<im.width {
        let q = p + (y * im.width + x) * 4, a = Double(x) / 2, b = Double(y) / 2
        let shelf = b > 670 && b < 754 && a > 29 && (a - 30).truncatingRemainder(dividingBy: 146.3) < 133 && a < 1262
        q[3] = shelf ? 255 : UInt8(min(255, Double(max(q[0], q[1], q[2])) * 1.7))
      }
    }
    return c
  }
  // A whole line of text as one picture, for the scenes with hundreds of them.
  private func strip(_ s: String) -> (MTLTexture, Double, Double) {
    if let k = strips[s] { return k }
    let row = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 120, weight: .semibold), .foregroundColor: NSColor.white]))
    let wide = CTLineGetTypographicBounds(row, nil, nil, nil)
    let c = CGContext(data: nil, width: Int(wide) + 16, height: 160, bitsPerComponent: 8, bytesPerRow: (Int(wide) + 16) * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.textPosition = CGPoint(x: 8, y: 42)
    CTLineDraw(row, c)
    let k = (r.picture(c), Double(c.width) / 120, 160.0 / 120)
    strips[s] = k
    return k
  }
  private func live(_ id: String, _ make: () -> Plate) -> MTLTexture? {
    if plates[id] == nil { plates[id] = make() }
    plates[id]!.draw(T)
    return plates[id]!.tex
  }
  // "word word|word word" with the beat every word lands on, counted from the start of the picture.
  private func lrc(_ rows: [[(Double, String)]]) -> String {
    func t(_ b: Double) -> String { let s = b * beat; return String(format: "%02d:%05.2f", Int(s) / 60, s.truncatingRemainder(dividingBy: 60)) }
    return rows.map { "[\(t($0[0].0))]" + $0.map { "<\(t($0.0))>\($0.1)" }.joined(separator: " ") }.joined(separator: "|")
  }
  private func full(_ id: String, _ word: String, _ at: Double, _ way: String, _ theme: String, _ style: Int = 0, scene: Int? = nil, stuff: Int? = nil, early: Double = 0.75, size: Double = 1) -> MTLTexture? {
    live(id) { Plate(Int(w), Int(h), lrc([[(0.25, word)], [(14, word)]]), way: way, style: style, stuff: stuff, scene: scene, theme: theme, size: size, start: (at - early) * beat) }
  }

  // MARK: the film, by the beat
  func scene(_ d: Double) {
    // A cut is a cut: no exposure of a frame looks across one.
    let here = T / beat + 1e-6, to = (T + d * 0.85 / 60) / beat
    let crossed = Self.cuts.contains { min(here, to) < $0 && $0 <= max(here, to) }
    let B = max(0, crossed ? here : to)
    r.lens = Lens()
    r.lens.b.w = Float(T)
    let kick = exp(-(B - floor(B)) * 5)  // falls from 1 on every beat
    switch B {
    case ..<8: hook(B)
    case ..<12: question(B)
    case ..<20: drop(B, kick)
    case ..<36: videos(B, kick)
    case ..<48: vibes(B, kick)
    case ..<60: velocity(B, kick)
    case ..<76: app(B, kick)
    case ..<84: clips(B, kick)
    case ..<92: numbers(B, kick)
    default: ending(B)
    }
  }
  private func flash(_ B: Double, _ at: Double, _ k: Double = 1, _ fall: Double = 3) {
    if B >= at { r.lens.flash.w = max(r.lens.flash.w, Float(min(1, k * exp(-(B - at) * fall)))) }
  }
  private func hook(_ B: Double) {
    let rows = ["this is how", "lyrics look", "in every", "single app"]
    let cur = B < 1 ? 0 : B < 4 ? floor(B) - 1 + outExpo((B - floor(B)) * 1.6) : B < 6 ? 3 + floor((B - 4) * 2) + outExpo(((B - 4) * 2).truncatingRemainder(dividingBy: 1) * 1.3) : 7 + pow(B - 6, 2.2) * 6
    let out = part(B, 5.6, 7.7), away = out * out * (3 - 2 * out), shut = part(B, 7.55, 7.9)
    let size = 92.0 * u, step = 128.0 * u
    let zoom = mix(1 + 0.02 * B, 0.17, away)
    r.group(Spot3(0, 0, 0, rz: -16 * away * away, sx: zoom * mix(1, 1.6, shut), sy: zoom * mix(1, 0.004, inExpo(shut)))) {
      let sides = out > 0 ? 6 : 0
      for c in -sides...sides {
        let far = Double(abs(c)), seen = c == 0 ? 1 : part(out, 0.05 * far, 0.05 * far + 0.25)
        if seen <= 0 { continue }
        for j in -30...44 where c != 0 || out > 0 || abs(Double(j) - cur) < 7 {
          let text = c == 0 && j >= 0 && j < 4 ? rows[j] : j < 0 && c == 0 ? "" : "line after line"
          if text.isEmpty { continue }
          let (tex, lw, lh) = strip(text)
          let y = (cur - Double(j)) * step + (c % 2 == 0 ? 0 : step / 2) * away
          let near = max(0, 1 - abs(Double(j) - cur))
          let x0 = (tall ? -0.40 : -0.30) * w * (1 - away) - lw * size / 2 * away
          let alpha = mix(mix(0.24, 1, near), 0.55 + 0.45 * rnd(c * 97 + j), away) * seen
          r.image(tex, lw * size, lh * size, Spot3(x0 + lw * size / 2 + Double(c) * 800 * u, y), alpha: alpha)
        }
      }
    }
    if B > 7.7 {
      let k = part(B, 7.7, 7.98)
      r.box(w * 1.2 * (1 - inExpo(k)), 5 * u, Spot3(), [1, 1, 1, 1])
    }
    r.lens.b.y = Float(part(B, 6.8, 7.6) * 0.35)
    r.lens.a.x = Float(0.004 + 0.05 * away)
    r.lens.a.z = 0.2
  }
  private func question(_ B: Double) {
    let b = B - 8
    func enter(_ at: Double) -> Double { outExpo((b - at) * 1.5) }
    if b < 1 {
      let k = enter(0)
      r.say("what if", "Instrument Italic", 250 * u, Spot3(s: mix(1.35, 1, k) + 0.03 * b), track: 0) { i, n in (Spot3(0, -60 * self.u * (1 - outExpo((b - Double(i) * 0.05) * 1.6))), part(b, Double(i) * 0.05, Double(i) * 0.05 + 0.15)) }
    } else if b < 2 {
      let k = enter(1)
      r.say("you could", "wide", (tall ? 150 : 190) * u, Spot3(s: mix(0.8, 1, k) + 0.03 * (b - 1))) { i, n in (Spot3(0, 0, 0, sx: 1, sy: outExpo((b - 1 - Double(i) * 0.03) * 2)), 1) }
    } else {
      // The word gets wider the longer it is held, and then swallows the picture.
      let k = inOut(part(b, 2, 3.35)), go = part(b, 3.35, 4)
      let wd = (mix(30, 150, k) / 3).rounded() * 3
      let face = "flex:\(Int(wd))", size = (tall ? 0.31 : 0.315) * w * mix(1.3, 1, k)
      let shake = 5 * u * part(b, 2.6, 4)
      let zoom = pow(34, go * go * go)
      r.group(Spot3(shake * sin(B * 91), shake * cos(B * 77), s: zoom * (mix(1.4, 1, enter(2))))) {
        r.say("FEEL", face, size, Spot3(-0.02 * w * go, 0), [1, 1, 1, 1], track: mix(-0.03, 0.0, k))
        r.say("it?", "Instrument Italic", 190 * u, Spot3(w * (tall ? 0.30 : 0.34), -(tall ? 0.20 : 0.33) * h * (tall ? 1 : 1)), alpha: part(b, 2.9, 3.0) * (1 - part(b, 3.5, 3.7)))
      }
      r.lens.a.x = Float(0.004 + 0.05 * part(b, 2.6, 4))
      r.lens.a.y = Float(0.25 * go)
    }
    r.lens.a.z = 0.3
  }
  private func drop(_ B: Double, _ kick: Double) {
    if B < 16 {
      let b = B - 12
      // It whips round to itself on the second and the third beat.
      // The cover turns in behind it, the way every song opens in a solid look.
      let tex = live("v0") {
        let p = Plate(Int(w), Int(h), lrc([[(0.25, "Vega"), (2.62, "Vega"), (3.62, "Vega")]]), way: "Quicksilver", style: 35, theme: "Glacier", start: 11.25 * beat)
        p.stage.hung = (NSImage(cgImage: art, size: NSSize(width: art.width, height: art.height)), 1.05 * beat)
        return p
      }
      let s = 1.02 + 0.22 * exp(-b * 2.6) + 0.035 * kick + 0.015 * b
      r.image(tex, w, h, Spot3(6 * u * sin(B * 60) * exp(-b * 2), 0, 0, rz: 2.5 * exp(-b * 2.2), s: s))
      flash(B, 12, 1, 3.2)
      r.lens.a.x = Float(0.006 + 0.07 * exp(-b * 2.4) + 0.012 * kick)
      r.lens.a.y = Float(0.16 * exp(-b * 3) + (b > 3.6 ? inExpo((b - 3.6) / 0.4) * 0.3 : 0))
      return
    }
    if B >= 17.5 { return shatter(B) }
    let looks: [(String, String, Int)] = [("Balloon", "Candy", 25), ("Nightdrive", "Violet", 31), ("Jelly", "Citrus", 25)]
    let k = min(2, Int((B - 16) * 2)), b = (B - 16) * 2 - Double(k), l = looks[k]
    let tex = full("v\(k + 1)", "Vega", 16 + Double(k) / 2, l.0, l.1, l.2, early: 1.1)
    let side = k % 2 == 0 ? 1.0 : -1.0, e = outExpo(b * 1.4)
    r.image(tex, w, h, Spot3(0, 0, 0, rz: side * 5 * (1 - e), s: mix(k % 3 == 2 ? 0.86 : 1.34, 1.04, e) + 0.03 * b))
    r.lens.a.x = Float(0.005 + 0.05 * exp(-b * 4))
    r.lens.a.y = Float(0.14 * exp(-b * 6))
    flash(b, 0, 0.35, 9)
  }

  // Frozen on the half beat, broken on the beat: fast, then almost still, then everything flies at the camera.
  private func shatter(_ B: Double) {
    let crack = 2.162  // when the ice breaks, on the clock of its own picture
    let tex = live("ice") {
      let p = Plate(Int(w), Int(h), "[00:00.10]Vega|[00:12.00]run", way: "Ice", style: 25, theme: "Lagoon", start: 0)
      p.stage.motion.forced = 7
      p.clock = { t in
        let b = t / beat - 18
        if b < 0 { return crack + b * 0.55 * beat }
        if b < 0.3 { return crack + 0.27 * outExpo(b / 0.3 * 0.8) }
        if b < 1.45 { return crack + 0.27 + 0.13 * (b - 0.3) / 1.15 }
        return crack + 0.40 + 0.13 * pow((b - 1.45) / 0.55, 1.7)
      }
      return p
    }
    let b = B - 17.5, c = B - 18, go = inExpo(part(B, 19.4, 20))
    let hit = c > 0 ? exp(-c * 6) : 0
    r.image(tex, w, h, Spot3(9 * u * sin(B * 83) * hit, 7 * u * cos(B * 71) * hit, 0, rz: -4 * exp(-b * 6) + (c > 0 ? 2.2 * c : 0) + 10 * go, s: 1.04 + 0.30 * exp(-b * 9) + (c > 0 ? 0.10 * outExpo(c * 1.5) + 0.05 * c : 0) + 2.3 * go))
    r.lens.a.x = Float(0.005 + 0.04 * exp(-b * 8) + 0.07 * hit + 0.05 * go)
    r.lens.a.y = Float(0.16 * hit + 0.35 * go)
    flash(b, 0, 0.35, 9)
    flash(B, 18, 0.75, 7)
  }

  private let shotsAt: [(Double, String, String, String, Int)] = [
    (20, "every", "Poster", "Taxi", 25), (21, "song", "Jelly", "Cherry", 25), (22, "gets", "Nightdrive", "Cobalt", 31), (22.5, "its", "Ice", "Lagoon", 25),
    (23, "own", "Quicksilver", "Gold", 35), (25, "video", "Balloon", "Candy", 25),
  ]
  private func videos(_ B: Double, _ kick: Double) {
    if B < 27 {
      let k = shotsAt.lastIndex { $0.0 <= B + 0.14 } ?? 0
      func shot(_ k: Int) -> MTLTexture? {
        let s = shotsAt[k]
        // The camera flies through the O of "own", and "music" is inside it.
        if s.1 == "own" {
          return live("s\(k)") {
            let p = Plate(Int(w), Int(h), lrc([[(0.8, "own")], [(1.95, "music")], [(14, "music")]]), way: s.2, style: 25, theme: s.3, start: (s.0 - 0.8) * beat)
            p.stage.motion.forced = 2
            return p
          }
        }
        return full("s\(k)", s.1, s.0, s.2, s.3, s.4, early: 0.8) }
      // Every cut is a hard push, in turn from the right, below, the left and above.
      let at = shotsAt[k].0, p = k == 0 ? 1 : inOutExpo(part(B, at - 0.14, at + 0.22))
      let way: [(Double, Double)] = [(1, 0), (0, -1), (-1, 0), (0, 1)]
      let (dx, dy) = way[k % 4], s = 1.0 + 0.035 * kick + 0.02 * max(0, B - at)
      if p < 1 { r.image(shot(k - 1), w, h, Spot3(-dx * w * p, -dy * h * p, s: 1.03)) }
      r.image(shot(k), w, h, Spot3(dx * w * (1 - p), dy * h * (1 - p), s: k == 0 ? s + 0.3 * exp(-(B - 20) * 5) : s))
      r.lens.a.x = Float(0.005 + 0.035 * sin(.pi * p) + 0.01 * kick)
      flash(B, 20, 0.6, 5)
      return
    }
    // The camera pulls out: it was one of many, all alive.
    let words = ["run it back", "all night long", "turn it up", "one more time", "don't let go", "louder now", "stay with me", "here we go", "hold on", "feel alive", "never enough", "city lights", "so far away", "lose control"]
    let ways = ["Quicksilver", "Poster", "Jelly", "Ice", "Nightdrive", "Magma", "Balloon", "Throne", "Dream", "Sketch", "Balloon", "Pigment", "Quicksilver", "Jelly"]
    let inks = ["Glacier", "Signal", "Cherry", "Lagoon", "Violet", "Ember", "Gold", "Bone", "Cobalt", "Taxi", "Sunset", "Citrus", "Copper", "Evergreen"]
    let cols = tall ? 3 : 5, rowsN = tall ? 5 : 3, mid = cols * rowsN / 2
    let go = inOutExpo(part(B, 26.95, 29.6)), dive = inExpo(part(B, 34.6, 36))
    let sway = B - 27
    let s = mix(1.04 + 0.035 * kick, tall ? 0.40 : 0.30, go) * (1 + 0.012 * kick * go) + 0.004 * sway * go
    let gapX = w * 1.05, gapY = h * 1.07
    r.group(Spot3(mix(0, -0.10 * w + 0.022 * w * sway, go), mix(0, 0.02 * h, go), dive * w * 0.98, rx: 24 * go * (1 - dive), ry: (-20 + 3.2 * sway) * go * (1 - dive), rz: 8 * go * (1 - dive), s: s)) {
      var n = 0
      for row in 0..<rowsN {
        for col in 0..<cols {
          let i = row * cols + col, x = Double(col - cols / 2) * gapX, y = Double(rowsN / 2 - row) * gapY
          if i == mid {
            r.image(full("s5", "video", 25, "Balloon", "Candy", 25, early: 0.8), w, h, Spot3(x, y), round: 40 * u * go)
            continue
          }
          let k = n
          n += 1
          let bits = words[k].split(separator: " ").map(String.init)
          let tex = live("w\(k)") {
            Plate(tall ? 486 : 800, tall ? 864 : 450, lrc((0..<7).map { j in bits.enumerated().map { (Double(j) * 2 + Double($0.offset) * 0.5 + 0.2, $0.element) } }), way: ways[k], theme: inks[k], start: (25.6 + Double(k % 4) * 0.25) * beat)
          }
          let late = 1 - outExpo(part(B, 27.6 + 0.05 * Double(k), 29.8 + 0.05 * Double(k)))  // they fly in from behind and outside
          r.image(tex, w, h, Spot3(x * (1 + 0.9 * late), y * (1 + 0.9 * late), late * -900 * u), round: 40 * u * go, alpha: 1)
        }
      }
    }
    let dark = part(B, 30.7, 31.1) * (1 - part(B, 34.5, 35))
    r.box(w * 1.1, h * 1.1, Spot3(), [0, 0, 0, 1], alpha: 0.58 * dark)
    if B >= 31, B < 35 {
      let b = B - 31, off = inExpo(part(B, 34.4, 35))
      let n = min(18, Int(outExpo(b / 1.1) * 18.4))
      let big = (tall ? 520.0 : 470) * u
      r.group(Spot3(0, off * h * 0.9, s: mix(1.5, 1, outExpo(b * 1.6)) + 0.02 * b)) {
        r.say("\(max(1, n))", "wide", big, Spot3(tall ? 0 : -0.20 * w, tall ? 0.10 * h : 0), track: -0.05)
        let e = outExpo((b - 0.5) * 1.3)
        if b > 0.5 { r.say("looks,", "Instrument Italic", 200 * u, Spot3(tall ? 0 : 0.18 * w + 90 * u * (1 - e), tall ? -0.09 * h : 0.075 * h), track: 0, alpha: e) }
        let f = outExpo((b - 1) * 1.3)
        if b > 1 { r.say("picked for every song", "semi", 58 * u, Spot3(tall ? 0 : 0.18 * w + 90 * u * (1 - f), tall ? -0.17 * h : -0.09 * h), alpha: f) }
      }
      r.lens.a.x = Float(0.005 + 0.05 * exp(-b * 4))
    }
    r.lens.a.y = Float(0.12 * sin(.pi * go) + 0.3 * dive)
    r.lens.c.z = Float(1 - part(B, 35.6, 36))
  }

  private let moods: [(Vibe, String, String, Int, String)] = [
    (.sad, "Velvet", "Midnight", 33, "miss you"), (.calm, "Dream", "Glacier", 34, "breathe"), (.happy, "Balloon", "Candy", 36, "good morning"), (.hyped, "Nightdrive", "Ember", 37, "LET'S GO"), (.dark, "Throne", "Bone", 39, "run"),
  ]
  private func vibes(_ B: Double, _ kick: Double) {
    if B < 38.2 {
      let b = B - 36, off = inExpo(part(B, 37.6, 38.2))
      let e = outExpo(b * 1.3), size = (tall ? 140.0 : 190) * u
      let up = tall ? 0.055 * h : 0
      r.group(Spot3(0, off * h * 0.7, s: 1 + 0.02 * b)) {
        r.say("it knows the", "semi", size * 0.8, Spot3(tall ? 0 : -0.145 * w, up + 60 * u * (1 - e)), alpha: e) { i, n in (Spot3(0, -90 * self.u * (1 - outExpo((b - Double(i) * 0.03) * 1.3))), part(b, Double(i) * 0.03, Double(i) * 0.03 + 0.12)) }
        let f = outExpo((b - 0.85) * 1.6)
        if b > 0.85 { r.say("vibe", "Instrument Italic", size * 1.75, Spot3(tall ? 0 : 0.27 * w, tall ? -up * 1.1 : 0, s: mix(1.7, 1, f)), ink(0xFF8A3C), ink(0xFF3F8E), track: 0, alpha: part(b, 0.85, 0.95)) }
      }
      r.lens.a.x = Float(0.004 + 0.04 * exp(-max(0, b - 0.9) * 5) * (b > 0.9 ? 1 : 0))
      if B < 37.6 { return }
    }
    let n = 5, long = tall ? h : w, thin = 0.105
    let shutAll = inOutExpo(part(B, 47.25, 48))
    // How open each panel is: every two beats the next one takes the room.
    var open = [Double](repeating: 0, count: n)
    for i in 0..<n {
      let a = 38 + 2 * Double(i)
      let come = i == 0 ? 1 : inOutExpo(part(B, a - 0.22, a + 0.34)), leave = i == n - 1 ? 0 : inOutExpo(part(B, a + 1.78, a + 2.34))
      open[i] = come * (1 - leave)
    }
    let spare = 1 - thin * Double(n)
    var at = -long / 2
    for i in 0..<n {
      let (v, way, theme, bg, words) = moods[i], a = 38 + 2 * Double(i)
      let size = long * (thin + spare * open[i]), gap = 10 * u, mid = at + size / 2
      at += size
      let bits = words.split(separator: " ").map(String.init)
      let pw = tall ? 1080 : 1090, ph = tall ? 1010 : 1080
      let tex = live("m\(i)") {
        Plate(pw, ph, lrc([bits.enumerated().map { (0.5 + Double($0.offset) * (bits.count > 1 ? 0.6 : 0), $0.element) }, [(7, "…")]]), way: way, style: v == .hyped ? 31 : v == .dark ? 5 : v == .happy ? 33 : 0, scene: bg, theme: theme, vibe: v, start: (a - 0.55) * beat)
      }
      let rise = outExpo(part(B, 37.7 + 0.09 * Double(i), 38.9 + 0.09 * Double(i)))
      let panelW = tall ? w - 2 * gap : size - gap, panelH = tall ? size - gap : h - 2 * gap
      let flat = mix(1, 0.0055 * (1080 * u) / (tall ? panelH : panelH) * 1.0, shutAll)
      let uw = min(1, panelW / (Double(pw) * u)), uh = min(1, panelH / (Double(ph) * u))
      let throb = v == .hyped ? 1 + 0.05 * kick * open[i] : 1
      let px = tall ? 0 : mid, py = tall ? -mid : 0
      let slide = (1 - rise) * (tall ? w : h) * 1.1
      r.image(tex, panelW * throb, panelH * throb * flat, Spot3(tall ? (i % 2 == 0 ? slide : -slide) : px, tall ? py * (1 - shutAll) : (i % 2 == 0 ? -slide : slide)), round: 26 * u * (1 - shutAll), dim: mix(0.36, 1, open[i]) + shutAll * 3,
        uv: [Float(0.5 - uw / 2), Float(0.5 - uh / 2), Float(uw), Float(uh)])
      // Closed panels are only colour: no pieces of words behind the names.
      if newFrame, open[i] < 0.98 { fog(tex, true) }
      if open[i] < 0.98, let tex, let soft = fogged[ObjectIdentifier(tex as AnyObject)] {
        r.image(soft, panelW * throb, panelH * throb * flat, Spot3(tall ? (i % 2 == 0 ? slide : -slide) : px, tall ? py * (1 - shutAll) : (i % 2 == 0 ? -slide : slide)), round: 26 * u * (1 - shutAll), alpha: clamp(1 - open[i] * 2.2), dim: 0.5 + shutAll * 3,
          uv: [Float(0.5 - uw / 2), Float(0.5 - uh / 2), Float(uw), Float(uh)])
      }
      let o = (1 - shutAll * 2) * rise
      if o > 0 {
        let c = tall ? Spot3(-w / 2 + 70 * u, py - panelH / 2 + 56 * u) : Spot3(px - panelW / 2 + 46 * u, -h / 2 + 62 * u)
        if open[i] > 0.02 { r.say(v.name.lowercased(), "Instrument Italic", 74 * u, c, align: 0, track: 0, alpha: open[i] * o) }
        let slim = 1 - open[i] * 3
        if slim > 0 { r.say(v.name.lowercased(), "semi", 46 * u, tall ? Spot3(0, py) : Spot3(px, 0, rz: 90), alpha: slim * o * 0.9) }
      }
    }
    let hy = 44.0, dk = 46.0
    if B > hy, B < dk { r.lens.a.x = Float(0.006 + 0.03 * kick); r.lens.a.y = Float(0.05 * kick) }
    r.lens.a.z = Float(0.35 + 0.8 * shutAll)
  }

  // MARK: velocity
  private func velocity(_ B: Double, _ kick: Double) {
    let hot = ink(0xFF6A3C), pale: Ink = [1, 1, 1, 1]
    if B < 56 {
      let gw = (tall ? 0.84 : 0.66) * w, gh = (tall ? 0.36 : 0.56) * h
      let grow = outBack(part(B, 48.05, 49.3), 1.2)
      let p1 = inOut(part(B, 49.6, 50.4)), p2 = inOut(part(B, 50.6, 51.4))
      let c = (mix(0.33, 0.04, p1), mix(0.33, 0.78, p1), mix(0.67, 0.96, p2), mix(0.67, 0.22, p2))
      func bez(_ s: Double) -> (Double, Double) {
        let a = 3 * (1 - s) * (1 - s) * s, b = 3 * (1 - s) * s * s, e = s * s * s
        return ((a * c.0 + b * c.2 + e - 0.5) * gw, (a * c.1 + b * c.3 + e - 0.5) * gh * grow)
      }
      let ride = part(B, 52, 55.6), play = inOut(part(B, 51.6, 52.4)), leave = inExpo(part(B, 55.3, 56))
      let dot = bez(ride)
      let zoom = mix(1, tall ? 1.5 : 1.9, play) + leave * 6
      let mid = tall ? -0.12 * h : 0
      r.group(Spot3(0, mid * (1 - play * 0.6), rx: -14 * play, ry: 10 * play * (1 - 2 * ride), s: zoom)) {
        r.group(Spot3(-dot.0 * play, -dot.1 * play)) {
          let see = part(B, 48.3, 49.2)
          for i in 0...24 {
            let x = (Double(i) / 24 - 0.5) * gw * 2
            r.box(1.6 * u, gh * 2.2 * outExpo(see * 1.4 - Double(i % 6) * 0.05), Spot3(x, 0), pale, alpha: i % 4 == 0 ? 0.16 : 0.07)
          }
          for i in 0...14 { r.box(gw * 2.2 * outExpo(see * 1.4 - Double(i % 5) * 0.05), 1.6 * u, Spot3(0, (Double(i) / 14 - 0.5) * gh * 2), pale, alpha: i % 7 == 0 ? 0.16 : 0.07) }
          // The line that was the panels a moment ago.
          let n = 90, wideNow = mix(w * 1.1 / gw, 1, outExpo(part(B, 48, 49)))
          var old = bez(0)
          old.0 *= wideNow
          for i in 1...n {
            var q = bez(Double(i) / Double(n))
            q.0 *= wideNow
            let dx = q.0 - old.0, dy = q.1 - old.1, len = hypot(dx, dy), done = Double(i) / Double(n) <= ride && play > 0
            let col = done ? hot : pale
            let thick = 9 * u / mix(1, 1.4, play)
            r.shade(len + thick, thick, Spot3((q.0 + old.0) / 2, (q.1 + old.1) / 2, 0, rz: atan2(dy, dx) * 180 / .pi), hot, 16 * u, round: thick / 2, alpha: done ? 0.10 : 0.0, light: true)
            r.box(len + thick, thick, Spot3((q.0 + old.0) / 2, (q.1 + old.1) / 2, 0, rz: atan2(dy, dx) * 180 / .pi), col, round: thick / 2)
            old = q
          }
          let hands = outExpo(part(B, 49.2, 49.8)) * (1 - part(B, 51.7, 52.1))
          if hands > 0 {
            for (a, b) in [((0.0, 0.0), (c.0, c.1)), ((1.0, 1.0), (c.2, c.3))] {
              let x0 = (a.0 - 0.5) * gw, y0 = (a.1 - 0.5) * gh, x1 = x0 + ((b.0 - 0.5) * gw - x0) * hands, y1 = y0 + ((b.1 - 0.5) * gh - y0) * hands
              r.box(hypot(x1 - x0, y1 - y0), 3.5 * u, Spot3((x0 + x1) / 2, (y0 + y1) / 2, rz: atan2(y1 - y0, x1 - x0) * 180 / .pi), ink(0xFFD21C), alpha: hands)
              r.box(26 * u, 26 * u, Spot3(x1, y1), ink(0xFFD21C), round: 5 * u, alpha: hands)
              r.box(22 * u, 22 * u, Spot3(x0, y0, rz: 45), pale, alpha: hands)
            }
            let on = B < 50.5, x = (on ? c.0 : c.2) - 0.5, y = (on ? c.1 : c.3) - 0.5
            let hop = inOut(part(B, 50.35, 50.6)), hx = mix(c.0 - 0.5, c.2 - 0.5, hop), hy = mix(c.1 - 0.5, c.3 - 0.5, hop)
            _ = (x, y)
            r.image(arrow, 50 * u, 70 * u, Spot3(hx * gw + 22 * u, hy * gh - 30 * u + 260 * u * (1 - outExpo(part(B, 49, 49.6)))), alpha: hands)
          }
          if play > 0 {
            r.shade(1, 1, Spot3(dot.0, dot.1), hot, 60 * u, alpha: 0.9 * play, light: true)
            r.box(36 * u * play, 36 * u * play, Spot3(dot.0, dot.1, s: 1 + 0.3 * kick), pale, round: 18 * u)
          }
        }
      }
      let head = 1 - part(B, 51.6, 51.9)
      if head > 0 {
        let e = outExpo((B - 48.4) * 1.2), y = (tall ? 0.24 : 0.39) * h, x = -(tall ? 0.42 : 0.33) * w
        r.say("velocity", "Instrument Italic", 150 * u, Spot3(x - 60 * u * (1 - e), y), align: 0, track: 0, alpha: e * head)
        r.say(String(format: "%.2f  %.2f  %.2f  %.2f", c.0, c.1, c.2, c.3), "mono", 30 * u, Spot3(-x, tall ? 0.19 * h : y - 10 * u), hot, align: 1, track: 0, alpha: part(B, 49.3, 49.6) * head)
      }
      // What the graph says, the word does.
      if play > 0.5, B < 55.95 {
        let y = tall ? 0.24 * h : 0.0
        func word(_ s: String, _ a: Double, _ z: Double, _ fast: Bool) {
          guard B >= a, B < z else { return }
          let k = part(B, a, z)
          if fast {
            r.say(s, "Flex Italic", 420 * u, Spot3(mix(1.5, -1.5, k) * w, y), track: -0.02)
          } else {
            let wd = Int((mix(40, 150, k) / 3).rounded() * 3)
            r.say(s, "flex:\(wd)", (tall ? 250 : 330) * u, Spot3(mix(0.03, -0.03, k) * w, y), track: mix(-0.02, 0.05, k), alpha: part(k, 0, 0.06) * (1 - part(k, 0.92, 1)))
          }
        }
        word("fast", 52.05, 52.75, true)
        word("slow", 52.75, 54.9, false)
        word("fast", 54.9, 55.7, true)
      }
      r.lens.a.x = Float(0.004 + 0.02 * play + 0.05 * leave)
      r.lens.a.y = Float(0.3 * leave)
      r.lens.a.z = 0.5
      return
    }
    // The same again, on paper, with nothing but the words.
    let b = B - 56, k = min(3, Int(b)), f = b - Double(k)
    let paper = ink(k % 2 == 0 ? 0xF4F0E6 : 0xFF5A2C), dark = ink(0x0B0A09)
    r.box(w * 1.2, h * 1.2, Spot3(), paper)
    let size = (tall ? 330.0 : 520) * u
    switch k {
    case 0: r.say("fast", "Flex Italic", size * 1.1, Spot3(mix(1.6, 0, outExpo(f * 1.8)) * w, 0, s: 1 + 0.05 * f), dark, track: -0.03)
    case 1, 2:
      let e = part(b, 1, 3), wd = Int((mix(30, 150, inOut(e)) / 3).rounded() * 3)
      r.say("slow", "flex:\(wd)", size * (tall ? 0.92 : 0.96), Spot3(0, 0, s: mix(1.2, 1, outExpo(f * 1.5)) + 0.04 * f), dark, track: mix(-0.03, 0.03, e))
    default:
      r.say("fast", "Flex Italic", size * 1.1, Spot3(mix(0, -1.7, inExpo(part(f, 0.35, 0.95))) * w + 40 * u * (1 - outExpo(f * 2)), 0), dark, track: -0.03)
    }
    r.lens.b.z = 0
    r.lens.a.z = 0
    r.lens.a.x = Float(0.004 + 0.03 * exp(-f * 6))
    if B > 59.7 { r.lens.c.z = Float(1 - part(B, 59.75, 60)) }
  }

  // MARK: the app
  private func desk(_ B: Double, _ hype: Double) -> (MTLTexture?, MTLTexture?) {
    let a = live("a0") {
      Plate(1600, 1000, lrc([[(0.4, "city"), (1.2, "lights")], [(2.6, "are"), (3.0, "calling")], [(5, "take"), (5.5, "me"), (6, "home")], [(7.5, "tonight")]]), way: "Glasshouse", scene: 39, theme: "Violet", vibe: .calm, start: 59.4 * beat, room: [0, 0.065, 0, 0.30])
    }
    let b = B < 65.4 ? nil : live("a1") {
      Plate(1600, 1000, lrc([[(0.6, "TURN"), (1.1, "IT"), (1.6, "UP")], [(2.6, "ALL"), (3.1, "NIGHT")], [(4.6, "ONE"), (5.1, "MORE"), (5.6, "TIME")]]), way: "Nightdrive", scene: 37, theme: "Ember", vibe: .hyped, start: 65.5 * beat, room: [0, 0.065, 0, 0.30])
    }
    return (a, b)
  }
  // Vega's window: the live picture, the frosted panels over it, and the real controls. `lift` pulls them apart.
  private func window(_ tex: MTLTexture?, _ ui: MTLTexture, _ lift: Double, _ uiAlpha: Double = 1) {
    guard let tex else { return }
    let W = 1280.0, H = 800.0
    r.shade(W, H, Spot3(0, -30, -60), [0, 0, 0, 1], 70, round: 30, alpha: 0.75)
    r.image(tex, W, H, round: 22)
    let panels: [(Double, Double, Double, Double, Double)] = [(14, 545, 360, 603, 1), (781, 551, 1266, 595, 1.35), (14, 612, 1266, 785, 0.7), (567, 10, 922, 48, 1.6), (931, 10, 1141, 48, 1.6), (1152, 10, 1266, 48, 1.6)]
    let soft = fogged[ObjectIdentifier(tex as AnyObject)] ?? tex
    for (x0, y0, x1, y1, k) in panels {
      let z = lift * 170 * k, at = Spot3((x0 + x1) / 2 - W / 2, H / 2 - (y0 + y1) / 2, z)
      if lift > 0.01 { r.shade(x1 - x0, y1 - y0, Spot3(at.x, at.y - 20 * lift, z - 30), [0, 0, 0, 1], 30, round: 22, alpha: 0.5 * lift * uiAlpha) }
      r.image(soft, x1 - x0, y1 - y0, at, round: 22, alpha: uiAlpha, dim: 0.42, uv: [Float(x0 / W), Float(y0 / H), Float((x1 - x0) / W), Float((y1 - y0) / H)])
      r.image(ui, x1 - x0, y1 - y0, at, round: 22, alpha: uiAlpha, uv: [Float(x0 / W), Float(y0 / H), Float((x1 - x0) / W), Float((y1 - y0) / H)])
      r.ring(x1 - x0, y1 - y0, at, [1, 1, 1, 1], 1.2, round: 22, alpha: 0.18 * uiAlpha)
    }
    for (x0, y0, x1, y1) in [(0.0, 0.0, 160.0, 50.0)] {  // the lights of the window and its name
      r.image(ui, x1 - x0, y1 - y0, Spot3((x0 + x1) / 2 - W / 2, H / 2 - (y0 + y1) / 2, lift * 200), round: 12, alpha: uiAlpha, uv: [Float(x0 / W), Float(y0 / H), Float((x1 - x0) / W), Float((y1 - y0) / H)])
    }
    r.ring(W, H, Spot3(), [1, 1, 1, 1], 1.5, round: 22, alpha: 0.22)
  }
  private var fogged = [ObjectIdentifier: MTLTexture]()
  private func fog(_ tex: MTLTexture?, _ first: Bool) { if first, let tex { fogged[ObjectIdentifier(tex as AnyObject)] = r.blur(tex, 26) } }
  private var newFrame = true

  private func app(_ B: Double, _ kick: Double) {
    let hype = B >= 66 ? 1.0 : 0
    let (a, b) = desk(B, hype)
    let shown = hype > 0 ? b : a
    if newFrame { fog(a, true); fog(b, true) }
    let k = (tall ? 0.98 : 0.80) * w / 1280
    if B < 71 {
      let soft = shown.flatMap { fogged[ObjectIdentifier($0 as AnyObject)] }
      r.image(soft, w * 1.5, max(h * 1.5, w), Spot3(), dim: 0.55 * part(B, 60, 61))
      // It drops in tilted, turns to face you, dives to the vibes, then comes apart.
      let come = spring((B - 60) * beat, 7, 4.2), dive = inOutExpo(part(B, 63.6, 65)), back = inOutExpo(part(B, 66.9, 68.1)), near = dive * (1 - back)
      let lift = outBack(part(B, 68, 69.2), 1.1) * (1 - inOutExpo(part(B, 70.2, 71)))
      let flat = inOutExpo(part(B, 70.2, 71))
      let rx = mix(mix(mix(68, 16, come), 6, near), -26, lift), ry = mix(mix(-22 + 3 * (B - 60), 10, near), 28, lift), rz = mix(mix(7, -3, near), 7, lift)
      let focus = SIMD2<Double>(1023 - 640, 400 - 573)
      let s = k * mix(1, tall ? 2.0 : 2.15, near) * (1 + 0.01 * kick) * mix(1, 0.86, lift)
      r.group(Spot3(0, mix(-1.2 * h, 0, come), 0, rx: rx * (1 - flat), ry: ry * (1 - flat), rz: rz * (1 - flat), s: s)) {
        r.group(Spot3(-focus.x * near, -focus.y * near)) {
          window(shown, hype > 0 ? hyped : auto, max(0, lift))
          // The hand that picks a vibe.
          let hand = part(B, 64.3, 64.6) * (1 - part(B, 67, 67.3))
          if hand > 0 {
            let go = inOut(part(B, 64.4, 65.7)), x = mix(822, 1143, go) - 640, y = 400 - mix(660, 573, go), press = exp(-pow((B - 66) * 7, 2))
            if B >= 66 { let e = part(B, 66, 67); r.ring(30 + 260 * outExpo(e), 30 + 260 * outExpo(e), Spot3(1143 - 640, 400 - 573, 3), [1, 1, 1, 1], 4, round: 200, alpha: 1 - e) }
            r.image(arrow, 30 * (1 - 0.2 * press), 42 * (1 - 0.2 * press), Spot3(x + 12, y - 18, 4), alpha: hand)
          }
        }
      }
      if B >= 66 { flash(B, 66, 0.55, 5); r.lens.a.x = Float(0.005 + 0.05 * exp(-(B - 66) * 4)) }
      let cap = part(B, 60.8, 61.1) * (1 - part(B, 63.3, 63.7))
      if cap > 0 {
        let e = outExpo((B - 60.8) * 1.1)
        r.say("pick it, or let it pick.", "semi", (tall ? 74 : 62) * u, Spot3(0, -(tall ? 0.34 : 0.44) * h - 40 * u * (1 - e)), alpha: cap)
      }
      r.lens.a.y = Float(0.10 * sin(.pi * dive) * (B < 66 ? 1 : 0))
      return
    }
    // Four places to be.
    let step = min(4, Int(B - 71)), f = B - 71 - Double(step)
    let names = ["Studio", "Floating", "Full screen", "Wallpaper"], sel = max(0, min(3, step == 4 ? 3 : step))
    let soft = shown.flatMap { fogged[ObjectIdentifier($0 as AnyObject)] }
    let punch = 1 + 0.05 * exp(-f * 6)
    let sky = live("d0") { Plate(960, tall ? 1706 : 540, lrc([[(60, "…")]]), way: "Velvet", scene: 12, theme: "Glacier", start: 60 * beat) }
    func fake(_ x: Double, _ y: Double, _ ww: Double, _ hh: Double) {
      r.shade(ww, hh, Spot3(x, y - 14 * u), [0, 0, 0, 1], 40 * u, round: 18 * u, alpha: 0.5)
      r.box(ww, hh, Spot3(x, y), ink(0x1C1C21), round: 18 * u)
      r.ring(ww, hh, Spot3(x, y), [1, 1, 1, 1], 1.5 * u, round: 18 * u, alpha: 0.16)
      r.box(ww, 52 * u, Spot3(x, y + hh / 2 - 26 * u), ink(0x2A2A31), round: 18 * u)
      for i in 0..<3 { r.box(16 * u, 16 * u, Spot3(x - ww / 2 + (30 + 26 * Double(i)) * u, y + hh / 2 - 26 * u), ink([0xFF5F57, 0xFEBC2E, 0x28C840][i]), round: 8 * u) }
      for i in 0..<7 where Double(i) * 44 * u < hh - 130 * u { r.box((ww - 80 * u) * (0.55 + 0.45 * rnd(i + Int(ww))), 14 * u, Spot3(x - (ww - 80 * u) * (0.45 - 0.45 * rnd(i + Int(ww))) / 2, y + hh / 2 - (100 + 44 * Double(i)) * u), ink(0x3C3C45), round: 7 * u) }
    }
    switch sel {
    case 0:
      r.image(soft, w * 1.5, max(h * 1.5, w), Spot3(), dim: 0.5)
      r.group(Spot3(0, (tall ? 0.02 : 0.055) * h, s: k * punch * (tall ? 1 : 0.84) * (1 + 0.16 * (1 - outExpo(f * 1.6))))) { window(shown, hyped, 0) }
    case 1:
      r.image(sky, w, h, Spot3(s: 1.02))
      fake(-0.17 * w, tall ? 0.16 * h : 0.02 * h, (tall ? 0.58 : 0.46) * w, (tall ? 0.34 : 0.62) * h)
      fake(0.24 * w, tall ? -0.14 * h : -0.08 * h, (tall ? 0.46 : 0.34) * w, (tall ? 0.30 : 0.54) * h)
      let only = live("f0") { Plate(tall ? 1080 : 1600, 560, lrc([[(0.25, "TURN"), (0.5, "IT"), (0.75, "UP")]]), way: "Pigment", style: 25, scene: 36, theme: "Taxi", start: 71.35 * beat, hollow: true) }
      let fw = tall ? w : w * 0.83
      r.image(only, fw, fw * 560 / (tall ? 1080 : 1600), Spot3(0, tall ? 0 : -0.02 * h, s: punch))
    case 2:
      let big = live("f1") { Plate(Int(w), Int(h), lrc([[(0.3, "all"), (0.8, "night")]]), way: "Nightdrive", style: 31, scene: 37, theme: "Ember", vibe: .hyped, start: 72.5 * beat) }
      r.image(big, w, h, Spot3(s: punch))
    default:
      let wall = live("f2") { Plate(Int(w), Int(h), lrc([[(0.2, "tonight")], [(9, "tonight")]]), way: "Pearl", style: 25, scene: 1, theme: "Cobalt", start: 73.55 * beat, room: tall ? [0, 0.3, 0, 0.1] : [0.30, 0.05, 0, 0.12]) }
      r.image(wall, w, h, Spot3(s: 1.02))
      let e = outExpo(part(B, 74, 75))
      if tall { fake(-0.02 * w, 0.27 * h + 0.5 * h * (1 - e), 0.78 * w, 0.26 * h) } else { fake(-0.32 * w - 0.4 * w * (1 - e), 0.06 * h, 0.29 * w, 0.58 * h) }
      let dock = (tall ? 0.86 : 0.40) * w, tile = dock / 9.4
      r.box(dock, tile * 1.35, Spot3(0, -h / 2 + tile * 0.95), [1, 1, 1, 0.22], round: tile * 0.34)
      for i in 0..<8 { r.box(tile * 0.92, tile * 0.92, Spot3((Double(i) - 3.5) * tile * 1.12, -h / 2 + tile * 0.95), ink([0x3B82F6, 0x22C55E, 0xF59E0B, 0xEC4899, 0x8B5CF6, 0x14B8A6, 0xF43F5E, 0xF8FAFC][i]), ink([0x1D4ED8, 0x15803D, 0xB45309, 0xBE185D, 0x6D28D9, 0x0F766E, 0xBE123C, 0xCBD5E1][i]), round: tile * 0.24) }
    }
    // The switch.
    let sw = (tall ? 0.90 : 0.52) * w, sh = (tall ? 92 : 96) * u, cell = (sw - 16 * u) / 4
    let y = (tall ? -0.36 : (sel == 3 ? -0.30 : -0.41)) * h
    let slide = sel == 0 ? 0 : mix(Double(sel - 1), Double(sel), step == 4 ? 1 : outBack(min(1, f * 2.2), 1.4))
    let inn = outBack(part(B, 71, 71.5)), off = inExpo(part(B, 75.4, 76))
    r.group(Spot3(0, y - 200 * u * (1 - inn), s: 1 - 0.0 * off)) {
      r.shade(sw, sh, Spot3(0, -8 * u), [0, 0, 0, 1], 36 * u, round: sh / 2, alpha: 0.6)
      r.box(sw, sh, Spot3(), ink(0x17171A), round: sh / 2, alpha: 0.94)
      r.box(cell, sh - 16 * u, Spot3((slide - 1.5) * cell, 0), [1, 1, 1, 1], round: sh / 2)
      for (i, n) in names.enumerated() {
        let on = max(0, 1 - abs(slide - Double(i)))
        r.say(n, "semi", (tall ? 34 : 37) * u, Spot3((Double(i) - 1.5) * cell, 0), [Float(1 - on), Float(1 - on), Float(1 - on), 1], track: -0.01)
      }
    }
    r.lens.a.x = Float(0.004 + 0.035 * exp(-f * 6) * (B < 75 ? 1 : 0))
    if sel > 0, B < 75 { flash(f, 0, 0.28, 9) }
    r.lens.c.y = Float(off * 0.35)
  }

  private func clips(_ B: Double, _ kick: Double) {
    let b = B - 76
    r.box(w * 1.2, h * 1.2, Spot3(), ink(0x1A1030), ink(0x07060C))
    r.shade(1, 1, Spot3(0, 0), ink(0xFF4F98), 0.30 * max(w, h), alpha: 0.5, light: true)
    let title = part(b, 0, 0.1) * (1 - part(b, 3.4, 3.8))
    if title > 0 {
      let e = outExpo(b * 1.1)
      if tall {
        r.say("clip it.", "wide", 170 * u, Spot3(0, 0.40 * h + 100 * u * (1 - e)), alpha: title)
        if b > 1 { r.say("post it.", "wide", 170 * u, Spot3(0, 0.315 * h + 60 * u * (1 - outExpo((b - 1) * 1.2)), s: mix(1.4, 1, outExpo((b - 1) * 1.5))), ink(0xFF8A3C), ink(0xFF3F8E), alpha: title) }
      } else {
        r.say("clip it.", "wide", 200 * u, Spot3(-0.445 * w - 260 * u * (1 - e), 0.10 * h), align: 0, alpha: title)
        if b > 1 { r.say("post it.", "wide", 200 * u, Spot3(-0.445 * w - 260 * u * (1 - outExpo((b - 1) * 1.2)), -0.10 * h), ink(0xFF8A3C), ink(0xFF3F8E), align: 0, alpha: title) }
      }
    }
    let cast: [(String, String, Int, Int, String)] = [("Balloon", "Candy", 33, 36, "feel it"), ("Nightdrive", "Cobalt", 31, 37, "all night"), ("Magma", "Taxi", 25, 13, "go again")]
    let ph = (tall ? 0.52 : 0.82) * h, pw = ph * 9 / 19
    let solo = inOutExpo(part(b, 3.6, 4.6)), out = inExpo(part(b, 7.2, 8))
    for i in [0, 2, 1] {
      let (way, theme, style, bg, words) = cast[i], bits = words.split(separator: " ").map(String.init), side = Double(i - 1)
      let tex = live("p\(i)") { Plate(500, 1056, lrc((0..<5).map { j in bits.enumerated().map { (Double(j) * 2 + 0.3 + Double($0.offset) * 0.6, $0.element) } }), way: way, style: style, scene: bg, theme: theme, start: (75.4 + 0.3 * Double(i)) * beat) }
      let e = spring((b - 0.12 * Double([1, 0, 2][i])) * beat, 8, 5)
      let gone = side == 0 ? 0 : solo
      let x = side * (tall ? 0.30 : 0.140) * w * (1 + (tall ? 1.6 : 0) * gone) + (tall ? 0 : 0.272 * w * (1 - out)), y = -1.3 * h * (1 - e) - (tall ? 0 : 1.3 * h * gone) + (tall ? -0.13 * h : 0) * (1 - solo * (tall ? 0.6 : 0)) + 12 * u * sin(B * 1.3 + side * 2)
      let big = side == 0 ? mix(1, tall ? 1.35 : 1.0, solo) : 0.88
      r.group(Spot3(x, y - out * 0, side == 0 ? 60 * u : -120 * u, rx: 4 * sin(B * 0.9 + side), ry: -side * 26 + 7 * sin(B * 0.8) + (side == 0 ? solo * 360 * 0 : 0), rz: -side * 5, s: big * (1 + 0.012 * kick) * (1 + out * 8))) {
        r.shade(pw, ph, Spot3(0, -30 * u, -30), [0, 0, 0, 1], 60 * u, round: 0.13 * pw, alpha: 0.7)
        r.box(pw + 22 * u, ph + 22 * u, Spot3(), ink(0x2B2B30), ink(0x0C0C0E), round: 0.13 * pw + 11 * u)
        if side == 0, b > 4.6 {
          // Only the words, for laying over something else.
          let open = outExpo(part(b, 4.6, 5.4))
          r.image(tex, pw, ph, Spot3(0, 0, 1), round: 0.13 * pw, alpha: 1 - open)
          r.chequers(pw, ph, Spot3(0, 0, 1), round: 0.13 * pw, alpha: open)
          let only = live("p9") { Plate(500, 1056, lrc([[(0.3, "only"), (0.8, "the")], [(1.4, "words")]]), way: "Pearl", style: 0, scene: 36, theme: "Candy", start: (80.5) * beat, hollow: true) }
          r.image(only, pw, ph, Spot3(0, 0, 2 + 60 * open), alpha: open)
        } else {
          r.image(tex, pw, ph, Spot3(0, 0, 1), round: 0.13 * pw)
        }
        r.ring(pw + 22 * u, ph + 22 * u, Spot3(0, 0, 2), [1, 1, 1, 1], 1.6 * u, round: 0.13 * pw + 11 * u, alpha: 0.35)
      }
    }
    if b > 4.6 {
      let e = outExpo((b - 4.7) * 1.1), f = outExpo((b - 5.4) * 1.1), a = 1 - part(b, 7.1, 7.4)
      if tall {
        r.say("or just the words,", "semi", 70 * u, Spot3(0, 0.41 * h), alpha: e * a)
        if b > 5.4 { r.say("see-through", "Instrument Italic", 150 * u, Spot3(0, 0.355 * h), ink(0xFF8A3C), ink(0xFF3F8E), track: 0, alpha: f * a) }
      } else {
        r.say("or just the words,", "semi", 84 * u, Spot3(-0.42 * w - 120 * u * (1 - e), 0.085 * h), align: 0, alpha: e * a)
        if b > 5.4 { r.say("see-through.", "Instrument Italic", 205 * u, Spot3(-0.42 * w - 120 * u * (1 - f), -0.07 * h), ink(0xFF8A3C), ink(0xFF3F8E), align: 0, track: 0, alpha: f * a) }
      }
    }
    flash(B, 76, 0.5, 5)
    r.lens.a.x = Float(0.005 + 0.03 * exp(-b * 3) + 0.05 * out)
    r.lens.a.y = Float(0.3 * out)
  }

  private func numbers(_ B: Double, _ kick: Double) {
    if B >= 90 {
      // Nothing. Then a star.
      let k = part(B, 90.6, 91.9), s = outBack(part(B, 90.6, 91.2), 3) * (1 - inExpo(part(B, 91.6, 92)))
      r.shade(1, 1, Spot3(), ink(0xFFD9B0), 70 * u * s, alpha: s, light: true)
      star(46 * u * s, Spot3(rz: 140 * k))
      r.lens.a.z = 0.9
      return
    }
    let all: [(String, String)] = [("18", "looks"), ("20", "backgrounds"), ("12", "materials"), ("36", "fonts"), ("5", "vibes"), ("1", "app")]
    let k = min(5, Int(B - 84)), f = B - 84 - Double(k), (n, what) = all[k]
    let papers = [0x000000, 0xFF5A2C, 0xF4F0E6, 0x2B3BFF, 0x000000, 0xF4F0E6], dark = [2, 5].contains(k)
    r.box(w * 1.2, h * 1.2, Spot3(), ink(papers[k]))
    let c: Ink = dark ? ink(0x0B0A09) : [1, 1, 1, 1]
    let e = outExpo(f * 1.7), side = k % 2 == 0 ? 1.0 : -1.0
    r.group(Spot3(0, 0, 0, rz: side * 3 * (1 - e), s: mix(1.6, 1, e) + 0.04 * f)) {
      let face = "flex:\(Int((mix(150, 90, e) / 3).rounded() * 3))", big = (tall ? 760.0 : 820) * u, gap = 70 * u
      let word = r.lay(what, "Instrument Italic", r.font("Instrument Italic"), 0).width
      // On a phone a long word gets smaller instead of touching both edges.
      let small = tall ? min(190 * u, 0.78 * w / word) : 230 * u
      let nw = r.lay(n, "flex:90", r.font("flex:90"), -0.05).width * big, ww = word * small
      let fit = tall ? 1 : min(1, 0.90 * w / (nw + gap + ww)), left = -(nw + gap + ww) / 2 * fit
      r.say(n, face, big * fit, Spot3(tall ? 0 : left + nw / 2 * fit, tall ? 0.08 * h : 0), c, track: -0.05)
      let g = outExpo((f - 0.16) * 1.8)
      r.say(what, "Instrument Italic", small * fit, Spot3((tall ? 0 : left + (nw + gap + ww / 2) * fit) + (tall ? 90 : 160) * u * (1 - g), tall ? -0.16 * h : -0.02 * h), c, track: 0, alpha: part(f, 0.16, 0.24))
    }
    r.lens.b.z = 0
    r.lens.a = [Float(0.004 + 0.04 * exp(-f * 6)), Float(0.12 * exp(-f * 7)), 0, 0.04]
    if B > 89.86 { r.lens.c.z = 0 }
  }
  // The star of the icon, as four thin petals.
  private func star(_ s: Double, _ p: Spot3) {
    r.group(p) {
      for a in [0.0, 90] { for (k, q) in [(1.0, 0.16), (0.72, 0.30), (0.46, 0.46)] { r.box(s * 2 * k, s * 2 * q * 0.42, Spot3(rz: a), [1, 1, 1, 1], round: s) } }
    }
  }
  private func ending(_ B: Double) {
    let b = B - 92, e = spring(b * beat, 8, 4.5)
    // The star spins in and stirs the liquid; then a wake runs along under the name while it is written.
    let write = part(b, 1.5, 3.4)
    plates["e0"]?.stage.poke =
      b < 1.4 ? [0.5 + 0.10 * h / w * cos(b * 9), 0.48 + 0.10 * sin(b * 9)]
      : write < 1 ? [mix(tall ? 0.12 : 0.22, tall ? 0.9 : 0.82, write), (tall ? 0.55 : 0.47) + 0.05 * sin(write * 14)] : nil
    let bg = live("e0") { Plate(Int(w), Int(h), lrc([[(90, "…")]]), way: "Mercury", scene: 37, theme: "Violet", start: 80 * beat) }
    let end = part(B, 102, 103.6)
    r.image(bg, w, h, Spot3(s: 1.15 - 0.008 * b), dim: 0.5 * (1 - end) * outExpo(b * 0.6))
    let settle = inOutExpo(tall ? part(b, 0.8, 1.9) : part(b, 1.4, 2.8)), size = (tall ? 330.0 : 300) * u
    let name = (tall ? 250.0 : 300) * u
    let room = r.lay("Vega", "wide", r.font("wide"), -0.03).width * name
    let gap = 70 * u, total = size + gap + room
    let ix = tall ? 0 : mix(0, -total / 2 + size / 2, settle), iy = tall ? mix(0, 0.10 * h, settle) : mix(0, 0.05 * h, settle)
    let out = 1 - end
    r.shade(size * 0.8, size * 0.8, Spot3(ix, iy), ink(0x9C6CFF), 120 * u, round: 70 * u, alpha: 0.6 * e * out, light: true)
    r.image(icon, size * 1.22, size * 1.22, Spot3(ix, iy, 0, rx: 30 * (1 - e), ry: -160 * (1 - e) + 6 * sin(b * 0.7), rz: 14 * (1 - e), s: max(0.001, e)), alpha: out)
    if b > 1.6 {
      let x0 = tall ? 0 : ix + size / 2 + gap, y = tall ? -0.055 * h : iy
      r.say("Vega", "wide", name, Spot3(x0, y), align: tall ? 0.5 : 0, track: -0.03, alpha: out) { i, n in
        let k = outExpo((b - 1.7 - Double(i) * 0.14) * 0.9)
        return (Spot3(-120 * self.u * (1 - k), 0, 0, ry: 70 * (1 - k)), part(b, 1.7 + Double(i) * 0.14, 1.95 + Double(i) * 0.14))
      }
    }
    if b > 4 {
      r.say("your music, moving.", "Instrument Italic", (tall ? 108 : 104) * u, Spot3(0, tall ? -0.15 * h : -0.19 * h), track: 0, alpha: out) { i, n in
        let k = outExpo((b - 4 - Double(i) * 0.05) * 0.9)
        return (Spot3(0, -50 * self.u * (1 - k)), part(b, 4 + Double(i) * 0.05, 4.4 + Double(i) * 0.05))
      }
    }
    flash(B, 92, 1.4, 3.4)
    r.lens.a = [Float(0.004 + 0.07 * exp(-b * 2.5)), Float(0.2 * exp(-b * 3)), 0.30, 0.04]
    r.lens.c.z = Float(1 - part(B, 103, 104))
  }

  // MARK: out
  // Plates of scenes that are over make room.
  private var room = -1
  private func turn(_ t: Double) {
    let cuts = [0.0, 12, 16, 20, 26.9, 36, 48, 60, 76, 84, 92], k = cuts.lastIndex { $0 <= t / beat + 1e-6 } ?? 0
    if k != room {
      let keep = k == 4 ? plates["s6"] : nil
      plates.removeAll()
      fogged.removeAll()
      if let keep { plates["s6"] = keep }
      room = k
    }
    T = t
    newFrame = true
  }
  func draw(_ t: Double, _ out: MTLTexture, _ shots: Int) {
    turn(t)
    // The reveal splashes the camera; the drops stay on it while the looks cut behind them.
    r.beads = Splash.beads((t / beat - 12) * beat * 1.45, 1.15, 7, w / h)
    r.draw(into: out, shots: shots) { d in
      self.scene(d)
      self.newFrame = false
    }
  }
  private lazy var easel: MTLTexture = {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: r.W, height: r.H, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]
    d.storageMode = .shared
    return Film.gpu.makeTexture(descriptor: d)!
  }()
  func still(_ t: Double, _ shots: Int) -> CGImage {
    draw(t, easel, shots)
    let row = r.W * 4
    var data = Data(count: row * r.H)
    data.withUnsafeMutableBytes { easel.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, r.W, r.H), mipmapLevel: 0) }
    return CGImage(width: r.W, height: r.H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
  }
  func film(_ from: Int, _ to: Int, _ url: URL, _ shots: Int) throws {
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: r.W, AVVideoHeightKey: r.H,
      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 28_000_000, AVVideoExpectedSourceFrameRateKey: 60, AVVideoMaxKeyFrameIntervalKey: 60, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
      AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
    ])
    input.expectsMediaDataInRealTime = false
    let feed = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: r.W, kCVPixelBufferHeightKey as String: r.H,
      kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error! }
    writer.startSession(atSourceTime: .zero)
    var cache: CVMetalTextureCache?
    CVMetalTextureCacheCreate(nil, nil, Film.gpu, [kCVMetalTextureUsage: MTLTextureUsage([.renderTarget, .shaderRead]).rawValue] as CFDictionary, &cache)
    let began = CACurrentMediaTime()
    for k in from..<to {
      while !input.isReadyForMoreMediaData { usleep(1500) }
      autoreleasepool {
        var buffer: CVPixelBuffer?, face: CVMetalTexture?
        CVPixelBufferPoolCreatePixelBuffer(nil, feed.pixelBufferPool!, &buffer)
        CVMetalTextureCacheCreateTextureFromImage(nil, cache!, buffer!, nil, .bgra8Unorm, r.W, r.H, 0, &face)
        draw(Double(k) / 60, CVMetalTextureGetTexture(face!)!, shots)
        feed.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(k - from), timescale: 60))
      }
    }
    input.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    print(url.lastPathComponent, to - from, "frames in", Int(CACurrentMediaTime() - began), "s", writer.status == .completed ? "ok" : "\(String(describing: writer.error))")
  }
}
