import MetalKit
import MetalPerformanceShaders
import SwiftUI

// What the letters are made of. The id is the number the shader and saved looks use, for life.
struct Finish {
  let id: Int, name: String, note: String
  // What the words do to the picture behind them: shade, light, and how far it bends.
  var thrown = SIMD4<Float>(0.30, 0.10, 0, 0)
  var costly = true
  var body = false  // a real shape with light traced over it, see Body.swift
}
let finishes = [
  Finish(id: 0, name: "Flat", note: "Clean print, one color", thrown: [0.66, 0, 0, 0], costly: false),
  Finish(id: 1, name: "Satin", note: "Soft, rounded letters in daylight", thrown: [0.76, 0.10, 0, 0]),
  Finish(id: 2, name: "Chrome", note: "Mirrors the background", thrown: [0.74, 0.10, 0.10, 0]),
  Finish(id: 3, name: "Glass", note: "Bends the background behind it", thrown: [0.46, 0.16, 0.16, 0]),
  Finish(id: 4, name: "Light", note: "Glows and lights up the background", thrown: [0, 0.75, 0, 0]),
  Finish(id: 5, name: "Ink", note: "Colors running through every letter", thrown: [0.76, 0.16, 0, 0]),
  Finish(id: 6, name: "Pearl", note: "Every color, like oil on water", thrown: [0.72, 0.14, 0.08, 0]),
  Finish(id: 7, name: "Molten", note: "Hot inside, cooling at the edge", thrown: [0.52, 0.50, 0, 0]),
  Finish(id: 8, name: "Balloon", note: "Blown up in shiny foil, folds and all", thrown: [0.85, 0.16, 0, 0], body: true),
  Finish(id: 9, name: "Mercury", note: "A real liquid mirror that flows together", thrown: [0.92, 0.10, 0, 0], body: true),
  Finish(id: 10, name: "Jelly", note: "Soft and see-through, wobbles with the bass", thrown: [0.84, 0.34, 0, 0], body: true),
  Finish(id: 11, name: "Crystal", note: "Thick glass that splits the light", thrown: [0.88, 0.20, 0, 0], body: true),
]
func finish(_ id: Int) -> Finish { finishes.first { $0.id == id } ?? finishes[0] }

// One material turns into the next instead of cutting.
final class Finishes {
  private var from = 0, to: Int?, start = -10.0
  func shown(_ wanted: Int, _ now: Double, _ still: Bool) -> (Finish, Finish, Double) {
    if still { return (finish(wanted), finish(wanted), 1) }
    guard let current = to else {
      to = wanted
      return (finish(wanted), finish(wanted), 1)
    }
    let part = clamp((now - start) / 0.9)
    if part >= 1, wanted != current { (from, to, start) = (current, wanted, now) }
    let v = part >= 1 && wanted == current ? 1 : smooth((now - start) / 0.9)
    return (finish(to!), finish(from), v)
  }
}
// The same layout as Finish in Stage.metal.
struct Dress {
  var kind = SIMD4<Float>(), room = SIMD4<Float>()
  var tones = (SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>())
  init(_ d: (Finish, Finish, Double), _ glow: Palette, _ t: Double, _ size: CGSize, paper: Bool, _ hit: Double, _ bass: Double, _ over: Float = 1) {  // over: how far the picture behind has changed into the next one
    kind = [Float(d.0.id), Float(d.1.id), Float(d.2), Float(t.truncatingRemainder(dividingBy: 3600))]
    room = [Float(size.width / size.height), paper ? 1 : 0, Float(size.width), Float(size.height)]
    tones = (SIMD4(glow[0], over), SIMD4(glow[1], 1), SIMD4(glow[2], 1), SIMD4(glow[3], 1))
  }
}
extension Choreographer {
  // The material of the phrase that is on now. A chorus may have its own.
  func made(_ look: Look, _ t: Double) -> Int {
    if let own = look.finish { return own }
    let i = max(0, score.index(t))
    guard score.words.indices.contains(i) else { return way.finish }
    let n = score.words[i].phrase, hook = score.feel.hook
    return hook.indices.contains(n) && hook[n] ? way.loud : way.finish
  }
}
extension Stage {
  // Where the lyrics sit in the frame: the camera of the look, then how liquid they are.
  func frame(_ score: Score, _ i: Int, _ t: Double, _ look: Look, _ prefs: Lighting, _ asp: Double, _ veil: Double) -> [SIMD4<Float>] {
    var through = 0.5
    if score.words.indices.contains(i) {
      let r = score.phrases[score.words[i].phrase]
      let from = score.words[r.lowerBound].time
      let to = r.upperBound < score.words.count ? score.words[r.upperBound].time : from + 4
      through = clamp((t - from) / max(0.01, to - from))
    }
    let key = look.pose(through)
    let cleared = self.cleared + aside * (1 - self.cleared)
    let free = SIMD2(1 - cleared.x - cleared.z, 1 - cleared.y - cleared.w)
    let zoom = key.scale * look.size * (overlay ? prefs.scale : 1) * min(1, 1.12 * free.min())
    // Floating lyrics can move only as far as the whole composition stays on screen.
    let room = overlay ? max(0, 1 - 0.95 * zoom) : 2
    let dx = clamp(2 * (key.x + (overlay ? prefs.x : 0)) + cleared.x - cleared.z, -room, room) * asp
    let dy = clamp(-2 * (key.y + (overlay ? prefs.y : 0)) + cleared.w - cleared.y, -room, room)
    return [
      SIMD4(Float(dx), Float(dy), Float(zoom), Float(asp)),
      SIMD4(Float((overlay ? prefs.opacity : 1) * veil), Float(motion.surface(t)), Float(1 / max(0.01, motion.share)), Float(grain)),
    ]
  }
  private func letters(_ e: MTLRenderCommandEncoder, _ pipe: MTLRenderPipelineState, _ buffer: MTLBuffer, _ view: [SIMD4<Float>], _ n: Int) {
    e.setRenderPipelineState(pipe)
    e.setVertexBuffer(buffer, offset: 0, index: 0)
    e.setVertexBytes(view, length: 32, index: 1)
    e.setFragmentBytes(view, length: 32, index: 1)
    e.setFragmentTexture(Self.type.texture, index: 0)
    Mesh.draw(e, n)
  }
  private func sheet(_ w: Int, _ h: Int, _ usage: MTLTextureUsage) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.ink, width: w, height: h, mipmapped: false)
    d.usage = usage
    d.storageMode = .private
    return Self.gpu.makeTexture(descriptor: d)!
  }
  private func onto(_ cmd: MTLCommandBuffer, _ t: MTLTexture) -> MTLRenderCommandEncoder {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = t
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    return cmd.makeRenderCommandEncoder(descriptor: pass)!
  }
  // The light and shade of the words: drawn small, blurred twice.
  func throwLight(_ cmd: MTLCommandBuffer, _ buffer: MTLBuffer, _ view: [SIMD4<Float>]) {
    let h = 270, w = max(8, Int((270 * Double(view[0].w)).rounded()))
    if halo[0]?.width != w {
      halo = (0..<3).map { _ in sheet(w, h, [.renderTarget, .shaderRead, .shaderWrite]) }
    }
    let e = onto(cmd, halo[2]!)
    // Samples of one frame add up to one, so a single one of them is drawn at full strength.
    letters(e, Self.pipes.cast, buffer, view, motion.first)
    e.endEncoding()
    Self.near.encode(commandBuffer: cmd, sourceTexture: halo[2]!, destinationTexture: halo[0]!)
    Self.far.encode(commandBuffer: cmd, sourceTexture: halo[2]!, destinationTexture: halo[1]!)
  }
  static let near = MPSImageGaussianBlur(device: gpu, sigma: 4.5), far = MPSImageGaussianBlur(device: gpu, sigma: 26)
  // Letters as one liquid, at up to 1600 lines.
  func pour(_ cmd: MTLCommandBuffer, _ buffer: MTLBuffer, _ view: [SIMD4<Float>], _ width: Int, _ height: Int) {
    let k = min(1, 1440 / Double(height))
    let w = Int(Double(width) * k), h = Int(Double(height) * k)
    if pool?.width != w || pool?.height != h { pool = sheet(w, h, [.renderTarget, .shaderRead]) }
    poured = drew
    let e = onto(cmd, pool!)
    var view = view
    view[1].z = -1  // a liquid needs the room around every letter
    letters(e, Self.pipes.pour, buffer, view, motion.out.count)
    e.endEncoding()
  }
}
