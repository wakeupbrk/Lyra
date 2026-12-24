import MetalKit
import SwiftUI

// Pictures for songs without words. They follow the music instead, see Beat.swift. One file each in
// Source/Visuals. The id is what saved settings use, so it never changes and is never given out again;
// 8 was tried and dropped.
struct Visual {
  let id: Int, name: String, note: String, file: String
  var across = 1600.0  // width it is drawn at, in pixels
  var dots = 0  // particles, as in its file
  var fluid = false  // carries a liquid along from frame to frame
}
let visuals = [
  Visual(id: 1, name: "Mercury", note: "Liquid metal, one column for each pitch", file: "Mercury"),
  Visual(id: 2, name: "Strings", note: "Glowing threads, plucked by the song", file: "Strings"),
  Visual(id: 3, name: "Black water", note: "Every kick drops into still water", file: "Water"),
  Visual(id: 4, name: "Ink burst", note: "Every kick shoots ink into black water", file: "Burst", fluid: true),
  Visual(id: 5, name: "Gold dust", note: "Sheets of glitter that every kick shakes", file: "Dust", dots: 240_000),
  Visual(id: 6, name: "Sequins", note: "Every kick flips a wave of them over", file: "Sequins"),
  Visual(id: 7, name: "Ferrofluid", note: "The bass pulls spikes out of black liquid", file: "Ferro", across: 1440),
  Visual(id: 9, name: "Pool light", note: "Light on the bottom of a pool at night", file: "Pool", dots: 112_000),
  Visual(id: 10, name: "Fur", note: "Long glossy fur, brushed by the sound", file: "Fur"),
  Visual(id: 11, name: "Cymatics", note: "Water on a plate, shaped by the sound", file: "Cymatics"),
  Visual(id: 12, name: "Sparks", note: "Every kick throws glowing sparks", file: "Sparks", dots: 122_800),
  Visual(id: 13, name: "Flight", note: "Through folded silk that carries the sound", file: "Flight", across: 1200),
]

// Why a song has no words on the screen.
enum Hush: Equatable {
  case looking, instrumental, missing, untimed, offline, off
  var text: String {
    switch self {
    case .looking: return "Looking for lyrics…"
    case .instrumental: return "Instrumental"
    case .missing: return "No lyrics found"
    case .untimed: return "Lyrics found, not timed yet"
    case .offline: return "Can't reach the lyrics service"
    case .off: return "Lyrics are turned off"
    }
  }
}
// Hands every song without words its own visualizer.
final class Deck {
  private var dealt = [String: Int](), recent = [Int]()
  func deal(_ song: String) -> Int {
    if let old = dealt[song] { return old }
    let pool = visuals.map(\.id).filter { !recent.suffix(5).contains($0) }
    let pick = pool[Int(song.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) } >> 3 % UInt64(pool.count))]
    dealt[song] = pick
    recent.append(pick)
    return pick
  }
}
extension Model {
  // nil: a new one every song. 0: none, the background stays.
  var visual: Int? {
    get { light.visual.flatMap { v in v == 0 || visuals.contains { $0.id == v } ? v : nil } }
    set {
      light.visual = newValue
      persist()
    }
  }
  func choose(visual id: Int) {
    visual = id
    trial = (id, CACurrentMediaTime() + 14)
  }
  var visualName: String { visual == 0 ? "Off" : visuals.first { $0.id == visual }?.name ?? "New every song" }
  // How long the opening title stays up when a song turns out to have no words. It always gets to
  // finish the line it is on; after that the small label takes over.
  var cardEnd: Double {
    guard hush != nil else { return 9 }
    return hushAt < 0.4 ? 0 : hushAt < 4.6 ? 4.8 : 8.8
  }
  func quiet(_ why: Hush?) {
    if hush == nil, why != nil { hushAt = CACurrentMediaTime() - origin }
    if hush != why { hush = why }
  }
  var visualItems: [[Item]] {
    let first = [
      Item(name: "New every song", on: visual == nil) { self.visual = nil }, Item(name: "Off", on: visual == 0) { self.visual = 0 },
    ]
    // Basic only turns them on and off. One picked at a higher level stays on offer.
    let shown = level == .basic ? visuals.filter { $0.id == visual } : visuals
    return [first, shown.map { v in Item(name: v.name, on: visual == v.id) { self.choose(visual: v.id) } }]
  }
}

// The compiled pieces of one visualizer. Made once, away from the main thread, so no frame waits.
final class Kit {
  let pipes: [String: MTLRenderPipelineState]
  private static var ready = [Int: Kit](), making = Set<Int>(), broken = Set<Int>()
  static func get(_ v: Visual, wait: Bool) -> Kit? {
    if let k = ready[v.id] { return k }
    if broken.contains(v.id) { return nil }
    if wait {
      ready[v.id] = Kit(v)
      return ready[v.id]
    }
    if making.insert(v.id).inserted {
      DispatchQueue.global(qos: .userInitiated).async {
        let k = Kit(v)
        DispatchQueue.main.async {
          ready[v.id] = k
          if k == nil { broken.insert(v.id) }
          making.remove(v.id)
        }
      }
    }
    return nil
  }
  private init?(_ v: Visual) {
    let gpu = Stage.gpu
    guard let url = Bundle.main.url(forResource: "Visual-" + v.file, withExtension: "metallib"),
      let lib = try? gpu.makeLibrary(URL: url) else { return nil }
    var all = [String: MTLRenderPipelineState]()
    func make(_ name: String, _ f: String, _ format: MTLPixelFormat, _ vertex: String = "screenVertex", _ more: (MTLRenderPipelineDescriptor) -> Void = { _ in }) -> Bool {
      let d = MTLRenderPipelineDescriptor()
      (d.vertexFunction, d.fragmentFunction) = (lib.makeFunction(name: vertex), lib.makeFunction(name: f))
      d.colorAttachments[0].pixelFormat = format
      more(d)
      guard d.vertexFunction != nil, d.fragmentFunction != nil, let p = try? gpu.makeRenderPipelineState(descriptor: d) else { return false }
      all[name] = p
      return true
    }
    var good = make("paint", "paintFragment", .rgba16Float)
    good = good && make("show", "showFragment", .bgra8Unorm) { Stage.over($0, .sourceAlpha) }
    if v.dots > 0 {
      good = good && make("dots", "dotFragment", .rgba16Float, "dotVertex") {
        let a = $0.colorAttachments[0]!
        a.isBlendingEnabled = true
        (a.sourceRGBBlendFactor, a.destinationRGBBlendFactor) = (.one, .one)
        (a.sourceAlphaBlendFactor, a.destinationAlphaBlendFactor) = (.zero, .one)
      }
    }
    if v.fluid {
      for (name, format) in [("move", MTLPixelFormat.rg16Float), ("free", .rg16Float), ("spread", .r16Float), ("press", .r16Float), ("dye", .rgba16Float)] {
        good = good && make(name, name + "Fragment", format)
      }
    }
    guard good else { return nil }
    pipes = all
  }
}
extension Stage {
  // Something laid over the finished picture, in the same pass as the letters.
  static func over(_ d: MTLRenderPipelineDescriptor, _ source: MTLBlendFactor) {
    if tiles { for i in 1...2 { (d.colorAttachments[i].pixelFormat, d.colorAttachments[i].writeMask) = (ink, []) } }
    let a = d.colorAttachments[0]!
    a.isBlendingEnabled = true
    (a.sourceRGBBlendFactor, a.destinationRGBBlendFactor) = (source, .oneMinusSourceAlpha)
    (a.sourceAlphaBlendFactor, a.destinationAlphaBlendFactor) = (.one, .oneMinusSourceAlpha)
  }
}

// One visualizer on one screen, with everything it carries from frame to frame.
final class Act {
  let visual: Visual, w: Int, h: Int
  private let kit: Kit, field: MTLTexture, blank: MTLTexture
  private var past = [MTLTexture](), turn = 0, tick = -1
  private var vel = [MTLTexture](), prs = [MTLTexture](), div: MTLTexture?, dye = [MTLTexture](), fresh = true
  private var inputs = [SIMD4<Float>](), drawn = 0.0

  init?(_ v: Visual, _ kit: Kit, _ w: Int, _ h: Int) {
    (visual, self.kit, self.w, self.h) = (v, kit, w, h)
    func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ mine: Bool = false) -> MTLTexture? {
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
      d.usage = mine ? .shaderRead : [.shaderRead, .renderTarget]
      d.storageMode = !mine ? .private : Stage.gpu.hasUnifiedMemory ? .shared : .managed
      return Stage.gpu.makeTexture(descriptor: d)
    }
    guard let f = tex(.rgba16Float, w, h), let b = tex(.rgba8Unorm, 1, 1, true) else { return nil }
    b.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 4), bytesPerRow: 4)
    (field, blank) = (f, b)
    past = (0..<3).compactMap { _ in tex(.r16Unorm, 48, Hearing.depth, true) }
    guard past.count == 3 else { return nil }
    if v.fluid {
      let sh = 360, sw = min(1280, max(200, 360 * w / max(1, h)))
      vel = (0..<2).compactMap { _ in tex(.rg16Float, sw, sh) }
      prs = (0..<2).compactMap { _ in tex(.r16Float, sw, sh) }
      dye = (0..<2).compactMap { _ in tex(.rgba16Float, w, h) }
      div = tex(.r16Float, sw, sh)
      guard vel.count + prs.count + dye.count == 6, div != nil else { return nil }
    }
  }
  func paint(_ cmd: MTLCommandBuffer, _ m: Hearing.Moment, _ glow: [SIMD3<Float>], _ wide: Double, _ now: Double) {
    let r = m.rhythm
    var u = [
      SIMD4(Float(m.time), Float(r.clock), Float(wide), 2 / Float(h)),
      SIMD4(Float(r.bass), Float(r.mid), Float(r.treble), Float(r.level)),
      SIMD4(Float(r.kick), Float(r.snare), Float(r.hat), m.late),
      SIMD4(Float(r.kickCount), Float(r.snareCount), 0, 0),
    ]
    u += glow.prefix(4).map { SIMD4($0, 1) }
    for list in [r.kicks, r.snares] {
      for i in 0..<8 {
        u.append(i < list.count ? SIMD4(Float(max(0, m.time - list[i].at)), Float(list[i].strength), Float(list[i].a), Float(list[i].b)) : SIMD4(99, 0, 0, 0))
      }
    }
    for list in [r.bands, r.peaks] { for i in 0..<12 { u.append(SIMD4(list[i * 4], list[i * 4 + 1], list[i * 4 + 2], list[i * 4 + 3])) } }
    inputs = u
    if tick != m.tick {
      // The graphics chip may still be reading the last one.
      turn = (turn + 1) % 3
      past[turn].replace(region: MTLRegionMake2D(0, 0, 48, Hearing.depth), mipmapLevel: 0, withBytes: Hearing.shared.past, bytesPerRow: 96)
      tick = m.tick
    }
    func pass(_ name: String, _ to: MTLTexture, _ extra: [MTLTexture] = [], _ then: ((MTLRenderCommandEncoder) -> Void)? = nil) {
      let d = MTLRenderPassDescriptor()
      (d.colorAttachments[0].texture, d.colorAttachments[0].loadAction, d.colorAttachments[0].storeAction) = (to, .dontCare, .store)
      guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
      e.setRenderPipelineState(kit.pipes[name]!)
      e.setFragmentBytes(u, length: u.count * 16, index: 0)
      for (i, t) in ([past[turn], dye.first ?? blank] + extra).enumerated() { e.setFragmentTexture(t, index: i) }
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      then?(e)
      e.endEncoding()
    }
    if visual.fluid, let div {
      if fresh {
        for t in vel + prs + dye + [div] {
          let d = MTLRenderPassDescriptor()
          (d.colorAttachments[0].texture, d.colorAttachments[0].loadAction, d.colorAttachments[0].storeAction) = (t, .clear, .store)
          cmd.makeRenderCommandEncoder(descriptor: d)?.endEncoding()
        }
        fresh = false
      }
      // The liquid moves a sixtieth of a second at a time, whatever the screen does.
      let steps = drawn == 0 ? 1 : min(3, max(1, Int(((now - drawn) * 60).rounded())))
      for _ in 0..<steps {
        pass("move", vel[1], [vel[0]])
        vel.swapAt(0, 1)
        pass("spread", div, [vel[0]])
        for _ in 0..<26 {
          pass("press", prs[1], [prs[0], div])
          prs.swapAt(0, 1)
        }
        pass("free", vel[1], [vel[0], prs[0]])
        vel.swapAt(0, 1)
        pass("dye", dye[1], [vel[0]])
        dye.swapAt(0, 1)
      }
    }
    drawn = now
    pass("paint", field) { [self] e in
      guard visual.dots > 0, let p = kit.pipes["dots"] else { return }
      e.setRenderPipelineState(p)
      e.setVertexBytes(u, length: u.count * 16, index: 0)
      e.setVertexTexture(past[turn], index: 0)
      e.setVertexTexture(blank, index: 1)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: visual.dots)
    }
  }
  func show(_ e: MTLRenderCommandEncoder, _ prefs: Lighting, _ grain: Double, _ alpha: Double) {
    guard let p = kit.pipes["show"], !inputs.isEmpty else { return }
    var dial = SIMD4(Float(prefs.vibrancy), Float(prefs.brightness * 1.043), Float(alpha), Float(grain))
    e.setRenderPipelineState(p)
    e.setFragmentTexture(field, index: 0)
    e.setFragmentBytes(inputs, length: inputs.count * 16, index: 0)
    e.setFragmentBytes(&dial, length: 16, index: 1)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
  }
}

// What is on: a visualizer, or nil for the ordinary background, and the one it is taking over from.
final class Bill {
  static let length = 1.6
  private(set) var act: Act?, gone: Act?
  private var start = -10.0, changing = false
  var id: Int? { act?.visual.id }
  // How far the change has come, 1 when there is none.
  func part(_ now: Double) -> Double { changing ? smooth((now - start) / Self.length) : 1 }
  var covers: Bool { act != nil && !changing }  // nothing of the ordinary background shows
  func want(_ id: Int?, _ w: Double, _ h: Double, _ field: Double, _ now: Double, _ at_once: Bool) {
    if changing, now - start >= Self.length || now < start { (changing, gone) = (false, nil) }
    guard !changing else { return }
    let v = visuals.first { $0.id == id }
    func size(_ v: Visual) -> (Int, Int) {
      let k = min(1, min(field, v.across) / max(1, w))
      return (max(16, Int(w * k)), max(16, Int(h * k)))
    }
    if let v {
      let (fw, fh) = size(v)
      if act?.visual.id == v.id, act?.w == fw, act?.h == fh { return }
      guard let kit = Kit.get(v, wait: at_once), let next = Act(v, kit, fw, fh) else { return }
      let same = act?.visual.id == v.id
      if !same, !at_once { (gone, start, changing) = (act, now, true) }
      act = next
    } else if act != nil {
      if !at_once { (gone, start, changing) = (act, now, true) }
      act = nil
    }
  }
}

// ---- Settings ----
struct VisualSwatch: View {
  @ObservedObject var m = Model.shared
  let v: Visual
  static let stills: [Int: NSImage] = visuals.reduce(into: [:]) { all, v in
    all[v.id] = Bundle.main.url(forResource: "Visual-" + v.file, withExtension: "jpg").flatMap { NSImage(contentsOf: $0) }
  }
  var body: some View {
    let on = m.visual == v.id
    Button {
      m.choose(visual: v.id)
    } label: {
      VStack(spacing: 5) {
        ZStack {
          Color.black
          if let im = Self.stills[v.id] { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) }
        }.frame(width: 78, height: 50).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Skin.coral : Skin.line, lineWidth: on ? 2 : 1))
        Text(v.name).font(Skin.ui(10.5, on ? .semibold : .regular)).lineLimit(1)
          .minimumScaleFactor(0.85).foregroundStyle(on ? Skin.paper : Skin.mute)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).help(v.note).accessibilityLabel(v.name).accessibilityAddTraits(on ? .isSelected : [])
  }
}
// Basic has the two switches; the pictures to choose from come with Medium.
struct VisualPicker: View {
  @ObservedObject var m = Model.shared
  private func note(_ s: String) -> some View {
    Text(s).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
  }
  private func toggle(_ name: String, _ on: Binding<Bool>) -> some View {
    Toggle(isOn: on) { Text(name).frame(maxWidth: .infinity, alignment: .leading) }
      .toggleStyle(.switch).controlSize(.small).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      toggle("Show visualizers", Binding(get: { m.visual != 0 }, set: { m.visual = $0 ? nil : 0 }))
      note("For instrumentals and songs whose lyrics can't be found. A small label says why there are no words.")
      if m.visual != 0 {
        if m.level != .basic {
          toggle("New one every song", Binding(get: { m.visual == nil }, set: { m.visual = $0 ? nil : visuals[0].id }))
          LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 8), count: 3), spacing: 12) {
            ForEach(visuals, id: \.id) { VisualSwatch(v: $0) }
          }
        }
        if Hearing.able {
          toggle("Follow the beat", Binding(get: { m.hears }, set: { m.hears = $0 }))
          note(
            m.hears
              ? "Lyra listens to your music player while a visualizer is on the screen. Nothing is saved or sent."
              : "Without this they move calmly by themselves. Turning it on requests permission to record system audio.")
          if m.hears, m.deaf {
            Text("Lyra hears nothing yet. Allow it under System Audio Recording Only in System Settings.")
              .font(Skin.ui(12, .medium)).foregroundStyle(Skin.paper).fixedSize(horizontal: false, vertical: true)
            Button("Open System Settings") { NSWorkspace.shared.open(SyncRow.settings) }.buttonStyle(Pill())
          }
        }
      }
    }
  }
}
