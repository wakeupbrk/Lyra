import AppKit
import MetalKit

// The words touch the backdrop: a small simulation of a sheet of water, see Water.metal.
final class Water {
  // The same layout as Pond in Water.metal.
  struct Pond { var push = SIMD4<Float>(), touch = SIMD4<Float>(), hand = SIMD4<Float>() }
  static let steps = 240.0, rows = 180
  var tapped = false  // a pretended click, for checks
  private var surface = [MTLTexture](), press = [MTLTexture](), slope: MTLTexture?
  private var clock = -1.0, debt = 0.0, pointer: SIMD2<Double>?, held = false

  private func sheet(_ w: Int, _ h: Int, _ f: MTLPixelFormat) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
    d.usage = [.shaderRead, .shaderWrite]
    d.storageMode = .private
    return Stage.gpu.makeTexture(descriptor: d)!
  }
  private var scene: MTLTexture?
  func rest() { (surface, press, slope, scene) = ([], [], nil, nil) }
  // The backdrop as it looks through the waves, half as sharp at most.
  func picture(_ cmd: MTLCommandBuffer, _ field: MTLTexture, _ much: Float, _ asp: Double, _ tint: SIMD3<Float>) -> MTLTexture? {
    guard let slope, let p = Stage.pipes.steps["waterScene"] else { return nil }
    let k = min(1, 1600 / Double(field.width)), w = max(1, Int(Double(field.width) * k)), h = max(1, Int(Double(field.height) * k))
    if scene?.width != w || scene?.height != h { scene = sheet(w, h, Stage.film) }
    guard let scene, let c = cmd.makeComputeCommandEncoder() else { return nil }
    var v = [SIMD4<Float>(much, Float(asp), 0, 0), SIMD4<Float>(tint, 0)]
    c.setComputePipelineState(p)
    for (i, t) in [field, slope, scene].enumerated() { c.setTexture(t, index: i) }
    c.setBytes(&v, length: 32, index: 0)
    c.dispatchThreads(
      MTLSize(width: w, height: h, depth: 1),
      threadsPerThreadgroup: MTLSize(width: p.threadExecutionWidth, height: min(16, p.maxTotalThreadsPerThreadgroup / p.threadExecutionWidth), depth: 1))
    c.endEncoding()
    return scene
  }
  // cast: the letters of this frame, blurred, or nil when there are none. hand: the pointer in 0...1.
  func stir(_ cmd: MTLCommandBuffer, _ cast: (MTLTexture, MTLTexture)?, _ asp: Double, _ now: Double, hand: SIMD2<Double>?) -> MTLTexture? {
    let h = Self.rows, w = max(16, min(1000, Int((Double(h) * asp).rounded())))
    var calm = false
    if slope?.width != w {
      surface = (0..<2).map { _ in sheet(w, h, .rg16Float) }
      press = (0..<2).map { _ in sheet(w, h, .r16Float) }
      slope = sheet(w, h, .rgba16Float)
      calm = true
    }
    let gone = now - clock
    clock = now
    // After a jump there is nothing to go on from.
    if gone < 0 || gone > 0.3 { calm = true }
    debt = calm ? 0 : debt + gone
    let n = Int(debt * Self.steps)
    debt -= Double(n) / Self.steps
    // Nothing to do yet, unless the pointer moves on.
    if !calm, n == 0 { return slope }
    guard let c = cmd.makeComputeCommandEncoder() else { return nil }
    func run(_ name: String, _ textures: [MTLTexture]) {
      let p = Stage.pipes.steps[name]!, over = textures.last!
      c.setComputePipelineState(p)
      for (i, t) in textures.enumerated() { c.setTexture(t, index: i) }
      let w = p.threadExecutionWidth
      c.dispatchThreads(
        MTLSize(width: over.width, height: over.height, depth: 1),
        threadsPerThreadgroup: MTLSize(width: w, height: min(16, p.maxTotalThreadsPerThreadgroup / w), depth: 1))
    }
    var pond = Pond()
    let run1 = 0.80 * Double(h) / Self.steps  // cells a step
    pond.push = [Float(0.42 / Double(max(1, n))), Float(run1 * run1), 0.9925, calm ? 1 : 0]
    pond.hand = [0, 0.030, Float(asp), cast == nil ? 0 : 1]
    if let hand {
      let old = pointer ?? hand, far = (((hand.x - old.x) * asp) * ((hand.x - old.x) * asp) + (hand.y - old.y) * (hand.y - old.y)).squareRoot()
      if far > 0.0004, far < 0.6 {
        pond.touch = [Float(old.x), Float(old.y), Float(hand.x), Float(hand.y)]
        pond.hand.x = Float(min(0.22, 0.02 + far * 2.2) / Double(max(1, n)))
      }
    }
    // A click is a stone thrown in.
    let down = hand != nil && (tapped || NSEvent.pressedMouseButtons & 1 == 1)
    if down, !held, let hand {
      pond.touch = [Float(hand.x), Float(hand.y), Float(hand.x), Float(hand.y)]
      (pond.hand.x, pond.hand.y) = (Float(1.5 / Double(max(1, n))), 0.055)
    }
    held = down
    pointer = hand
    c.setBytes(&pond, length: MemoryLayout<Pond>.stride, index: 0)
    press.swapAt(0, 1)
    run("waterPress", [cast?.0 ?? press[1], cast?.1 ?? press[1], press[0]])
    if calm {
      run("waterPress", [cast?.0 ?? press[0], cast?.1 ?? press[0], press[1]])
      run("waterStep", [surface[1], press[0], press[1], surface[0]])
    }
    for _ in 0..<n {
      run("waterStep", [surface[0], press[0], press[1], surface[1]])
      surface.swapAt(0, 1)
    }
    run("waterSlope", [surface[0], slope!])
    c.endEncoding()
    return slope
  }
}
extension Stage {
  // Where the pointer is on this stage, in 0...1 from the top left. Nowhere, unless the backdrop is to follow it.
  var hand: SIMD2<Double>? {
    if let poke { return poke }
    guard Model.shared.light.cursor == true, offline == nil, let window else { return nil }
    let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
    let q = SIMD2(p.x / max(1, bounds.width), isFlipped ? p.y / max(1, bounds.height) : 1 - p.y / max(1, bounds.height))
    return q.min() >= 0 && q.max() <= 1 ? q : nil
  }
}
