import AVFoundation
import AppKit
import MetalKit
import MetalPerformanceShaders
import simd

// The compositor of the promo film (see ReviewPromo.swift for what happens in it): flat pictures in a
// 3D room, real motion blur from many exposures a frame, bloom, lens colour, grain. Checks only.
struct Quad {
  var m = matrix_identity_float4x4
  var size = SIMD4<Float>(), a = SIMD4<Float>(1, 1, 1, 1), b = SIMD4<Float>(1, 1, 1, 1)
  var uv = SIMD4<Float>(0, 0, 1, 1), k = SIMD4<Float>()  // mode, softness, alpha, extra
}
struct Lens {
  var flash = SIMD4<Float>(1, 1, 1, 0)
  var a = SIMD4<Float>(0, 0, 0.35, 0.04)  // colour split, zoom blur, bloom, grain
  var b = SIMD4<Float>(0, 0, 0.28, 0)  // invert, glitch, vignette, time
  var c = SIMD4<Float>(0, 0, 1, 0)  // side blur x, y, exposure
}
private let source = """
#include <metal_stdlib>
using namespace metal;
struct Quad { float4x4 m; float4 size, a, b, uv, k; };
struct Lens { float4 flash, a, b, c; };
struct V { float4 at [[position]]; float2 uv, px; };
vertex V quadV(uint i [[vertex_id]], constant Quad& q [[buffer(0)]]) {
  float2 c = float2(i & 1, i >> 1), pad = float2(q.size.w);
  V o; float2 p = (c - 0.5) * (q.size.xy + 2 * pad);
  o.at = q.m * float4(p, 0, 1); o.px = p;
  float2 u = p / max(q.size.xy, 1e-4) + 0.5;
  o.uv = q.uv.xy + float2(u.x, 1 - u.y) * q.uv.zw; return o;
}
static float box(float2 p, float2 h, float r) { float2 d = abs(p) - h + r; return length(max(d, 0)) + min(max(d.x, d.y), 0.0) - r; }
fragment float4 quadF(V v [[stage_in]], constant Quad& q [[buffer(0)]], texture2d<float> t [[texture(0)]]) {
  constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
  int mode = int(q.k.x + 0.5); float al = q.k.z;
  float2 h = q.size.xy * 0.5; float d = box(v.px, h, min(q.size.z, min(h.x, h.y)));
  float fw = max(fwidth(d), 1e-4), in = clamp(0.5 - d / fw, 0.0, 1.0);
  float4 tone = mix(q.b, q.a, clamp(v.px.y / max(q.size.y, 1e-4) + 0.5, 0.0, 1.0));
  if (mode == 0) { float4 c = t.sample(s, v.uv); c.rgb *= q.a.rgb; return c * in * al; }                    // picture
  if (mode == 1) { float m = t.sample(s, v.uv).a; return float4(tone.rgb, 1) * (m * tone.a * al); }          // letter
  if (mode == 2) return float4(tone.rgb, 1) * (in * tone.a * al);                                           // box
  if (mode == 3) { float g = exp(-max(d, 0.0) / max(q.k.y, 1e-3)) * clamp(1 - max(d, 0.0) / max(q.size.w, 1e-3), 0.0, 1.0); return float4(tone.rgb * g, g) * (tone.a * al); }  // shadow
  if (mode == 4) { float e = abs(d + q.k.y * 0.5) - q.k.y * 0.5; return float4(tone.rgb, 1) * (clamp(0.5 - e / fw, 0.0, 1.0) * tone.a * al); }  // ring
  if (mode == 5) { float g = exp(-max(d, 0.0) / max(q.k.y, 1e-3)) * clamp(1 - max(d, 0.0) / max(q.size.w, 1e-3), 0.0, 1.0); return float4(tone.rgb * g * tone.a * al, 0); }  // light
  if (mode == 6) { float2 c = floor((v.px + 5000) / q.k.y); float g = fmod(c.x + c.y, 2.0) < 1 ? 0.20 : 0.13; return float4(g, g, g, 1) * (in * al); }  // chequers
  return float4(0);
}
struct S { float4 at [[position]]; float2 uv; };
vertex S fullV(uint i [[vertex_id]]) { S o; float2 c = float2((i << 1) & 2, i & 2); o.at = float4(c * 2 - 1, 0, 1); o.uv = float2(c.x, 1 - c.y); return o; }
constexpr sampler ls(filter::linear, address::clamp_to_edge);
fragment float4 addF(S v [[stage_in]], texture2d<float> t [[texture(0)]], constant float& w [[buffer(0)]]) {
  float3 c = max(t.sample(ls, v.uv).rgb, 0.0); return float4(c * c * w, w);
}
fragment float4 hotF(S v [[stage_in]], texture2d<float> t [[texture(0)]]) {
  float3 c = t.sample(ls, v.uv).rgb; float l = max(c.r, max(c.g, c.b)); return float4(c * smoothstep(0.35, 1.0, l), 1);
}
static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
fragment float4 lensF(S v [[stage_in]], texture2d<float> t [[texture(0)]], texture2d<float> b1 [[texture(1)]], texture2d<float> b2 [[texture(2)]], constant Lens& l [[buffer(0)]]) {
  float2 uv = v.uv, size = float2(t.get_width(), t.get_height());
  if (l.b.y > 0.001) {
    float row = floor(uv.y * 26), n = hash(float2(row, floor(l.b.w * 30)));
    if (n < l.b.y * 0.7) uv.x += (hash(float2(row, floor(l.b.w * 30) + 7)) - 0.5) * 0.22 * l.b.y;
  }
  float2 d = uv - 0.5; float3 c = 0; float wsum = 0;
  int n = (l.a.y > 0.0005 || abs(l.c.x) + abs(l.c.y) > 0.0005) ? 24 : 1;
  float j = n > 1 ? hash(v.at.xy * 0.37 + l.b.w) - 0.5 : 0;
  for (int i = 0; i < n; i++) {
    float f = n > 1 ? (i + 0.5 + j) / n - 0.5 : 0;
    float2 u = 0.5 + d * (1 - l.a.y * (f + 0.5)) + l.c.xy * f;
    float ca = l.a.x * (0.35 + dot(d, d) * 3);
    float2 o = d * ca;
    c += float3(t.sample(ls, u - o).r, t.sample(ls, u).g, t.sample(ls, u + o).b); wsum += 1;
  }
  c /= wsum;
  c += (b1.sample(ls, uv).rgb * 0.55 + b2.sample(ls, uv).rgb * 0.75) * l.a.z;
  c *= l.c.z;
  c *= 1 - l.b.z * smoothstep(0.25, 0.95, length(d * float2(1, 1)) * 1.25);
  c = c / (1 + max(c - 0.85, 0.0) * 0.55);
  c = sqrt(max(c, 0.0));
  c = mix(c, 1 - clamp(c, 0.0, 1.0), l.b.x);
  c = mix(c, l.flash.rgb, l.flash.w);
  c += (hash(floor(v.uv * size) * 0.013 + fract(l.b.w * 7.13)) - 0.5) * l.a.w;
  return float4(clamp(c, 0.0, 1.0), 1);
}
"""

// Where something is in the room: pixels, y up, z towards the camera; angles in degrees.
struct Spot3 {
  var x = 0.0, y = 0.0, z = 0.0, rx = 0.0, ry = 0.0, rz = 0.0, sx = 1.0, sy = 1.0
  init(_ x: Double = 0, _ y: Double = 0, _ z: Double = 0, rx: Double = 0, ry: Double = 0, rz: Double = 0, s: Double = 1, sx: Double? = nil, sy: Double? = nil) {
    (self.x, self.y, self.z, self.rx, self.ry, self.rz, self.sx, self.sy) = (x, y, z, rx, ry, rz, sx ?? s, sy ?? s)
  }
  var matrix: simd_float4x4 {
    func turn(_ a: Double, _ axis: SIMD3<Float>) -> simd_float4x4 { simd_float4x4(simd_quatf(angle: Float(a * .pi / 180), axis: axis)) }
    var t = matrix_identity_float4x4
    t.columns.3 = [Float(x), Float(y), Float(z), 1]
    let s = simd_float4x4(diagonal: [Float(sx), Float(sy), 1, 1])
    return t * turn(ry, [0, 1, 0]) * turn(rx, [1, 0, 0]) * turn(rz, [0, 0, 1]) * s
  }
}
typealias Ink = SIMD4<Float>
func ink(_ hex: Int, _ a: Double = 1) -> Ink { [Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255, Float(a)] }

final class Stamp {
  let tex: MTLTexture, w: Double, h: Double, cx: Double, cy: Double  // in ems, from the pen on the baseline
  init(_ tex: MTLTexture, _ w: Double, _ h: Double, _ cx: Double, _ cy: Double) { (self.tex, self.w, self.h, self.cx, self.cy) = (tex, w, h, cx, cy) }
}
struct Line2 { var letters: [(Stamp?, Double)], width: Double, cap: Double }

final class Film {
  static let gpu = Stage.gpu
  let W: Int, H: Int
  var w: Double { Double(W) }
  var h: Double { Double(H) }
  var tall: Bool { H > W }
  var list = [(Quad, MTLTexture?)]()
  var lens = Lens()
  var beads = [Splash.Bead]()  // water on it
  private let wetLens = Splash()
  var stack = [matrix_identity_float4x4]
  private let queue = Film.gpu.makeCommandQueue()!
  private let quad: MTLRenderPipelineState, add: MTLRenderPipelineState, hot: MTLRenderPipelineState, post: MTLRenderPipelineState
  private let sub: MTLTexture, acc: MTLTexture, half: MTLTexture, soft1: MTLTexture, quarter: MTLTexture, soft2: MTLTexture
  private var letters = [String: Stamp](), lines = [String: Line2]()
  let blank: MTLTexture

  init(_ W: Int, _ H: Int) throws {
    (self.W, self.H) = (W, H)
    let lib = try Film.gpu.makeLibrary(source: source, options: nil)
    func pipe(_ v: String, _ f: String, _ format: MTLPixelFormat, _ mix: Int) throws -> MTLRenderPipelineState {
      let d = MTLRenderPipelineDescriptor()
      d.vertexFunction = lib.makeFunction(name: v)
      d.fragmentFunction = lib.makeFunction(name: f)
      let c = d.colorAttachments[0]!
      c.pixelFormat = format
      if mix > 0 {
        c.isBlendingEnabled = true
        (c.sourceRGBBlendFactor, c.sourceAlphaBlendFactor) = (.one, .one)
        (c.destinationRGBBlendFactor, c.destinationAlphaBlendFactor) = mix == 1 ? (.oneMinusSourceAlpha, .oneMinusSourceAlpha) : (.one, .one)
      }
      return try Film.gpu.makeRenderPipelineState(descriptor: d)
    }
    func tex(_ w: Int, _ h: Int) -> MTLTexture {
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
      d.usage = [.renderTarget, .shaderRead, .shaderWrite]
      d.storageMode = .private
      return Film.gpu.makeTexture(descriptor: d)!
    }
    quad = try pipe("quadV", "quadF", .rgba16Float, 1)
    add = try pipe("fullV", "addF", .rgba16Float, 2)
    hot = try pipe("fullV", "hotF", .rgba16Float, 0)
    post = try pipe("fullV", "lensF", .bgra8Unorm, 0)
    (sub, acc, half, soft1, quarter, soft2) = (tex(W, H), tex(W, H), tex(W / 2, H / 2), tex(W / 2, H / 2), tex(W / 4, H / 4), tex(W / 4, H / 4))
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
    blank = Film.gpu.makeTexture(descriptor: d)!
  }
  // The camera stands as far away as makes one pixel at z = 0 one pixel on screen.
  private var eye: simd_float4x4 {
    let D = Float(max(w, h) * 1.15)
    var p = matrix_identity_float4x4
    p.columns.0.x = 2 / Float(w)
    p.columns.1.y = 2 / Float(h)
    p.columns.2 = [0, 0, 0, -1 / D]
    p.columns.3 = [0, 0, 0, 1]
    return p
  }
  func group(_ p: Spot3, _ body: () -> Void) {
    stack.append(stack.last! * p.matrix)
    body()
    stack.removeLast()
  }
  func put(_ q: Quad, _ t: MTLTexture?, _ p: Spot3) {
    guard q.k.z > 0.002, abs(p.sx) > 1e-4, abs(p.sy) > 1e-4 else { return }
    var q = q
    q.m = eye * stack.last! * p.matrix
    list.append((q, t))
  }
  func image(_ t: MTLTexture?, _ w: Double, _ h: Double, _ p: Spot3 = Spot3(), round: Double = 0, alpha: Double = 1, dim: Double = 1, uv: SIMD4<Float> = [0, 0, 1, 1]) {
    guard let t else { return }
    put(Quad(size: [Float(w), Float(h), Float(round), 0], a: [Float(dim), Float(dim), Float(dim), 1], uv: uv, k: [0, 0, Float(alpha), 0]), t, p)
  }
  func box(_ w: Double, _ h: Double, _ p: Spot3 = Spot3(), _ c: Ink, _ c2: Ink? = nil, round: Double = 0, alpha: Double = 1) {
    put(Quad(size: [Float(w), Float(h), Float(round), 0], a: c, b: c2 ?? c, k: [2, 0, Float(alpha), 0]), nil, p)
  }
  func ring(_ w: Double, _ h: Double, _ p: Spot3 = Spot3(), _ c: Ink, _ width: Double, round: Double = 0, alpha: Double = 1) {
    put(Quad(size: [Float(w), Float(h), Float(round), 2], a: c, b: c, k: [4, Float(width), Float(alpha), 0]), nil, p)
  }
  func shade(_ w: Double, _ h: Double, _ p: Spot3 = Spot3(), _ c: Ink = [0, 0, 0, 1], _ far: Double, round: Double = 0, alpha: Double = 1, light: Bool = false) {
    put(Quad(size: [Float(w), Float(h), Float(round), Float(far * 4)], a: c, b: c, k: [light ? 5 : 3, Float(far), Float(alpha), 0]), nil, p)
  }
  func chequers(_ w: Double, _ h: Double, _ p: Spot3, round: Double, alpha: Double) {
    put(Quad(size: [Float(w), Float(h), Float(round), 0], k: [6, 30, Float(alpha), 0]), nil, p)
  }
  // Letters are drawn once, large, and scaled from there.
  private let em = 420.0
  func lay(_ s: String, _ face: String, _ font: @autoclosure () -> NSFont, _ track: Double) -> Line2 {
    let key = face + "|" + s + "|\(track)"
    if let l = lines[key] { return l }
    let f = font(), row = NSAttributedString(string: s, attributes: [.font: f])
    let line = CTLineCreateWithAttributedString(row)
    var out = [(Stamp?, Double)](), at = 0
    let n = s.count
    for (i, ch) in s.enumerated() {
      let x = Double(CTLineGetOffsetForStringIndex(line, at, nil)) / em + track * Double(i)
      at += String(ch).utf16.count
      if ch == " " { out.append((nil, x)); continue }
      let k = face + "/" + String(ch)
      if letters[k] == nil { letters[k] = cut(String(ch), f) }
      out.append((letters[k], x))
    }
    let l = Line2(letters: out, width: CTLineGetTypographicBounds(line, nil, nil, nil) / em + track * Double(n - 1), cap: Double(f.capHeight) / em)
    lines[key] = l
    return l
  }
  private func cut(_ s: String, _ f: NSFont) -> Stamp {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor.white]))
    let r = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).insetBy(dx: -8, dy: -8).integral
    let w = max(4, Int(r.width)), h = max(4, Int(r.height))
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.textPosition = CGPoint(x: -r.minX, y: -r.minY)
    CTLineDraw(line, c)
    return Stamp(picture(c), Double(w) / em, Double(h) / em, Double(r.midX) / em, Double(r.midY) / em)
  }
  func picture(_ c: CGContext) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: c.width, height: c.height, mipmapped: true)
    d.usage = [.shaderRead]
    let t = Film.gpu.makeTexture(descriptor: d)!
    t.replace(region: MTLRegionMake2D(0, 0, c.width, c.height), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: c.bytesPerRow)
    let cmd = queue.makeCommandBuffer()!, b = cmd.makeBlitCommandEncoder()!
    b.generateMipmaps(for: t)
    b.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    return t
  }
  func picture(_ im: CGImage) -> MTLTexture {
    let c = CGContext(data: nil, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: im.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
    return picture(c)
  }
  // Faces: "wide", "bold", "mono", "flex:<width 30…150>[:weight]" or any of Vega's own.
  func font(_ face: String) -> NSFont {
    if face == "wide" { return NSFont.systemFont(ofSize: em, weight: .black, width: .expanded) }
    if face == "bold" { return NSFont.systemFont(ofSize: em, weight: .bold) }
    if face == "semi" { return NSFont.systemFont(ofSize: em, weight: .semibold) }
    if face == "mono" { return NSFont.monospacedSystemFont(ofSize: em, weight: .medium) }
    if face.hasPrefix("flex:") {
      let p = face.dropFirst(5).split(separator: ":").compactMap { Double($0) }
      func tag(_ s: String) -> NSNumber { NSNumber(value: s.utf8.reduce(0) { $0 << 8 | Int($1) }) }
      let set = [kCTFontVariationAttribute: [tag("wdth"): NSNumber(value: p[0]), tag("wght"): NSNumber(value: p.count > 1 ? p[1] : 1000), tag("opsz"): NSNumber(value: 96)]] as CFDictionary
      return CTFontCreateCopyWithAttributes(NSFont.systemFont(ofSize: em, weight: .black), em, nil, CTFontDescriptorCreateWithAttributes(set)) as NSFont
    }
    return displayFace(face, em)
  }
  // Writes a line, centred on its capitals. `each` moves single letters: index, count → pose and alpha.
  @discardableResult
  func say(_ s: String, _ face: String, _ size: Double, _ p: Spot3 = Spot3(), _ c: Ink = [1, 1, 1, 1], _ c2: Ink? = nil, align: Double = 0.5, track: Double = -0.02, alpha: Double = 1, each: ((Int, Int) -> (Spot3, Double))? = nil) -> Double {
    let l = lay(s, face, font(face), track)
    group(p) {
      let x0 = -l.width * align * size, n = l.letters.count
      for (i, (letter, x)) in l.letters.enumerated() {
        guard let letter else { continue }
        let (q, a) = each?(i, n) ?? (Spot3(), 1)
        var at = q
        at.x += x0 + (x + letter.cx) * size
        at.y += (letter.cy - l.cap / 2) * size
        put(Quad(size: [Float(letter.w * size), Float(letter.h * size), 0, 0], a: c, b: c2 ?? c, k: [1, 0, Float(alpha * a), 0]), letter.tex, at)
      }
    }
    return l.width * size
  }
  func blur(_ t: MTLTexture, _ sigma: Double) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: t.width / 4, height: t.height / 4, mipmapped: false)
    d.usage = [.shaderRead, .shaderWrite]
    let small = Film.gpu.makeTexture(descriptor: d)!, out = Film.gpu.makeTexture(descriptor: d)!
    let cmd = queue.makeCommandBuffer()!
    MPSImageBilinearScale(device: Film.gpu).encode(commandBuffer: cmd, sourceTexture: t, destinationTexture: small)
    let g = MPSImageGaussianBlur(device: Film.gpu, sigma: Float(sigma / 4))
    g.edgeMode = .clamp
    g.encode(commandBuffer: cmd, sourceTexture: small, destinationTexture: out)
    cmd.commit()
    return out
  }
  // One frame: many exposures added up, then the lens.
  func draw(into out: MTLTexture, shots: Int, _ scene: (Double) -> Void) {
    let cmd = queue.makeCommandBuffer()!
    func pass(_ t: MTLTexture, _ load: MTLLoadAction) -> MTLRenderPassDescriptor {
      let p = MTLRenderPassDescriptor()
      p.colorAttachments[0].texture = t
      p.colorAttachments[0].loadAction = load
      p.colorAttachments[0].storeAction = .store
      p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, load == .clear && t === sub ? 1 : 0)
      return p
    }
    var weight = 1 / Float(shots)
    for s in 0..<shots {
      list.removeAll(keepingCapacity: true)
      // A half-open shutter, and every exposure a hair to the side, which smooths the edges.
      scene((Double(s) + 0.5) / Double(shots) - 0.5)
      let nudge = SIMD2<Float>(Float((Double(s) * 0.7549).truncatingRemainder(dividingBy: 1) - 0.5) * 2 / Float(W), Float((Double(s) * 0.5698).truncatingRemainder(dividingBy: 1) - 0.5) * 2 / Float(H))
      var j = matrix_identity_float4x4
      j.columns.3 = [nudge.x, nudge.y, 0, 1]
      let e = cmd.makeRenderCommandEncoder(descriptor: pass(sub, .clear))!
      e.setRenderPipelineState(quad)
      for (q, t) in list {
        var q = q
        q.m = j * q.m
        e.setVertexBytes(&q, length: MemoryLayout<Quad>.stride, index: 0)
        e.setFragmentBytes(&q, length: MemoryLayout<Quad>.stride, index: 0)
        e.setFragmentTexture(t ?? blank, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      }
      e.endEncoding()
      let a = cmd.makeRenderCommandEncoder(descriptor: pass(acc, s == 0 ? .clear : .load))!
      a.setRenderPipelineState(add)
      a.setFragmentTexture(sub, index: 0)
      a.setFragmentBytes(&weight, length: 4, index: 0)
      a.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      a.endEncoding()
    }
    let b = cmd.makeRenderCommandEncoder(descriptor: pass(half, .clear))!
    b.setRenderPipelineState(hot)
    b.setFragmentTexture(acc, index: 0)
    b.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    b.endEncoding()
    let k = Float(max(W, H)) / 1920
    MPSImageGaussianBlur(device: Film.gpu, sigma: 7 * k).encode(commandBuffer: cmd, sourceTexture: half, destinationTexture: soft1)
    MPSImageBilinearScale(device: Film.gpu).encode(commandBuffer: cmd, sourceTexture: half, destinationTexture: quarter)
    MPSImageGaussianBlur(device: Film.gpu, sigma: 22 * k).encode(commandBuffer: cmd, sourceTexture: quarter, destinationTexture: soft2)
    let e = cmd.makeRenderCommandEncoder(descriptor: pass(beads.isEmpty ? out : wetLens.sheet(W, H), .clear))!
    e.setRenderPipelineState(post)
    for (i, t) in [acc, soft1, soft2].enumerated() { e.setFragmentTexture(t, index: i) }
    e.setFragmentBytes(&lens, length: MemoryLayout<Lens>.stride, index: 0)
    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    e.endEncoding()
    if !beads.isEmpty { wetLens.finish(cmd, wetLens.sheet(W, H), out, beads) }
    cmd.commit()
    cmd.waitUntilCompleted()
  }
}

// One picture drawn by Vega itself, with its own look and words.
final class Plate {
  let stage = Stage(false), look: Look, light: Lighting, score: Score, start: Double
  let vibe: Vibe?
  private var drawn = -1.0
  var clock: ((Double) -> Double)?  // a time of its own, for slow motion
  var tex: MTLTexture? { stage.offline }
  // start: when, in the film, its own clock is at 0
  init(_ w: Int, _ h: Int, _ words: String, way: String? = nil, style: Int = 0, stuff: Int? = nil, scene: Int? = nil, font: String? = nil, theme: String? = nil, vibe: Vibe? = nil, velocity: String? = nil, size: Double = 1, start: Double, room: SIMD4<Double> = .zero, hollow: Bool = false) {
    stage.aim(w, h)
    var l = Look()
    l.keys = [Key(), Key(time: 1)]
    let d = way.flatMap { direction($0) }
    (l.style, l.finish, l.direction, l.theme, l.vibe, l.velocity, l.size) = (style, stuff, d?.id, theme, vibe?.rawValue, velocity, size)
    l.font = font ?? (d == nil ? "Flex" : directorsCut)
    look = l
    var g = Lighting(rotate: nil)
    g.backdrop = scene ?? d?.scenes[0] ?? 1
    g.brightness = 1.04
    light = g
    self.vibe = vibe
    score = Score(parse(words.replacingOccurrences(of: "|", with: "\n")), vibe: vibe, curve: l.graph)
    self.start = start
    (stage.room, stage.cleared) = (room, room)
    if hollow { (stage.filming, stage.hollow) = (true, true) }
  }
  func draw(_ T: Double) {
    guard drawn != T else { return }
    drawn = T
    let m = Model.shared
    m.track = nil
    m.preview = true
    m.look = look
    m.light = light
    stage.verse = score
    m.tint.start = -10
    _ = m.tone
    m.tint.start = -10
    let at = clock?(T) ?? T - start
    (m.reviewTime, m.reviewClock) = (max(0, at), m.session + 40 + (clock == nil ? T : at))
    stage.draw(in: stage)
  }
}
