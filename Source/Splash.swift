import MetalKit

// When a chorus begins, the splash reaches the camera: drops land on the lens, run down and dry up.
// They follow from the song alone, so any moment can be drawn without the ones before it.
final class Splash {
  // The same layout as Bead in Lens.metal.
  struct Bead { var place = SIMD4<Float>(), look = SIMD4<Float>() }
  static let life = 6.0
  private var canvas = [Int: MTLTexture](), small: MTLTexture?, used = [Int: Double](), wet = 0.0
  private static func made(_ v: String, _ f: String, _ over: Bool) -> MTLRenderPipelineState {
    let lib = try! Stage.gpu.makeLibrary(URL: Bundle.main.url(forResource: "Stage", withExtension: "metallib")!)
    let p = MTLRenderPipelineDescriptor()
    p.vertexFunction = lib.makeFunction(name: v)
    p.fragmentFunction = lib.makeFunction(name: f)
    let c = p.colorAttachments[0]!
    c.pixelFormat = .bgra8Unorm
    if over {
      c.isBlendingEnabled = true
      (c.sourceRGBBlendFactor, c.destinationRGBBlendFactor) = (.one, .oneMinusSourceAlpha)
      (c.sourceAlphaBlendFactor, c.destinationAlphaBlendFactor) = (.one, .oneMinusSourceAlpha)
    }
    return try! Stage.gpu.makeRenderPipelineState(descriptor: p)
  }
  private static let plain = made("screenVertex", "lensFragment", false), bead = made("beadVertex", "beadFragment", true)

  // age: since the chorus began; force: how hard it hits; n: which chorus, so that none is like another.
  static func beads(_ age: Double, _ force: Double, _ n: Int, _ asp: Double) -> [Bead] {
    guard age > 0, age < life, force > 0 else { return [] }
    func dice(_ i: Int, _ k: Int) -> Double {
      let v = sin(Double(n * 131 + i) * 12.9898 + Double(k) * 78.233) * 43758.5453
      return v - floor(v)
    }
    var out = [Bead]()
    func add(_ x: Double, _ y: Double, _ r: Double, _ tall: Double, _ seed: Double, _ there: Double, _ run: Double) {
      guard r > 0.0012, there > 0.01, y - r * tall < 1.1 else { return }
      out.append(Bead(place: [Float(x), Float(y), Float(r / asp / tall.squareRoot()), Float(r * tall)], look: [Float(seed), Float(there), Float(run), Float(asp)]))
    }
    for i in 0..<Int((26 * min(1.3, force)).rounded()) {
      let born = 0.03 + 0.42 * dice(i, 1) * dice(i, 2), a = age - born
      guard a > 0 else { continue }
      // Many small ones, a few large; the middle belongs to the words.
      let big = i < 9 ? 0.35 + 0.65 * dice(i, 3) : 0.22 * dice(i, 3), r0 = (0.010 + 0.082 * big) * (0.75 + 0.3 * force) * min(1, asp.squareRoot())
      let turn = dice(i, 4) * 2 * Double.pi, far = 0.30 + 0.75 * dice(i, 5).squareRoot()
      var x = 0.5 + 0.56 * far * cos(turn), y = 0.5 + 0.56 * far * sin(turn)
      if i < 9 {
        // The large ones keep to the sides, or to the top and bottom of a tall picture.
        let side = i % 2 == 0 ? 0.0 : 1.0, off = 0.015 + 0.125 * dice(i, 4)
        (x, y) = asp > 1 ? (abs(side - off), 0.04 + 0.86 * (Double(i / 2) + dice(i, 5)) / 5) : (0.06 + 0.88 * dice(i, 5), abs(side * 0.96 - off))
      }
      guard x > -0.02, x < 1.02, y > -0.02, y < 1.02 else { continue }
      let dry = (2.2 + 3.4 * dice(i, 6)) * (0.75 + 0.5 * big), left = 1 - smooth((a - dry * 0.55) / (dry * 0.45))
      // It lands flat and pulls itself together.
      let land = 1 + 0.55 * exp(-a * 13) * cos(a * 30), r = r0 * land * left.squareRoot() * smooth(a / 0.05)
      var run = 0.0
      // In a tall picture the upper ones would run over the words, so they hold on.
      if r0 > 0.034, asp > 1 || y > 0.6 {
        // The heavy ones let go after a while, and stop and go on their way down.
        let b = max(0, a - 0.5 - 1.6 * dice(i, 7)), speed = 0.04 + 1.5 * r0
        func way(_ b: Double) -> Double { speed * (b + 0.30 * sin(b * 3.1 + turn) - 0.30 * sin(turn)) * smooth(b / 0.6) }
        let slid = max(0, way(b))
        run = b > 0 ? clamp((way(b + 0.03) - way(b - 0.03)) / 0.06 / 0.25) : 0
        // What it leaves on the glass behind it.
        for k in 0..<9 where slid > 0.03 {
          let at = (Double(k) + 0.6 * dice(i, 20 + k)) * (0.02 + 0.45 * r0) + 0.02
          guard at < slid - r0 else { break }
          add(x + (dice(i, 30 + k) - 0.5) * 0.3 * r0, y + at, r0 * (0.07 + 0.13 * dice(i, 40 + k)), 1.1, dice(i, 50 + k), left, 0)
        }
        y += slid
      }
      add(x, y, r, 1 + 0.28 * run, dice(i, 8), smooth(left * 4), run)
    }
    return out
  }
  // Where the picture goes first when it is drawn coarser than the screen, or when drops look at it.
  func sheet(_ w: Int, _ h: Int) -> MTLTexture {
    used[w] = CACurrentMediaTime()
    if let c = canvas[w], c.height == h { return c }
    if canvas.count > 5 { canvas.removeAll() }  // the window has been resized
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]
    d.storageMode = .private
    canvas[w] = Stage.gpu.makeTexture(descriptor: d)!
    return canvas[w]!
  }
  func rest() { (canvas, small, used) = ([:], nil, [:]) }
  func sweep(_ now: Double) {
    let now = CACurrentMediaTime()
    for (w, t) in used where now - t > 8 { (canvas[w], used[w]) = (nil, nil) }
    if now - wet > 8 { small = nil }
  }
  func finish(_ cmd: MTLCommandBuffer, _ from: MTLTexture, _ target: MTLTexture, _ beads: [Bead]) {
    func pass(_ to: MTLTexture) -> MTLRenderCommandEncoder {
      let p = MTLRenderPassDescriptor()
      (p.colorAttachments[0].texture, p.colorAttachments[0].loadAction, p.colorAttachments[0].storeAction) = (to, .dontCare, .store)
      let e = cmd.makeRenderCommandEncoder(descriptor: p)!
      e.setRenderPipelineState(Self.plain)
      e.setFragmentTexture(from, index: 0)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      return e
    }
    if !beads.isEmpty {
      wet = CACurrentMediaTime()
      // They show the picture small, so half of it is plenty.
      let (w, h) = (max(1, target.width / 2), max(1, target.height / 2))
      if small?.width != w || small?.height != h {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
        d.mipmapLevelCount = min(d.mipmapLevelCount, 5)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        small = Stage.gpu.makeTexture(descriptor: d)
      }
      pass(small!).endEncoding()
      if let b = cmd.makeBlitCommandEncoder() {
        b.generateMipmaps(for: small!)
        b.endEncoding()
      }
    }
    let e = pass(target)
    if !beads.isEmpty, let buffer = Parcels.shared.pack(beads) {
      e.setRenderPipelineState(Self.bead)
      e.setVertexBuffer(buffer, offset: 0, index: 0)
      e.setFragmentTexture(small, index: 0)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: beads.count)
    }
    e.endEncoding()
  }
}
// How coarse a frame may be. Letters that rush past the camera cover the screen many times over and are
// blurred anyway: those frames are drawn smaller and enlarged, so that they arrive on time like all others.
final class Gauge {
  static let steps = [0.5, 0.65, 0.8, 1.0]
  private(set) var pace = 1.0  // how this chip compares: 1 is an M1 Pro, 2 takes twice as long
  private(set) var last = 1.0
  // Milliseconds on that chip: what a frame costs whatever its size, and what grows with its pixels.
  // load: how often the letters cover the screen, all exposures together.
  static func work(_ pixels: Double, _ load: Double, _ solid: Bool, _ k: Double) -> Double {
    (solid ? 6.5 : 3) + (solid ? 3 + 3 * load : 3.5 + 1.05 * load) * pixels / 7.72e6 * k * k
  }
  static func big(_ load: Double, _ solid: Bool) -> Bool { load > (solid ? 0.55 : 3) }
  func pick(_ pixels: Double, _ load: Double, _ solid: Bool, _ room: Double) -> Double {
    // Words that stand and can be read are always sharp. Solid letters show more detail than smears do.
    guard Self.big(load, solid) else { last = 1; return 1 }
    let most = room * 1000 * 0.72 / pace, least = solid ? 1 : 0
    // Not finer again in the middle of a move unless there is clearly room.
    last = Self.steps[least...].last { Self.work(pixels, load, solid, $0) <= most * ($0 > last ? 0.88 : 1) } ?? Self.steps[least]
    return last
  }
  // A chip with little to do slows its clock, so only the big frames count, and of those the quick ones more.
  func felt(_ cost: Double, _ work: Double) {
    let now = max(0.1, min(8, cost * 1000 / work))
    pace += (now - pace) * (now < pace ? 0.06 : 0.03)
  }
}
extension Score {
  // How long ago the last of them began, how hard it hit, and which phrase it was.
  func splash(_ t: Double) -> (Double, Double, Int)? {
    guard let n = splashes.last(where: { words[phrases[$0].lowerBound].time - 0.04 < t }) else { return nil }
    let age = t - words[phrases[n].lowerBound].time + 0.04
    guard age < Splash.life else { return nil }
    let force = [Vibe.sad: 0.75, .calm: 0.5, .happy: 0.85, .hyped: 1.25, .dark: 0.9][feel.vibe ?? .happy]!
    return (age, force * lerp(0.75, 1.1, feel.heat(n)), n)
  }
}
