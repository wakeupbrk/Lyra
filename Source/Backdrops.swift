import MetalKit
import SwiftUI

// One entry per backdrop, in the order the picker shows them. The id is the number the shader and
// saved settings use, so it never changes and a retired one is never given out again: 0, 2, 4, 5,
// 8, 9, 11 and 16 are gone.
struct Backdrop {
  enum Part { case width, speed, turn, zoom }
  let id: Int, name: String, note: String
  var across = 1600.0  // width of the light field in pixels; soft pictures need very few
  var parts: Set<Part> = [.width, .speed, .turn, .zoom]  // dials that change this picture
  var hole = 0.5  // dark centre until the dial is moved; bright pictures keep further from the words
  var basic = true  // shown at the Basic level
  var heavy = false  // drawn 60 times a second at most; the words keep their own pace
}
let scenes = [
  Backdrop(id: 1, name: "Silk", note: "Heavy satin, sliding over itself", across: 1400),
  Backdrop(id: 18, name: "Chrome", note: "Liquid metal under studio lights", across: 1400),
  Backdrop(id: 13, name: "Lava", note: "Glowing wax that stretches, splits and melts together", across: 1200,
    parts: [.width, .speed, .zoom]),
  Backdrop(id: 19, name: "Oil", note: "Colors swirling on black water", across: 1400,
    parts: [.speed, .turn, .zoom]),
  Backdrop(id: 20, name: "Strands", note: "Thousands of fine threads in a current", across: 1920,
    parts: [.speed, .turn, .zoom], basic: false),
  Backdrop(id: 15, name: "Stars", note: "Flying slowly into a cloud in the cover's colors", across: 1600,
    parts: [.speed, .turn, .zoom], heavy: true),
  Backdrop(id: 21, name: "Galaxy", note: "The same sky in every color at once", across: 1600,
    parts: [.speed, .turn, .zoom], basic: false, heavy: true),
  Backdrop(id: 3, name: "Prism", note: "Ribbons of light behind thick, wavy glass", across: 1920),
  Backdrop(id: 10, name: "Contours", note: "Glowing lines, melting in and out of focus", across: 1920, basic: false, heavy: true),
  Backdrop(id: 14, name: "Rain", note: "Tiny drops running down a foggy window", across: 1920,
    parts: [.width, .speed, .zoom], heavy: true),
  Backdrop(id: 12, name: "Folds", note: "Big soft sheets sliding over each other", across: 1600, basic: false),
  Backdrop(id: 6, name: "Ink", note: "Pigment unfurling in water", across: 1200,
    parts: [.width, .speed, .zoom]),
  Backdrop(id: 7, name: "Halftone", note: "Two inks, printed as dots", across: 480, basic: false),
  Backdrop(id: 17, name: "Black", note: "Nothing but the words", across: 16, parts: []),
]

// Hands every song its own backdrop, and carries one over into the next.
final class Scenery {
  static let turn = 2.4, change = 0.7  // seconds, for a new song and for a pick by hand
  private var dealt = [String: Int](), recent = [Int]()
  private var from = 0, to: Int?, start = -10.0, length = 0.7
  var gentle = false  // the change on its way came from a song

  // A song keeps its backdrop, and none of the last five comes back for a different one.
  func deal(_ song: String, _ now: Int) -> Int {
    if recent.last != now { recent.append(now) }
    let pick: Int
    if let old = dealt[song] {
      pick = old
    } else {
      let pool = scenes.indices.filter { !scenes[$0].parts.isEmpty && !recent.suffix(5).contains($0) }
      pick = pool[Int(song.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) } >> 3 % UInt64(pool.count))]
      dealt[song] = pick
    }
    recent.append(pick)
    return pick
  }
  // What to draw now: the backdrop, and while it is still arriving, the one it replaces with how
  // far along it is. A change that comes in the middle of another waits its turn, so nothing jumps.
  func shown(_ wanted: Int, _ now: Double) -> (Int, (Int, Double)?) {
    guard let current = to else {
      to = wanted
      return (wanted, nil)
    }
    let part = (now - start) / length
    if part >= 0, part < 1 { return (current, (from, max(1e-4, part))) }
    guard wanted != current else { return (current, nil) }
    (from, to, start) = (current, wanted, now)
    length = gentle ? Self.turn : Self.change
    gentle = false
    return (wanted, (from, 1e-4))
  }
}
extension Model {
  var rotating: Bool { light.rotate == true }
  func rotate(_ on: Bool) {
    light.rotate = on ? true : nil
    // Show at once what the option does.
    if on, let track { turn(to: track) }
    persist()
  }
  func turn(to song: Track) {
    let next = scenery.deal(song.id, light.scene)
    if next != light.scene {
      scenery.gentle = true
      light.scene = next
    }
  }
  // Picking one by hand means staying with it.
  func choose(_ scene: Int) {
    light.rotate = nil
    scenery.gentle = false
    light.scene = scene
    persist()
  }
}
extension Lighting {
  // The place in the list. Everything goes through here, so a retired backdrop or one from a newer
  // version is harmless: it becomes the first.
  var scene: Int {
    get { scenes.firstIndex { $0.id == backdrop } ?? 0 }
    set { backdrop = scenes[newValue].id }
  }
  var hole: Double { center ?? scenes[scene].hole }
  var detail: Double { zoom ?? 1 }
  var heading: Double { angle ?? 0 }
  var spread: Double { mix ?? 1 }
  var pulse: Double { swell ?? 0 }
}

// Shader time. Moving the speed dial bends the motion instead of jumping to another moment, and
// the value stays small so the picture is still smooth after days in the menu bar.
enum Tide {
  private static var base = 0.0, mark = 0.0, rate: Double?
  static let lap = 2400.0, seam = 8.0
  static func phase(_ now: Double, _ speed: Double) -> Double {
    let m = Model.shared
    if m.reviewClock != nil { return (now - m.session) * speed }
    if rate != speed {
      if let rate { base += (now - mark) * rate }
      mark = rate == nil ? m.session : now
      rate = speed
    }
    return base + (now - mark) * speed
  }
  // Time within the lap, and how far the shader has dissolved into the next one.
  static func lapped(_ phase: Double) -> (Float, Float) {
    let t = phase.truncatingRemainder(dividingBy: lap)
    return (Float(t), Float(smooth((t - lap + seam) / seam)))
  }
}

// A soft rise on each word, larger when a phrase begins. Depends only on playback time.
func swell(_ score: Score, _ t: Double) -> Double {
  var i = score.index(t)
  var calm = 1.0
  while i >= 0, t - score.words[i].start < 4 {
    let word = score.words[i]
    if !word.text.isEmpty {
      let age = t - word.start
      let lead = score.phrases[word.phrase].lowerBound == i
      calm *= 1 - (lead ? 0.85 : 0.34) * smooth(age / 0.28) * exp(-age * 1.8) * smooth(4 - age)
    }
    i -= 1
  }
  return 1 - calm
}

extension Stage {
  // Slots 8 and 9: the options every backdrop shares.
  func options(_ prefs: Lighting, _ scene: Int, _ t: Double, _ seam: Float) -> [SIMD4<Float>] {
    let turns = scenes[scene].parts.contains(.turn)
    return [
      SIMD4(
        Float(prefs.center ?? scenes[scene].hole), Float(prefs.detail), turns ? Float(prefs.heading * .pi / 180) : 0,
        prefs.pulse > 0 ? Float(prefs.pulse * swell(motion.score, t)) : 0),
      SIMD4(Float(prefs.spread), 0, seam, Float(Tide.lap)),
    ]
  }
  // The light field is soft, so render it small. Grain stays at native resolution.
  func shine(_ cmd: MTLCommandBuffer, _ scene: Int, _ uniforms: [SIMD4<Float>], _ most: Double, _ slot: Int = 0)
  {
    let limit = min(most, scenes[scene].across)
    let factor = min(1, limit / drawableSize.width)
    let w = max(1, Int(drawableSize.width * factor))
    let h = max(1, Int(drawableSize.height * factor))
    if fields[slot]?.width != w || fields[slot]?.height != h {
      let format = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Self.film, width: w, height: h, mipmapped: false)
      format.storageMode = .private
      format.usage = [.shaderRead, .renderTarget]
      fields[slot] = Self.gpu.makeTexture(descriptor: format)
    }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = fields[slot]
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store
    guard let e = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
    e.setRenderPipelineState(Self.pipes.light)
    e.setFragmentBytes(uniforms, length: uniforms.count * 16, index: 0)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    e.endEncoding()
  }
}

// Stills for the picker, drawn one per turn of the run loop by a single offscreen stage.
final class Swatches: ObservableObject {
  static let shared = Swatches()
  @Published var stills = [Int: NSImage]()
  private var running = false, again = false
  func refresh() {
    again = running
    if running { return }
    running = true
    next(0, Stage(false, tile: 1))
  }
  private func next(_ i: Int, _ stage: Stage) {
    guard scenes.indices.contains(i) else {
      running = false
      if again { refresh() }
      return
    }
    if stage.offline == nil { stage.aim(234, 150) }
    stage.scene = i
    let m = Model.shared
    let old = (m.reviewTime, m.reviewClock)
    m.reviewTime = 0
    m.reviewClock = m.session + 40
    stage.draw(in: stage)
    (m.reviewTime, m.reviewClock) = old
    if let im = stage.picture() {
      stills[i] = NSImage(cgImage: im, size: NSSize(width: 78, height: 50))
    }
    DispatchQueue.main.async { self.next(i + 1, stage) }
  }
}
struct SceneView: NSViewRepresentable {
  let scene: Int
  func makeNSView(context: Context) -> Stage {
    let stage = Stage(false, tile: 1)
    stage.scene = scene
    return stage
  }
  func updateNSView(_ view: Stage, context: Context) { view.scene = scene }
}
struct Swatch: View {
  @ObservedObject var m = Model.shared
  @ObservedObject var shelf = Swatches.shared
  let i: Int
  @State private var over = false
  var body: some View {
    let on = m.light.scene == i
    Button {
      m.choose(i)
    } label: {
      VStack(spacing: 5) {
        ZStack {
          Color.black
          if let im = shelf.stills[i] { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) }
          if over { SceneView(scene: i).transition(.opacity) }
        }.frame(width: 78, height: 50).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(
              on ? Skin.coral : Skin.line, lineWidth: on ? 2 : 1))
        Text(scenes[i].name).font(Skin.ui(10.5, on ? .semibold : .regular)).lineLimit(1)
          .minimumScaleFactor(0.85).foregroundStyle(on ? Skin.paper : Skin.mute)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { over = $0 }.animation(.easeOut(duration: 0.15), value: over)
      .help(scenes[i].note).accessibilityLabel(scenes[i].name)
      .accessibilityAddTraits(on ? .isSelected : [])
  }
}
struct BackdropPicker: View {
  @ObservedObject var m = Model.shared
  var body: some View {
    VStack(spacing: 14) {
      Toggle(isOn: Binding(get: { m.rotating }, set: { m.rotate($0) })) {
        Text("New one every song").frame(maxWidth: .infinity, alignment: .leading)
      }.toggleStyle(.switch).controlSize(.small).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
        .help("Each song gets its own background. Picking one below keeps it instead.")
      LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 8), count: 3), spacing: 12) {
        ForEach(m.shownScenes, id: \.self) { Swatch(i: $0) }
      }
    }.onAppear { Swatches.shared.refresh() }
      .onChange(of: m.target) { Swatches.shared.refresh() }
  }
}
// Only the dials that change the chosen picture are shown.
struct BackdropDials: View {
  @ObservedObject var m = Model.shared
  func value(_ path: WritableKeyPath<Lighting, Double?>, _ usual: Double) -> Binding<Double> {
    Binding(get: { m.light[keyPath: path] ?? usual }, set: { m.light[keyPath: path] = $0 })
  }
  var body: some View {
    let parts = scenes[m.light.scene].parts
    let pro = m.level == .pro
    if !parts.isEmpty {
      VStack(alignment: .leading, spacing: 18) {
        Dial(name: "Brightness", value: $m.light.brightness, range: 0.05...1.6)
        Dial(name: "Dark center", value: value(\.center, scenes[m.light.scene].hole), range: 0...1)
        Dial(name: "Lyric swell", value: value(\.swell, 0), range: 0...1)
        if pro, parts.contains(.width) { Dial(name: "Width", value: $m.light.blur, range: 0...1) }
        if pro, parts.contains(.zoom) {
          Dial(name: "Scale", value: value(\.zoom, 1), range: 0.6...1.6)
        }
        if pro, parts.contains(.turn) {
          Dial(
            name: "Angle", value: value(\.angle, 0), range: -90...90,
            show: { "\(Int($0.rounded()))°" })
        }
        if parts.contains(.speed) {
          Dial(
            name: "Speed", value: $m.light.speed, range: 0...2,
            show: { String(format: "%.1f×", $0) })
        }
        if pro {
          Dial(name: "Color", value: $m.light.vibrancy, range: 0...2)
          Dial(name: "Color spread", value: value(\.mix, 1), range: 0...1)
          Dial(name: "Grain", value: $m.look.dust, range: 0...1)
        }
        Button("Reset") {
          let usual = Lighting()
          (m.light.brightness, m.light.vibrancy) = (usual.brightness, usual.vibrancy)
          (m.light.blur, m.light.speed) = (usual.blur, usual.speed)
          (m.light.center, m.light.zoom, m.light.angle) = (nil, nil, nil)
          (m.light.mix, m.light.swell) = (nil, nil)
          m.look.dust = Look().dust
          m.persist()
        }.buttonStyle(Pill())
      }
    }
  }
}
