import CoreText
import MetalKit

// The small label of a song without words: its name for a while, and why there are none.
final class Caption {
  struct Says: Equatable { var title: String, artist: String, why: String }
  private final class Piece {
    let key: String, came: Double
    var tex: MTLTexture?, left: Double?
    init(_ key: String, _ came: Double) { (self.key, self.came) = (key, came) }
    func seen(_ now: Double) -> Double {
      smooth((now - came) / 0.7) * (left.map { 1 - smooth((now - $0) / 0.35) } ?? 1)
    }
  }
  private var names = [Piece](), lines = [Piece](), size = CGSize.zero, room = 0.0
  private var says: Says?
  static let pipe: MTLRenderPipelineState = {
    let d = MTLRenderPipelineDescriptor()
    let lib = try! Stage.gpu.makeLibrary(URL: Bundle.main.url(forResource: Stage.tiles ? "Stage1" : "Stage0", withExtension: "metallib")!)
    (d.vertexFunction, d.fragmentFunction) = (lib.makeFunction(name: "labelVertex"), lib.makeFunction(name: "labelFragment"))
    d.colorAttachments[0].pixelFormat = .bgra8Unorm
    Stage.over(d, .one)
    return try! Stage.gpu.makeRenderPipelineState(descriptor: d)
  }()
  private static func font(_ file: String, _ size: Double, _ weight: Double) -> CTFont {
    guard let url = Bundle.main.url(forResource: file, withExtension: "ttf"),
      let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    else { return CTFontCreateUIFontForLanguage(.system, size, nil)! }
    let wght = 2_003_265_652
    return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(d, [kCTFontVariationAttribute: [wght: weight]] as CFDictionary), size, nil)
  }
  // Lines of text, no wider than the room there is: smaller at first, then cut short.
  private static func write(_ rows: [(String, String, Double, Double, Double)], _ room: Double) -> MTLTexture? {
    var made = [(CTLine, Double, Double)](), wide = 1.0, high = 0.0
    for (text, file, size, weight, light) in rows where !text.isEmpty {
      func line(_ size: Double) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
          .init(kCTFontAttributeName as String): font(file, size, weight),
          .init(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: light),
        ]))
      }
      var size = size, l = line(size), w = CTLineGetTypographicBounds(l, nil, nil, nil)
      if w > room {
        size *= max(0.62, room / w)
        l = line(size)
        w = CTLineGetTypographicBounds(l, nil, nil, nil)
        if w > room {
          let dots = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: [
            .init(kCTFontAttributeName as String): font(file, size, weight),
            .init(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: light),
          ]))
          l = CTLineCreateTruncatedLine(l, room, .end, dots) ?? l
          w = CTLineGetTypographicBounds(l, nil, nil, nil)
        }
      }
      wide = max(wide, w)
      high += size * 1.24
      made.append((l, high, size))
    }
    let pad = 6.0, tw = Int(wide + pad * 2), th = Int(high + pad * 2)
    guard !made.isEmpty, let c = CGContext(
      data: nil, width: tw, height: th, bitsPerComponent: 8, bytesPerRow: tw * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    for (l, y, size) in made {
      c.textPosition = CGPoint(x: pad, y: Double(th) - pad - y + size * 0.24)
      CTLineDraw(l, c)
    }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: tw, height: th, mipmapped: false)
    d.storageMode = Stage.gpu.hasUnifiedMemory ? .shared : .managed
    let t = Stage.gpu.makeTexture(descriptor: d)
    t?.replace(region: MTLRegionMake2D(0, 0, tw, th), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: tw * 4)
    return t
  }
  // edge: how much of the left and the bottom the Dock covers, in pixels.
  // brief: over other windows nothing stays for the whole song.
  func draw(_ e: @autoclosure () -> MTLRenderCommandEncoder, _ wanted: Says?, _ full: CGSize, _ edge: CGSize, _ brief: Bool, _ bands: [Float], _ now: Double) {
    let k = full.height / 900, pad = 6.0
    let left = max(0.045 * full.width, edge.width + 27 * k), low = full.height - max(0.075 * full.height, edge.height + 27 * k)
    let room = max(60, min(full.width * 0.62, full.width - left * 1.6))
    if size != full || abs(self.room - room) > 1 {
      (size, self.room) = (full, room)
      for p in names + lines { p.tex = nil }
    }
    func turn(_ list: inout [Piece], _ key: String?) {
      list.removeAll { p in p.left.map { now - $0 > 0.4 } ?? false }
      guard list.last(where: { $0.left == nil })?.key != key else { return }
      let busy = !list.isEmpty
      for p in list where p.left == nil { p.left = now }
      if let key { list.append(Piece(key, now + (busy ? 0.3 : 0.1))) }
    }
    turn(&names, wanted.map { $0.title + "\n" + $0.artist })
    turn(&lines, wanted?.why)
    guard !names.isEmpty || !lines.isEmpty else { return }
    var tags = [(tag: [SIMD4<Float>], tex: MTLTexture?)]()
    func put(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ seen: Double, _ what: Float, _ tex: MTLTexture?, _ bars: SIMD4<Float> = .zero) {
      tags.append(([
        SIMD4(Float(x / full.width), Float(y / full.height), Float(w / full.width), Float(h / full.height)),
        SIMD4(Float(seen), what, Float(w), Float(h)), bars,
      ], tex))
    }
    // Aligned to whole pixels, so the letters stay sharp.
    let em = 18 * k, row = (low - em * 1.24).rounded()
    var shade = 0.0, bars = 0.0, texts = [(Double, Double, Double, MTLTexture)]()
    for p in names {
      let age = now - p.came, seen = p.seen(now) * (1 - smooth((age - 8.5) / 1.2))
      guard seen > 0 else { continue }
      if p.tex == nil {
        let s = p.key.components(separatedBy: "\n")
        p.tex = Self.write([(s[0], "TASAOrbiter", 46 * k, 800, 1), (s[1], "Inter", 22 * k, 500, 0.78)], room)
      }
      guard let t = p.tex else { continue }
      shade = max(shade, seen)
      texts.append((left - 2 * k, row - Double(t.height) + pad - 6 * k, seen, t))
    }
    for p in lines {
      let age = now - p.came
      let seen = p.seen(now) * (brief ? 1 - smooth((age - 8.5) / 1.2) : 1 - 0.35 * smooth((age - 8.9) / 1.6))
      guard seen > 0 else { continue }
      if p.tex == nil { p.tex = Self.write([(p.key, "Inter", em, 550, 0.92)], room) }
      guard let t = p.tex else { continue }
      bars = max(bars, seen)
      texts.append((left + 27 * k, row - pad, seen, t))
    }
    shade = max(shade, 0.75 * bars)
    guard shade > 0 else { return }
    put(-0.87 * full.width + (left - 0.045 * full.width), 0.265 * full.height - (0.925 * full.height - low), 1.94 * full.width, 1.27 * full.height, shade, 0, nil)
    for (x, y, seen, t) in texts { put(x.rounded(), y.rounded(), Double(t.width), Double(t.height), seen, 1, t) }
    if bars > 0 {
      let b = [0.10, 0.36, 0.60, 0.86].map { Float(0.24 + 0.76 * smooth(Double(bands[Int($0 * 47)]) / 0.85)) }
      put(left, row + em * 1.24 * 0.76 - em * 0.86 + 0.6 * k, 20.8 * k, 0.86 * em, bars, 2, nil, SIMD4(b[0], b[1], b[2], b[3]))
    }
    let e = e()
    e.setRenderPipelineState(Self.pipe)
    for (tag, tex) in tags {
      e.setVertexBytes(tag, length: 48, index: 0)
      e.setFragmentBytes(tag, length: 48, index: 0)
      e.setFragmentTexture(tex, index: 0)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
  }
}
