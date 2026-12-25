import AppKit
import SwiftUI
import simd

// Invented covers. Fair play needs awkward ones: frames, faces, specks, fog.
private typealias Paint = (CGContext) -> Void
private func fill(_ c: CGContext, _ hex: Int, _ r: CGRect = CGRect(x: 0, y: 0, width: 300, height: 300), round: Bool = false) {
  c.setFillColor(shade(hex))
  if round { c.fillEllipse(in: r) } else { c.fill(r) }
}
private func shade(_ hex: Int) -> CGColor {
  CGColor(
    srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
private func ramp(_ c: CGContext, _ hex: [Int], _ a: CGPoint = CGPoint(x: 0, y: 300), _ b: CGPoint = CGPoint(x: 0, y: 0)) {
  let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: hex.map(shade) as CFArray, locations: nil)!
  c.drawLinearGradient(g, start: a, end: b, options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
}
private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
private func head(_ c: CGContext, _ x: Double, _ y: Double, _ s: Double, _ face: Int, _ hair: Int, _ shirt: Int) {
  fill(c, shirt, box(x - s, y - s * 2.3, s * 2, s * 1.6), round: true)
  fill(c, hair, box(x - s * 0.62, y - s * 0.7, s * 1.24, s * 1.6), round: true)
  fill(c, face, box(x - s * 0.5, y - s * 0.75, s, s * 1.35), round: true)
}
private let covers: [(String, Paint)] = [
  ("Beige, small face", { ramp($0, [0xD9CDB8, 0xCDBFA6]); head($0, 150, 120, 34, 0x8A5A3C, 0x1C1512, 0x2A2421) }),
  ("Dark green, skin", { ramp($0, [0x1C3A2A, 0x0D2018]); head($0, 150, 170, 62, 0xB98262, 0x15100D, 0x24402F) }),
  ("Black and white", { ramp($0, [0xEDEDED, 0x808080, 0x101010]); fill($0, 0x1A1A1A, box(90, 0, 120, 190), round: true) }),
  ("Neon", { fill($0, 0x08040F); fill($0, 0xFF1E8C, box(40, 60, 90, 190)); fill($0, 0x19E3FF, box(170, 60, 90, 190)) }),
  ("Pastel", { ramp($0, [0xF8D4DF, 0xD8D4F4, 0xCBE8EE]); fill($0, 0xFBE9C8, box(100, 100, 100, 100), round: true) }),
  ("Red on black", { fill($0, 0x070505); fill($0, 0xC4161C, box(60, 60, 180, 180), round: true) }),
  ("Blue night, lamps", { c in ramp(c, [0x0A1230, 0x18306A, 0x0A1024]); for k in 0..<7 { fill(c, 0xF59A36, box(20 + Double(k) * 40, 60 + Double(k * 37 % 50), 16, 16), round: true) } }),
  ("Sepia", { ramp($0, [0xC8A77C, 0x6E5033, 0x2C1E12]); fill($0, 0x3C2A1A, box(100, 20, 100, 170), round: true) }),
  ("Rainbow", { ramp($0, [0xE23B3B, 0xF2A03A, 0xF1E04A, 0x3DB55A, 0x3A6FE0, 0x8A3FD1], CGPoint(x: 0, y: 0), CGPoint(x: 300, y: 0)) }),
  ("White, tiny red", { fill($0, 0xFAFAFA); fill($0, 0xE0202A, box(136, 136, 26, 26)) }),
  ("Flat teal", { fill($0, 0x1F7F86) }),
  ("White frame, dark", { fill($0, 0xFFFFFF); $0.saveGState(); $0.clip(to: box(30, 30, 240, 240)); ramp($0, [0x2B1540, 0x0C0812]); fill($0, 0x7A35B8, box(110, 90, 90, 120), round: true); $0.restoreGState() }),
  ("Flat yellow", { fill($0, 0xF7D417); fill($0, 0x111111, box(60, 130, 180, 36)) }),
  ("Orange dusk", { ramp($0, [0x3A1D5C, 0xC8486A, 0xF79A4B]); fill($0, 0x130A1C, box(0, 0, 300, 70)) }),
  ("Fog", { ramp($0, [0xA9B4BC, 0x7F8C96, 0x59656F]) }),
  ("Forest, gold type", { ramp($0, [0x24402A, 0x0F1E14]); fill($0, 0xD9B45A, box(60, 200, 180, 22)) }),
  ("Pink pop", { fill($0, 0xF58CB6); head($0, 150, 150, 58, 0xE9BC9F, 0xE8C65A, 0xFFFFFF) }),
  ("Skin close-up", { ramp($0, [0xD9A283, 0xA8694A]); fill($0, 0x2A1712, box(0, 220, 300, 80)); fill($0, 0x9C2F33, box(110, 70, 80, 30), round: true) }),
  ("Navy and cream", { fill($0, 0x16233F); fill($0, 0xEFE3C8, box(75, 75, 150, 150)) }),
  ("Olive drab", { ramp($0, [0x6B6A3C, 0x35361F]); fill($0, 0xA39B62, box(90, 90, 120, 120), round: true) }),
  ("Near black", { ramp($0, [0x0C0C0E, 0x030304]); fill($0, 0x1B1B1E, box(120, 120, 60, 60)) }),
  ("Red and green", { fill($0, 0x0F6B3A); fill($0, 0xD42027, box(80, 80, 140, 140), round: true) }),
  ("Lilac and lime", { fill($0, 0xB9A2F2); fill($0, 0xC8F13C, box(70, 120, 160, 70)) }),
  ("Brown leather", { ramp($0, [0x5A3420, 0x2A170D]); fill($0, 0x8C5A34, box(60, 60, 180, 60)) }),
  ("Sky and sand", { ramp($0, [0x4FA3DE, 0xA9D4EE]); fill($0, 0xE2C390, box(0, 0, 300, 110)) }),
  ("Grey, blue spark", { ramp($0, [0x6A6A6A, 0x2A2A2A]); fill($0, 0x2F6BFF, box(200, 40, 22, 22), round: true) }),
  ("Burgundy", { ramp($0, [0x5C1226, 0x26060F]); fill($0, 0xD8B7A0, box(120, 170, 60, 70), round: true) }),
  ("White, blue type", { fill($0, 0xF4F4F1); fill($0, 0x1E46C8, box(30, 180, 240, 70)) }),
]
private func paint(_ p: Paint) -> CGImage {
  let c = CGContext(
    data: nil, width: 300, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  p(c)
  // Film-like speckle, always the same, so that no cover is unrealistically clean.
  let d = c.data!.assumingMemoryBound(to: UInt8.self)
  var seed: UInt32 = 7
  for y in 0..<300 {
    for x in 0..<300 {
      seed = seed &* 1_664_525 &+ 1_013_904_223
      let n = Int(seed >> 24) % 13 - 6
      for k in 0..<3 {
        let i = y * c.bytesPerRow + x * 4 + k
        d[i] = UInt8(max(0, min(255, Int(d[i]) + n)))
      }
    }
  }
  return c.makeImage()!
}
extension Tone {
  // The promises every set of colours keeps.
  func faults() -> [String] {
    let i = inks
    var o = [String]()
    func rule(_ name: String, _ v: Double, _ floor: Double) {
      if v < floor { o.append("\(name) \(String(format: "%.2f", v)) < \(floor)") }
    }
    rule("lead on black", contrast(i.main, .zero), 4.95)
    rule("support on black", contrast(i.second, .zero), 4.5)
    rule("text on card", contrast(i.onCard, i.card), 3.2)
    rule("ink on lead", contrast(i.paper, i.main), 4)
    rule("ink on support", contrast(i.paper, i.second), 4)
    rule("lead from support", apart(i.main, i.second), 1.3)
    rule("lead from dim", contrast(i.main, i.dim), 1.8)
    return o
  }
}
extension Model {
  func checkColors(_ out: URL) throws {
    look = Look()
    light = Lighting(rotate: nil)
    let stage = Stage(false)
    stage.aim(640, 360)
    reviewClock = session + 34
    var bad = [String]()
    func write(_ im: CGImage, _ name: String) throws {
      try NSBitmapImageRep(cgImage: im).representation(using: .jpeg, properties: [.compressionFactor: 0.9])!
        .write(to: out.appendingPathComponent(name))
    }
    func board(_ w: Int, _ h: Int) -> CGContext {
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.interpolationQuality = .high
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
      return c
    }
    // One entry: optional cover, glow and ink chips, then Stack and Marker frames.
    func entry(_ c: CGContext, _ x: Int, _ y: Int, _ name: String, _ art: CGImage?) {
      var at = x
      if let art {
        c.draw(art, in: box(Double(at), Double(y), 135, 135))
        at += 139
      }
      let t = tone
      for k in 0..<4 {
        c.setFillColor(NSColor(Color(t.glow[k])).cgColor)
        c.fill(box(Double(at), Double(y + 101 - k * 34 + 1), 22, 32))
      }
      for (k, v) in [t.inks.main, t.inks.second, t.inks.card, t.inks.dim].enumerated() {
        c.setFillColor(NSColor(Color(v)).cgColor)
        c.fill(box(Double(at + 24), Double(y + 101 - k * 34 + 1), 22, 32))
      }
      at += 50
      for s in [1, 12, 20] {
        look.style = s
        reviewTime = s == 20 ? 2.75 : 3.1
        stage.draw(in: stage)
        c.draw(stage.picture()!, in: box(Double(at), Double(y), 240, 135))
        at += 244
      }
      (name as NSString).draw(
        at: NSPoint(x: x + 3, y: y + 2),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.white,
          .backgroundColor: NSColor.black,
        ])
      bad += t.faults().map { name + ": " + $0 }
    }
    let arts = covers.map { ($0.0, paint($0.1)) }
    let wide = 139 + 50 + 3 * 244 + 10
    let rows = (arts.count + 1) / 2
    let sheet = board(wide * 2, rows * 141)
    var studies = [Cover]()
    for (n, art) in arts.enumerated() {
      let im = NSImage(cgImage: art.1, size: NSSize(width: 300, height: 300))
      sample(im)
      let once = tint.cover.tone()
      sample(im)
      precondition(once == tint.cover.tone(), "same cover, same colours")
      studies.append(tint.cover)
      entry(sheet, n % 2 * wide, sheet.height - (n / 2 + 1) * 141, art.0, art.1)
    }
    // Every cover under every mood: the words' two colours on the darkest of the background.
    do {
      let all: [Vibe?] = [nil] + Vibe.allCases.map { $0 }, w = 190, h = 64
      let c = CGContext(data: nil, width: w * all.count, height: h * studies.count, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      func fill(_ k: RGB, _ r: CGRect) { c.setFillColor(CGColor(srgbRed: k.x, green: k.y, blue: k.z, alpha: 1)); c.fill(r) }
      for (y, study) in studies.enumerated() {
        for (x, v) in all.enumerated() {
          let t = study.tone(0).leaning(v), o = CGPoint(x: x * w, y: (studies.count - 1 - y) * h)
          fill(t.inks.paper, CGRect(x: o.x, y: o.y, width: CGFloat(w), height: CGFloat(h)))
          fill(t.inks.main, CGRect(x: o.x + 8, y: o.y + 18, width: 92, height: 38))
          fill(t.inks.second, CGRect(x: o.x + 104, y: o.y + 18, width: 78, height: 38))
          for (k, g) in t.glow.enumerated() { fill(RGB(g), CGRect(x: o.x + 8 + CGFloat(k) * 30, y: o.y + 5, width: 28, height: 9)) }
        }
      }
      try write(c.makeImage()!, "Colors-vibes.jpg")
    }
    try write(sheet.makeImage()!, "Colors-covers.jpg")

    let some = [0, 1, 2, 6, 9, 14, 15, 26]
    let mooded = board((wide - 139) * 4, some.count * 141)
    for (r, n) in some.enumerated() {
      sample(NSImage(cgImage: arts[n].1, size: NSSize(width: 300, height: 300)))
      for k in moods.indices {
        look.mood = k
        entry(mooded, k * (wide - 139), mooded.height - (r + 1) * 141, arts[n].0 + " / " + moods[k], nil)
      }
    }
    look.mood = nil
    try write(mooded.makeImage()!, "Colors-moods.jpg")
    for (n, s) in studies.enumerated() {
      for k in moods.indices { bad += s.tone(k).faults().map { "\(arts[n].0) / \(moods[k]): \($0)" } }
    }

    let shelf = board((wide - 139) * 2, (themes.count + 1) / 2 * 141)
    for (n, t) in themes.enumerated() {
      look.theme = t.name
      look.colors = t.colors
      entry(shelf, n % 2 * (wide - 139), shelf.height - (n / 2 + 1) * 141, t.name, nil)
    }
    try write(shelf.makeImage()!, "Colors-themes.jpg")

    // Fades: no frame may drop into grey between two vivid ends, or jump.
    for (n, a) in studies.enumerated() {
      let x = a.tone()
      let y = studies[(n + 5) % studies.count].tone()
      var last = x
      for k in 1...100 {
        let v = Tone.mix(x, y, Double(k) / 100)
        for p in [\Inks.main, \Inks.second, \Inks.card, \Inks.dim, \Inks.onCard] {
          let c = LCH(v.inks[keyPath: p]).c
          let ends = min(LCH(x.inks[keyPath: p]).c, LCH(y.inks[keyPath: p]).c)
          if c < ends * 0.6 { bad.append("fade \(n) loses colour") }
          if simd_distance(oklab(v.inks[keyPath: p]), oklab(last.inks[keyPath: p])) > 0.03 {
            bad.append("fade \(n) jumps at \(k)")
          }
        }
        last = v
      }
    }
    // Looks from before themes: colours exactly as saved, the glow still the album's.
    (look.theme, look.match) = (nil, nil)
    look.colors = [[0.60, 0.40, 1.00], [0.96, 0.52, 0.74]]
    precondition(customInk && !matched && tone.glow == tint.cover.tone().glow)
    precondition(tone.inks.main == RGB(0.60, 0.40, 1.00) && tone.inks.second == RGB(0.96, 0.52, 0.74))
    // Old files still open, and broken colour extras are dropped without losing the look.
    let file = out.appendingPathComponent("Colors-look.json")
    let old = #"{"style":2,"font":"","size":1,"gain":0.8,"dust":0.5,"ease":1,"keys":[{"id":"6F1C1B0E-54A5-4E0B-9C5E-0C2B9C1D7A11","time":0,"x":0,"y":0,"scale":1}],"colors":[[0.93,0.24,0.14],[0.76,0.53,0.18]]"#
    try (old + "}").write(to: file, atomically: true, encoding: .utf8)
    look = try Look.read(file)!
    precondition(customInk && !matched && tone.inks.main == RGB(0.93, 0.24, 0.14))
    try (old + #","theme":"Nope","mood":9,"card":[1]}"#).write(to: file, atomically: true, encoding: .utf8)
    let odd = try Look.read(file)!
    precondition(odd.theme == nil && odd.mood == nil && odd.card == nil && odd.style == 0)  // 2 is retired
    // A theme fades in with its glow, a dragged control answers at once.
    look = Look()
    let was = tone
    (reviewClock, look.theme) = (nil, "Cobalt")
    precondition(tone == themes.first { $0.name == "Cobalt" }!.tone && target == tone.glow)
    precondition(tone(tint.start) == was && tone(tint.start + 1) == tone)
    let half = tone(tint.start + 0.22)
    precondition(half.glow != was.glow && half.inks != was.inks && half != tone)
    look.gain = 0
    precondition(tone(tint.start + 1).inks.second == tone.inks.main)
    (look.gain, look.match) = (0.8, false)
    precondition(tone.glow == was.glow && tone.inks.main != was.inks.main)
    (look, reviewClock) = (Look(), session + 34)
    look.flip = true
    precondition(tone.inks.main == was.inks.second && tone.inks.second == was.inks.main)
    look = Look()

    // The mix: starts as the album, never jumps, stays readable all the way round, and closes the circle.
    for art in [1, 3, 8, 13] {
      sample(NSImage(cgImage: arts[art].1, size: NSSize(width: 300, height: 300)))
      look.theme = nil
      let album = tone
      wearMix()
      reviewTime = 0
      precondition(mixing && !customInk && matched && tone(0) == album && tint.stops.count == wheel.count)
      let lap = Self.leg * Double(wheel.count)
      var last = album, worst = (step: 0.0, dark: 99.0, close: 99.0), seen = Set<Int>()
      for k in 1...Int(lap * 60) {
        reviewTime = Double(k) / 60
        let t = tone(0)
        for (a, b) in [(t.inks.main, last.inks.main), (t.inks.second, last.inks.second)] + (0..<4).map({ (RGB(t.glow[$0]), RGB(last.glow[$0])) }) {
          worst.step = max(worst.step, simd_distance(a, b))
        }
        worst.dark = min(worst.dark, contrast(t.inks.main, .zero), contrast(t.inks.second, .zero))
        worst.close = min(worst.close, apart(t.inks.main, t.inks.second))
        seen.insert(Int(LCH(t.inks.main).h / 30))
        last = t
      }
      print(String(format: "mix %d: step %.4f, contrast %.2f, apart %.2f, hues %d of 12", art, worst.step, worst.dark, worst.close, seen.count))
      precondition(simd_distance(last.inks.main, album.inks.main) < 0.01 && worst.step < 0.03 && worst.dark > 3.5 && seen.count >= 8)
    }
    let mixed = out.appendingPathComponent("Colors-mix.json")
    try JSONEncoder().encode(look).write(to: mixed)
    let kept = try Look.read(mixed)!
    precondition(kept.theme == colorMix)
    // On the real clock it keeps its place, and leaving it fades from what was on screen.
    reviewClock = nil
    tint.start = -10
    let real = CACurrentMediaTime()
    for k in 0..<200 { _ = tone(real + Double(k) * 0.05) }
    precondition(abs(tint.heard - 199 * 0.05) < 0.2)
    look = Look()
    reviewClock = session + 34

    let begin = CACurrentMediaTime()
    let ends = (studies[3].tone(), studies[13].tone())
    for k in 0..<1000 { _ = Tone.mix(ends.0, ends.1, Double(k % 98 + 1) / 100) }
    print(String(format: "mid-fade cost %.4f ms a frame", CACurrentMediaTime() - begin))
    let first = CACurrentMediaTime()
    sample(NSImage(cgImage: arts[8].1, size: NSSize(width: 300, height: 300)))
    print(String(format: "reading a cover %.1f ms", (CACurrentMediaTime() - first) * 1000))

    try panels(out, arts)
    print(bad.isEmpty ? "PASS colors \(arts.count) covers x \(moods.count) moods, \(themes.count) themes" : bad.joined(separator: "\n"))
    if !bad.isEmpty { exit(1) }
  }
  // The colour panel in its three states, drawn without a window on screen.
  private func panels(_ out: URL, _ arts: [(String, CGImage)]) throws {
    sample(NSImage(cgImage: arts[1].1, size: NSSize(width: 300, height: 300)))
    var shots = [NSBitmapImageRep]()
    for k in 0..<3 {
      look = Look()
      if k == 0 { wearMix() }
      if k == 1 { (look.theme, look.colors) = ("Lagoon", themes.first { $0.name == "Lagoon" }!.colors) }
      if k == 2 { (look.colors, look.match) = ([[0.35, 0.85, 0.6], [0.95, 0.5, 0.4]], false) }
      let v = NSHostingView(
        rootView: LyricColors().padding(18).frame(width: 286).background(Skin.panel).tint(Skin.coral)
          .environment(\.colorScheme, .dark))
      v.appearance = NSAppearance(named: .darkAqua)
      v.frame = NSRect(origin: .zero, size: v.fittingSize)
      v.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.3))
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      rep.size = v.bounds.size
      v.cacheDisplay(in: v.bounds, to: rep)
      shots.append(rep)
    }
    look = Look()
    let h = shots.map(\.pixelsHigh).max()!
    let c = CGContext(
      data: nil, width: 600 * 3, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for (k, r) in shots.enumerated() {
      c.draw(r.cgImage!, in: CGRect(x: k * 600, y: h - r.pixelsHigh, width: r.pixelsWide, height: r.pixelsHigh))
    }
    try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
      .write(to: out.appendingPathComponent("Colors-panel.png"))
  }
}
