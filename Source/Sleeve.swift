import MetalKit

// The album cover that opens a song: a thick glass tile that turns in beside the title, hangs there,
// and is flung away when the singing starts. It moves on the same graph as the words.
final class Sleeve {
  static let shared = Sleeve()
  private var picture: NSImage?, texture: MTLTexture?
  private(set) var arrived = -1.0  // when this cover was first there; pictures from the net come late
  // The same layout as Slab in Stage.metal.
  struct Slab { var place = SIMD4<Float>(), turn = SIMD4<Float>(), look = SIMD4<Float>() }
  static let pipe = made(.bgra8Unorm, 4), copy = made(Stage.film, 0)
  private static func made(_ format: MTLPixelFormat, _ extra: Int) -> MTLRenderPipelineState {
    let lib = try! Stage.gpu.makeLibrary(URL: Bundle.main.url(forResource: "Stage", withExtension: "metallib")!)
    let p = MTLRenderPipelineDescriptor()
    p.vertexFunction = lib.makeFunction(name: "sleeveVertex")
    p.fragmentFunction = lib.makeFunction(name: "sleeveFragment")
    for i in 1..<(1 + extra) {
      p.colorAttachments[i].pixelFormat = Stage.ink
      p.colorAttachments[i].writeMask = []
    }
    let c = p.colorAttachments[0]!
    c.pixelFormat = format
    c.isBlendingEnabled = true
    (c.sourceRGBBlendFactor, c.destinationRGBBlendFactor) = (.one, .oneMinusSourceAlpha)
    (c.sourceAlphaBlendFactor, c.destinationAlphaBlendFactor) = (.one, .oneMinusSourceAlpha)
    return try! Stage.gpu.makeRenderPipelineState(descriptor: p)
  }
  func face(_ im: NSImage?) -> MTLTexture? {
    guard let im else { return nil }
    if im !== picture {
      picture = im
      arrived = CACurrentMediaTime()
      texture = im.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap {
        try? MTKTextureLoader(device: Stage.gpu).newTexture(
          cgImage: $0, options: [.SRGB: false, .generateMipmaps: true, .textureUsage: MTLTextureUsage.shaderRead.rawValue])
      }
    }
    return texture
  }
  // The part of the frame the title leaves to it: left, top, right, bottom.
  static func aside(_ asp: Double) -> SIMD4<Double> { asp > 1.1 ? [0.42, 0, 0.055, 0] : [0, 0.46, 0, 0] }
  // The background with the cover hanging in it: what solid letters in front of the cover mirror and bend.
  private var scene: MTLTexture?
  func rest() { (picture, texture, scene) = (nil, nil, nil) }
  func behind(_ cmd: MTLCommandBuffer, _ field: MTLTexture, _ art: MTLTexture, _ slab: Slab) -> MTLTexture? {
    if scene?.width != field.width || scene?.height != field.height || scene?.pixelFormat != field.pixelFormat {
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: field.pixelFormat, width: field.width, height: field.height, mipmapped: false)
      d.usage = [.renderTarget, .shaderRead]
      d.storageMode = .private
      scene = Stage.gpu.makeTexture(descriptor: d)
    }
    guard let scene, field.pixelFormat == Stage.film, let b = cmd.makeBlitCommandEncoder() else { return nil }
    b.copy(from: field, to: scene)
    b.endEncoding()
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = scene
    pass.colorAttachments[0].loadAction = .load
    pass.colorAttachments[0].storeAction = .store
    guard let e = cmd.makeRenderCommandEncoder(descriptor: pass) else { return nil }
    draw(e, art, slab, field, Self.copy)
    e.endEncoding()
    return scene
  }
  // Solid letters stand in front of the cover, so there it hangs in the middle and larger.
  func slab(_ t: Double, _ end: Double, _ asp: Double, _ room: SIMD4<Double>, _ ramp: Ramp, _ grand: Bool = false, late: Double = 0) -> Slab? {
    guard t > 0.05 + late, t < end + 0.1 else { return nil }
    let come = ramp.curve.value((t - 0.05 - late) / (0.62 * ramp.stretch)), go = ramp.flat.value((t - end + 0.42) / 0.5)
    guard go < 1 else { return nil }
    let free = SIMD2(1 - room.x - room.z, 1 - room.y - room.w), k = min(1, 1.12 * free.min())
    let wide = asp > 1.1
    let size = (grand ? (wide ? 0.70 : asp * 0.84) : wide ? min(0.54, asp * 0.30) : asp * 0.62) * k
    let hang = 1 - exp(-max(0, t - 0.6) * 0.35)
    var s = Slab()
    var x = (room.x - room.z) * asp + (wide && !grand ? -0.49 * asp * k : 0), y = (room.w - room.y) + (wide || grand ? 0 : 0.42 * k)
    x += -1.3 * (1 - come) - 1.9 * go
    y += 0.012 * sin(t * 0.9)
    s.place = [Float(x), Float(y), Float(size * (1 + 0.05 * hang)), Float(asp)]
    s.turn = [
      Float(0.07 * sin(t * 0.55 + 1)), Float(lerp(-2.1, grand ? 0.34 : 0.40, come) - (grand ? 0.5 : 0.26) * hang + 0.05 * sin(t * 0.7) - 1.3 * go),
      Float(-0.035 + 0.02 * sin(t * 0.4)), Float(-1.2 * (1 - come) - 0.6 * go),
    ]
    s.look = [Float(smooth((t - late) / 0.18) * (1 - smooth((go - 0.55) / 0.4))), Float(t), grand ? 1 : 0, 0]
    return s
  }
  func draw(_ enc: MTLRenderCommandEncoder, _ art: MTLTexture, _ slab: Slab, _ behind: MTLTexture?, _ pipe: MTLRenderPipelineState = Sleeve.pipe, skin: MTLTexture? = nil, tall: Int = 0) {
    var s = slab
    s.look.w = skin == nil ? 0 : Float(tall)
    enc.setRenderPipelineState(pipe)
    enc.setFrontFacing(.counterClockwise)
    enc.setVertexBytes(&s, length: MemoryLayout<Slab>.stride, index: 0)
    enc.setFragmentBytes(&s, length: MemoryLayout<Slab>.stride, index: 0)
    enc.setFragmentTexture(art, index: 0)
    enc.setFragmentTexture(behind ?? art, index: 1)
    enc.setFragmentTexture(skin ?? art, index: 2)
    enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    enc.setFrontFacing(.clockwise)
  }
}
