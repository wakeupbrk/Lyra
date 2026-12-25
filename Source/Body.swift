import MetalKit
import MetalPerformanceShaders

// Letters you could pick up. Body.metal says how; this hands it the frame.
final class Bodies {
  // The same layout as Bulk in Body.metal.
  struct Bulk { var size = SIMD4<Float>(), turn = SIMD4<Float>(), mass = SIMD4<Float>(), heart = SIMD4<Float>() }
  // What the choreography asks for: how far the whole picture is turned, how deep the block is.
  struct Turn { var yaw = 0.0, nod = 0.0, deep = 0.0, melt = 95.0, wobble = 1.0 }
  private(set) var mass: MTLTexture?, press: MTLTexture?, skin: MTLTexture?, peak: MTLTexture?, tilt: MTLTexture?, soft: MTLTexture?
  private var sharp: MTLTexture?
  private static let blur = MPSImageGaussianBlur(device: Stage.gpu, sigma: 2.6)
  private var seeds = [MTLTexture](), pairs = [(MTLTexture, MTLTexture)]()

  private func sheet(_ w: Int, _ h: Int, _ f: MTLPixelFormat, _ usage: MTLTextureUsage) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(1, w), height: max(1, h), mipmapped: false)
    d.usage = usage
    d.storageMode = .private
    return Stage.gpu.makeTexture(descriptor: d)!
  }
  private var used = 0.0
  func rest() { (mass, press, skin, peak, tilt, soft, sharp, seeds, pairs) = (nil, nil, nil, nil, nil, nil, nil, [], []) }
  func sweep(_ now: Double) { if mass != nil, CACurrentMediaTime() - used > 8 { rest() } }
  var fine: Double?  // checks only: lines of the shape map
  private func prepare(_ width: Int, _ height: Int, _ most: Double) {
    used = CACurrentMediaTime()
    let k = min(1, most / Double(height)), w = Int(Double(width) * k), h = Int(Double(height) * k)
    guard mass?.width != w || mass?.height != h else { return }
    mass = sheet(w, h, Stage.ink, [.renderTarget, .shaderRead])
    press = sheet(w, h, .rg16Float, [.renderTarget, .shaderRead])
    // The skin needs half of that; every level below halves it again, down to a few cells a letter.
    var (a, b) = (max(16, Int(Double(w) * 0.52)), max(16, Int(Double(h) * 0.52)))
    skin = sheet(a, b, .r32Float, [.shaderRead, .shaderWrite])
    tilt = sheet(a, b, .rgba16Float, [.shaderRead, .shaderWrite])
    peak = sheet(max(1, a / 16), max(1, b / 16), .r32Float, [.shaderRead, .shaderWrite])
    (seeds, pairs) = ([], [])
    while seeds.count < 6, b >= 24 || seeds.isEmpty {
      seeds.append(sheet(a, b, .rgba16Float, [.shaderRead, .shaderWrite]))
      pairs.append((sheet(a, b, .r32Float, [.shaderRead, .shaderWrite]), sheet(a, b, .r32Float, [.shaderRead, .shaderWrite])))
      (a, b) = (a / 2, b / 2)
    }
  }
  func blow(
    _ cmd: MTLCommandBuffer, _ stage: Stage, _ buffer: MTLBuffer, _ view: [SIMD4<Float>], _ width: Int, _ height: Int, _ turn: Turn, _ veil: Double,
    _ budget: Budget, _ over: Float
  ) -> Bulk {
    prepare(width, height, fine ?? (budget == .smooth ? 1120 : budget == .balanced ? 840 : budget == .light ? 740 : 660))
    let (w0, h0) = (max(1, width), max(1, height))
    let pass = MTLRenderPassDescriptor()
    for (i, t) in [mass!, press!].enumerated() {
      pass.colorAttachments[i].texture = t
      pass.colorAttachments[i].loadAction = .clear
      pass.colorAttachments[i].storeAction = .store
      pass.colorAttachments[i].clearColor = MTLClearColorMake(0, 0, 0, 0)
    }
    let e = cmd.makeRenderCommandEncoder(descriptor: pass)!
    var v = view
    let share = view[1].z  // how many exposures make up this frame
    v[1] = [view[1].x, Float(turn.melt), -1, share]
    e.setRenderPipelineState(Stage.pipes.mass)
    e.setVertexBuffer(buffer, offset: 0, index: 0)
    e.setVertexBytes(v, length: 32, index: 1)
    e.setFragmentBytes(v, length: 32, index: 1)
    e.setFragmentTexture(Stage.type.texture, index: 0)
    Mesh.draw(e, stage.motion.out.count)
    e.endEncoding()

    let c = cmd.makeComputeCommandEncoder()!
    func run(_ name: String, _ textures: [MTLTexture], _ over: MTLTexture) {
      let p = Stage.pipes.steps[name]!
      c.setComputePipelineState(p)
      for (i, t) in textures.enumerated() { c.setTexture(t, index: i) }
      let w = p.threadExecutionWidth, h = p.maxTotalThreadsPerThreadgroup / w
      c.dispatchThreads(MTLSize(width: over.width, height: over.height, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: min(h, 16), depth: 1))
    }
    var k = SIMD4<Float>(Float(turn.melt), 0, 0, 0)
    c.setBytes(&k, length: 16, index: 0)
    run("bodySeed", [mass!, press!, seeds[0]], seeds[0])
    for i in 1..<max(1, seeds.count) { run("bodyShrink", [seeds[i - 1], seeds[i]], seeds[i]) }
    var last: MTLTexture?
    for i in seeds.indices.reversed() {
      var (a, b) = pairs[i]
      // The smallest level starts from nothing; every other from the one below it.
      if let last { run("bodyLift", [last, seeds[i], a], a) } else { run("bodyLift", [seeds[i], seeds[i], a], a) }
      for _ in 0..<(last == nil ? 24 : i == 0 ? 6 : 12) {
        run("bodyRelax", [a, seeds[i], b], b)
        swap(&a, &b)
      }
      last = a
    }
    run("bodySkin", [last!, seeds[0], skin!], skin!)
    run("bodySlope", [skin!, tilt!], tilt!)
    run("bodyPeak", [skin!, peak!], peak!)
    if let behind = stage.mirror ?? stage.fields[0], !stage.overlay {
      if sharp?.height != 180 || sharp?.width != 180 * w0 / h0 {
        sharp = sheet(180 * w0 / h0, 180, Stage.ink, [.shaderRead, .shaderWrite])
        soft = sheet(180 * w0 / h0, 180, Stage.ink, [.shaderRead, .shaderWrite])
      }
      k.y = stage.fields[1] == nil ? 1 : over
      c.setBytes(&k, length: 16, index: 0)
      run("bodySoft", [behind, stage.fields[1] ?? behind, sharp!], sharp!)
      c.endEncoding()
      Self.blur.encode(commandBuffer: cmd, sourceTexture: sharp!, destinationTexture: soft!)
    } else {
      c.endEncoding()
    }
    return Bulk(
      size: [view[0].w, 3.4, Float(turn.deep), Float(height) / 2],
      turn: [Float(cos(turn.yaw)), Float(sin(turn.yaw)), Float(cos(turn.nod)), Float(sin(turn.nod))],
      mass: [Float(turn.melt), Float(budget == .smooth ? 18 : 13) + Float(26 * pow(sin(turn.yaw), 2)), view[1].x, Float(turn.wobble)],
      heart: [view[0].x, view[0].y, stage.hollow ? 1 : stage.overlay ? 0.6 : 0, 0])
  }
}
extension Choreographer {
  // The camera walks around the words: it swings in with every line, then drifts, and never stands still.
  func bulk(_ chosen: Int, _ t: Double, _ made: Finish, _ settled: Double) -> Bodies.Turn {
    var turn = Bodies.Turn()
    let i = max(0, score.index(t))
    var kick = 0.0, side = 1.0
    if score.words.indices.contains(i) {
      let n = score.words[i].phrase, first = score.words[score.phrases[n].lowerBound].start
      side = n % 2 == 0 ? 1 : -1
      let a = max(0, t - first)
      kick = exp(-a * 3.4) * (1 - exp(-a * 30))
    }
    if style(chosen, t) == 35 {
      turn.yaw = orbit(t)
      turn.nod = 0.07 * sin(t * 0.43 + 1.9) - 0.04
      turn.deep = 0.085
      turn.wobble = 1 + 1.5 * bass
      return turn
    }
    turn.yaw = 0.20 * sin(t * 0.55 + 0.6) + side * 0.62 * kick
    turn.nod = 0.09 * sin(t * 0.43 + 1.9) - 0.05 - 0.16 * kick
    turn.deep = made.id == 8 ? 0.006 : made.id == 9 ? 0.010 : 0.022
    turn.wobble = 1 + 1.5 * bass
    turn.melt = runs(chosen, t) || style(chosen, t) == 34 ? min(95, surface(t) * 1.3) : 95
    // As one line gives way to the next, they run together for a moment.
    if score.words.indices.contains(i) {
      let v = handover(score.words[i].phrase + 1, t)
      turn.melt = min(turn.melt, lerp(95, made.id == 9 || made.id == 10 ? 26 : 60, bell((v - 0.5) / 0.28)))
    }
    return turn
  }
}
