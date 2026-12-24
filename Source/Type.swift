import CoreText
import MetalKit

// Letters are stored as signed distance fields, so one small atlas stays razor sharp at any size
// and weight, outline and softness are free parameters in the shader.
let houseFace = "Grotesk"
// Faces that come with macOS: the exact cut, how much larger it is set to look as big as the others,
// and the extra stroke, in em, that keeps its hairlines alive behind motion blur.
let systemCuts: [String: (name: String, scale: Double, stroke: Double)] = [
  "Didot": ("Didot-Bold", 1.06, 0.010),
  "American Typewriter": ("AmericanTypewriter-Bold", 1, 0.010),
  "SignPainter": ("SignPainter-HouseScriptSemibold", 1.16, 0.010),
  "Phosphate": ("Phosphate-Inline", 1.04, 0),
  "DIN Condensed": ("DINCondensed-Bold", 1.16, 0.006),
  "Gill Sans UltraBold": ("GillSans-UltraBold", 0.94, 0),
  "Avenir Next Heavy": ("AvenirNext-HeavyItalic", 1, 0),
]
// Chosen like a typeface, a mix gives every line another of its faces. Wild mix has ten that look
// nothing like each other. Bold mix is the first one Lyra had: seven heavy faces of one kind.
let wildMix = "Wild mix", boldMix = "Bold mix"
let wildFaces = [
  "", "Didot", "Gill Sans UltraBold", "SignPainter", "Unbounded Black", "American Typewriter", "Anton",
  "Phosphate", "DIN Condensed", "Avenir Next Heavy",
].filter { f in systemCuts[f].map { NSFont(name: $0.name, size: 12) != nil } ?? true }
let boldFaces = [
  "", "Archivo Black", "Outfit Black", "Unbounded Black", "Anton", "Barlow Condensed Black", "Bowlby One",
]
let mixes = [wildMix: wildFaces, boldMix: boldFaces]
let displayFamilies = wildFaces.dropFirst() + ["Archivo Black", "Outfit Black", "Barlow Condensed Black", "Bowlby One"]
func displayFace(_ font: String, _ size: CGFloat) -> NSFont {
  if let cut = systemCuts[font], let f = NSFont(name: cut.name, size: size * cut.scale) { return f }
  if font.isEmpty || font == houseFace {
    return NSFont(name: "HelveticaNeue-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
  }
  if font == "Outfit Black" || font == "Unbounded Black" {
    let family = font == "Outfit Black" ? "Outfit" : "Unbounded"
    if let member = NSFontManager.shared.availableMembers(ofFontFamily: family)?.first(where: {
      ($0[1] as? String) == "Black"
    })?.first as? String, let f = NSFont(name: member, size: size) {
      return f
    }
    let d = NSFontDescriptor(fontAttributes: [
      .family: family, .variation: [NSNumber(value: 0x7767_6874): NSNumber(value: 900)],
    ])
    if let face = NSFont(descriptor: d, size: size) { return face }
  }
  let name = font == "Barlow Condensed Black" ? "BarlowCondensed-Black" : font
  return NSFont(name: name, size: size) ?? NSFontManager.shared.font(
    withFamily: name, traits: [], weight: 9, size: size)
    ?? NSFont.systemFont(ofSize: size, weight: .black)
}
struct Letter {
  var uv: SIMD4<Float>  // x0 y0 x1 y1, y down in the atlas
  var rect: SIMD4<Float>  // x0 y0 x1 y1 in em, y up, word-centred
  var x: Double  // centre of its unit
  var own: Double  // centre of the letter itself, with its marks
  var unit: Int  // what moves together, counted in reading order
  var weight: Double  // extra stroke in em; it gives the house face its chunky, rounded look
}
struct Shaped {
  var letters = [Letter]()
  var units = 0  // letters, or 1 for a word whose letters join
  var width = 0.0  // em
  var reach = 0.4  // the furthest ink above or below the middle, em
  var airy = 1.0  // row spacing its marks need, against capitals
}
final class TypeCase {
  static let em = 208.0, spread = 26.0, side = 4096
  private var tall = 2048
  private(set) var epoch = 0  // counts fresh sheets; letters placed before one are void
  let gpu: MTLDevice
  private(set) var texture: MTLTexture
  private var tiles = [String: (SIMD4<Float>, SIMD4<Float>)?]()
  private var words = [String: Shaped]()
  private var version = 0  // of the downloaded fonts
  private var pen = (x: 2, y: 2, row: 0)
  var stale = true  // mip levels need rebuilding
  private(set) var made = 0  // letters drawn so far

  init(_ gpu: MTLDevice) {
    self.gpu = gpu
    texture = Self.sheet(gpu, 2048)
  }
  private static func sheet(_ gpu: MTLDevice, _ tall: Int) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .r16Unorm, width: side, height: tall, mipmapped: true)
    d.mipmapLevelCount = 5
    d.usage = .shaderRead
    d.storageMode = gpu.hasUnifiedMemory ? .shared : .managed
    let t = gpu.makeTexture(descriptor: d)!
    let zero = [UInt16](repeating: 0, count: side * tall)
    t.replace(
      region: MTLRegionMake2D(0, 0, side, tall), mipmapLevel: 0, withBytes: zero,
      bytesPerRow: side * 2)
    return t
  }
  func shape(_ text: String, _ font: String, _ language: String = "") -> Shaped {
    let plain = text.unicodeScalars.allSatisfy { $0.value < 0x250 }
    if version != FontPack.version { (version, words) = (FontPack.version, [:]) }
    let key = font + "\u{0}" + (plain && Faces.alphabets[language] == nil ? "" : language) + "\u{0}" + text
    if let hit = words[key] { return hit }
    let base = displayFace(font, Self.em)
    let house = font.isEmpty || font == houseFace
    let middle = base.capHeight / 2
    let lift = NSAttributedString.Key("lyra.lift")
    let stroke = NSAttributedString.Key("lyra.stroke")
    let set = NSMutableAttributedString()
    var last = 0.0
    var joined = false
    for (piece, script) in Faces.runs(text) {
      let c = Faces.cast(piece, script, font, base, language)
      // Joined scripts must keep their natural advances.
      last = [.latin, .greek, .cyrillic].contains(script) ? (house ? -0.012 : -0.008) : 0
      joined = joined || script.joined
      set.append(
        NSAttributedString(
          string: piece,
          attributes: [.font: c.font, .kern: last * Self.em, lift: c.lift, stroke: c.stroke]))
    }
    // Which character each piece of the string belongs to, so marks travel with their letter.
    var owner = [Int]()
    for (n, c) in text.enumerated() { owner += [Int](repeating: n, count: c.utf16.count) }
    let line = CTLineCreateWithAttributedString(set)
    let before = epoch
    var out = Shaped()
    out.airy = airy(text)
    var right = 0.0
    var items = [(uv: SIMD4<Float>, box: SIMD4<Float>, owner: Int, weight: Double)]()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
      let n = CTRunGetGlyphCount(run)
      let traits = CTRunGetAttributes(run) as NSDictionary
      let face = traits[kCTFontAttributeName] as! CTFont
      let up = (traits[lift] as? Double ?? 0) * Self.em
      var glyphs = [CGGlyph](repeating: 0, count: n)
      var spots = [CGPoint](repeating: .zero, count: n)
      var steps = [CGSize](repeating: .zero, count: n)
      var from = [CFIndex](repeating: 0, count: n)
      CTRunGetGlyphs(run, CFRange(), &glyphs)
      CTRunGetPositions(run, CFRange(), &spots)
      CTRunGetAdvances(run, CFRange(), &steps)
      CTRunGetStringIndices(run, CFRange(), &from)
      for i in 0..<n {
        right = max(right, spots[i].x + steps[i].width)
        guard let (uv, box) = tile(face, glyphs[i]) else { continue }
        let x = Float(spots[i].x / Self.em)
        let y = Float((spots[i].y - middle + up) / Self.em)
        items.append(
          (uv, box + SIMD4(x, y, x, y), owner.indices.contains(from[i]) ? owner[from[i]] : 0,
            traits[stroke] as? Double ?? 0))
      }
    }
    // The letter sheet was replaced in the middle of this word, so its first letters are gone.
    if epoch != before { return shape(text, font, language) }
    out.width = max(0.05, right / Self.em - last)
    let half = Float(out.width / 2)
    var spans = [Int: (Float, Float)]()
    for i in items {
      let s = spans[i.owner] ?? (.infinity, -.infinity)
      spans[i.owner] = (min(s.0, i.box.x), max(s.1, i.box.z))
    }
    let order = Dictionary(uniqueKeysWithValues: spans.keys.sorted().enumerated().map { ($1, $0) })
    out.units = joined ? 1 : max(1, order.count)
    for i in items {
      let s = spans[i.owner]!
      let own = Double((s.0 + s.1) / 2 - half)
      out.letters.append(
        Letter(
          uv: i.uv, rect: i.box - SIMD4(half, 0, half, 0), x: joined ? 0 : own, own: own,
          unit: joined ? 0 : order[i.owner]!, weight: i.weight))
    }
    let edge = Float((Self.spread + 1) / Self.em)
    out.reach = Double(items.reduce(Float(0)) { max($0, $1.box.w - edge, -$1.box.y - edge) })
    words[key] = out
    return out
  }
  private func tile(_ font: CTFont, _ glyph: CGGlyph) -> (SIMD4<Float>, SIMD4<Float>)? {
    let key = "\(CTFontCopyPostScriptName(font))#\(Int(CTFontGetSize(font) * 10))#\(CTFontCopyVariation(font) as NSDictionary? ?? [:])#\(glyph)"
    if let hit = tiles[key] { return hit }
    guard let path = CTFontCreatePathForGlyph(font, glyph, nil), !path.isEmpty else {
      tiles[key] = .some(nil)
      return nil
    }
    let pad = Int(Self.spread) + 1
    let b = path.boundingBoxOfPath
    let ox = Int(floor(b.minX)) - pad
    let oy = Int(floor(b.minY)) - pad
    let w = min(1000, Int(ceil(b.maxX)) + pad - ox)
    let h = min(1000, Int(ceil(b.maxY)) + pad - oy)
    if pen.x + w + 2 > Self.side { pen = (2, pen.y + pen.row + 2, 0) }
    if pen.y + h + 2 > tall {
      // Start a fresh, roomier sheet: ten faces need far more letters than one. The old one
      // stays alive for frames already in flight.
      tall = min(8192, tall * 2)
      epoch += 1
      texture = Self.sheet(gpu, tall)
      tiles = [:]
      words = [:]
      pen = (2, 2, 0)
    }
    let field = Self.distance(path, ox, oy, w, h)
    texture.replace(
      region: MTLRegionMake2D(pen.x, pen.y, w, h), mipmapLevel: 0, withBytes: field,
      bytesPerRow: w * 2)
    stale = true
    made += 1
    let sw = Float(Self.side)
    let sh = Float(tall)
    let uv = SIMD4<Float>(
      Float(pen.x) / sw, Float(pen.y + h) / sh, Float(pen.x + w) / sw, Float(pen.y) / sh)
    let em = Float(Self.em)
    let rect = SIMD4<Float>(Float(ox) / em, Float(oy) / em, Float(ox + w) / em, Float(oy + h) / em)
    pen.x += w + 2
    pen.row = max(pen.row, h)
    tiles[key] = (uv, rect)
    return (uv, rect)
  }
  // Exact distance to the font's own vector outline, so curves stay smooth at any size.
  private static func distance(_ source: CGPath, _ ox: Int, _ oy: Int, _ w: Int, _ h: Int)
    -> [UInt16]
  {
    // Variable fonts draw overlapping strokes. Merge them or their seams would show.
    let path = source.normalized(using: .winding)
    var ink = [UInt8](repeating: 0, count: w * h)
    ink.withUnsafeMutableBytes { p in
      let c = CGContext(
        data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
      c.translateBy(x: -CGFloat(ox), y: -CGFloat(oy))
      c.setFillColor(gray: 1, alpha: 1)
      c.addPath(path)
      c.fillPath()
    }
    var segments = [SIMD4<Float>]()  // start, delta
    var start = CGPoint.zero
    var at = CGPoint.zero
    func line(_ p: CGPoint) {
      let d = CGPoint(x: p.x - at.x, y: p.y - at.y)
      if abs(d.x) + abs(d.y) > 1e-6 {
        segments.append(
          [Float(at.x) - Float(ox), Float(at.y) - Float(oy), Float(d.x), Float(d.y)])
      }
      at = p
    }
    // Small curves need few pieces. A Chinese letter has dozens of them.
    func steps(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> Int {
      let long = hypot(b.x - a.x, b.y - a.y) + hypot(c.x - b.x, c.y - b.y) + hypot(d.x - c.x, d.y - c.y)
      return max(3, min(20, Int((long / 5).rounded(.up))))
    }
    path.applyWithBlock { e in
      let p = e.pointee.points
      switch e.pointee.type {
      case .moveToPoint:
        at = p[0]
        start = at
      case .addLineToPoint: line(p[0])
      case .addQuadCurveToPoint:
        let (a, b, c) = (at, p[0], p[1])
        let n = steps(a, b, b, c)
        for i in 1...n {
          let t = CGFloat(i) / CGFloat(n)
          let u = 1 - t
          line(
            CGPoint(
              x: u * u * a.x + 2 * u * t * b.x + t * t * c.x,
              y: u * u * a.y + 2 * u * t * b.y + t * t * c.y))
        }
      case .addCurveToPoint:
        let (a, b, c, d) = (at, p[0], p[1], p[2])
        let n = steps(a, b, c, d)
        for i in 1...n {
          let t = CGFloat(i) / CGFloat(n)
          let u = 1 - t
          let (k0, k1, k2, k3) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
          line(
            CGPoint(
              x: k0 * a.x + k1 * b.x + k2 * c.x + k3 * d.x,
              y: k0 * a.y + k1 * b.y + k2 * c.y + k3 * d.y))
        }
      case .closeSubpath: line(start)
      @unknown default: break
      }
    }
    var out = [UInt16](repeating: 0, count: w * h)
    let reach = Float(spread)
    out.withUnsafeMutableBufferPointer { out in
      segments.withUnsafeBufferPointer { segments in
        ink.withUnsafeBufferPointer { ink in
          let out = UncheckedBox(out)
          let segments = UncheckedBox(segments)
          let ink = UncheckedBox(ink)
          DispatchQueue.concurrentPerform(iterations: h) { row in
            // Bitmap rows run top down, outlines bottom up.
            let y = Float(h - 1 - row) + 0.5
            let near = segments.value.filter {
              min($0.y, $0.y + $0.w) - reach < y && max($0.y, $0.y + $0.w) + reach > y
            }
            // The same again across: only strokes within reach of these few columns matter.
            var close = near
            for col in 0..<w {
              let x = Float(col) + 0.5
              if col % 16 == 0, near.count > 12 {
                close = near.filter { min($0.x, $0.x + $0.z) - reach < x + 16 && max($0.x, $0.x + $0.z) + reach > x - 1 }
              }
              var best = reach * reach
              for s in close {
                let px = x - s.x
                let py = y - s.y
                let t = max(0, min(1, (px * s.z + py * s.w) / (s.z * s.z + s.w * s.w)))
                let dx = px - t * s.z
                let dy = py - t * s.w
                best = min(best, dx * dx + dy * dy)
              }
              let d = best.squareRoot() * (ink.value[row * w + col] > 127 ? 1 : -1)
              out.value[row * w + col] = UInt16(max(0, min(1, 0.5 + d / (2 * reach))) * 65535)
            }
          }
        }
      }
    }
    return out
  }
}
// Rows are written independently, so sharing the raw buffers across threads is safe here.
private struct UncheckedBox<T>: @unchecked Sendable {
  let value: T
  init(_ value: T) { self.value = value }
}
