import MetalKit
import SwiftUI

final class Stage: MTKView, MTKViewDelegate {
  static let gpu = MTLCreateSystemDefaultDevice()!
  static let type = TypeCase(gpu)
  static let tiles = true  // the letters are lit inside the tile memory of Apple chips
  static let ink = MTLPixelFormat.rgba16Float
  static let film = MTLPixelFormat.rgb10a2Unorm  // two more bits keep dark gradients smooth
  struct Lines {
    let light: MTLRenderPipelineState, paper: MTLRenderPipelineState
    let glyph: MTLRenderPipelineState, merge: MTLRenderPipelineState
    let cast: MTLRenderPipelineState, pour: MTLRenderPipelineState, pool: MTLRenderPipelineState
    let under: MTLRenderPipelineState, mass: MTLRenderPipelineState, body: MTLRenderPipelineState, steps: [String: MTLComputePipelineState]
  }
  // Premultiplied colour laid over the paper.
  static let over: (MTLRenderPipelineDescriptor) -> Void = { p in
    for i in 1...4 { p.colorAttachments[i].writeMask = [] }
    let c = p.colorAttachments[0]!
    c.isBlendingEnabled = true
    c.sourceRGBBlendFactor = .one
    c.destinationRGBBlendFactor = .oneMinusSourceAlpha
    c.sourceAlphaBlendFactor = .one
    c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
  }
  static let pipes: Lines = {
    // Compiled by shaders.sh, once for each kind of graphics chip.
    let lib = try! gpu.makeLibrary(
      URL: Bundle.main.url(forResource: "Stage", withExtension: "metallib")!)
    func make(_ v: String, _ f: String, _ plates: Bool, _ set: (MTLRenderPipelineDescriptor) -> Void)
      -> MTLRenderPipelineState
    {
      let p = MTLRenderPipelineDescriptor()
      p.vertexFunction = lib.makeFunction(name: v)
      p.fragmentFunction = lib.makeFunction(name: f)
      p.colorAttachments[0].pixelFormat = .bgra8Unorm
      if plates { for i in 1...4 { p.colorAttachments[i].pixelFormat = ink } }
      set(p)
      return try! gpu.makeRenderPipelineState(descriptor: p)
    }
    return Lines(
      light: make("screenVertex", "lightFragment", false) { $0.colorAttachments[0].pixelFormat = film },
      paper: make("screenVertex", "backdropFragment", true) { p in
        for i in 1...4 { p.colorAttachments[i].writeMask = [] }
      },
      glyph: make("glyphVertex", "glyphFragment", true) { p in
        p.colorAttachments[0].writeMask = []
        // Shutter samples add up to exactly one, which is what makes the smear look optical.
        for i in 1...4 {
          let c = p.colorAttachments[i]!
          c.isBlendingEnabled = true
          c.sourceRGBBlendFactor = .one
          c.destinationRGBBlendFactor = .one
          c.sourceAlphaBlendFactor = .one
          c.destinationAlphaBlendFactor = .one
        }
      },
      merge: make("screenVertex", "mergeFragment", true) { p in
        for i in 1...4 { p.colorAttachments[i].writeMask = [] }
        let c = p.colorAttachments[0]!
        c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .oneMinusSourceAlpha
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
      },
      cast: make("glyphVertex", "castFragment", false) { p in
        let c = p.colorAttachments[0]!
        c.pixelFormat = ink
        c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .oneMinusSourceAlpha
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
      },
      pour: make("glyphVertex", "pourFragment", false) { p in
        let c = p.colorAttachments[0]!
        c.pixelFormat = ink
        c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .one
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .one
      },
      pool: make("screenVertex", "poolFragment", true, Stage.over),
      under: make("screenVertex", "underFragment", true, Stage.over),
      mass: make("glyphVertex", "massFragment", false) { p in
        for (i, f) in [ink, .rg16Float].enumerated() {
          let c = p.colorAttachments[i]!
          c.pixelFormat = f
          c.isBlendingEnabled = true
          c.sourceRGBBlendFactor = .one
          c.destinationRGBBlendFactor = .one
          c.sourceAlphaBlendFactor = .one
          c.destinationAlphaBlendFactor = .one
        }
      },
      body: make("bodyVertex", "bodyFragment", true, Stage.over),
      steps: Dictionary(uniqueKeysWithValues: ["bodySeed", "bodyShrink", "bodyLift", "bodyRelax", "bodySkin", "bodySlope", "bodySoft", "bodyPeak", "waterPress", "waterStep", "waterSlope", "waterScene"].map { ($0, try! gpu.makeComputePipelineState(function: lib.makeFunction(name: $0)!)) }))
  }()
  static let queue = gpu.makeCommandQueue()!
  let motion = Choreographer(Stage.type)
  private(set) static var ever = false
  static let all = NSHashTable<Stage>.weakObjects()
  // When it last made a picture; whether it has let go of its textures since, see Rest.swift.
  var drew = -10.0, stripped = true, swept = 0.0, poured = 0.0
  func forget() { (trays, lit, crossing) = ([:], -1, nil) }
  private var trays = [Int: [MTLTexture]]()  // what flat letters are laid out on, by width
  var fields: [MTLTexture?] = [nil, nil]  // the backdrop, and the one it is replacing
  private var crossing: (Int, Int)?, odd = false, lit = -1  // lit: the backdrop in fields[0]
  let water = Water(), lens = Splash(), gauge = Gauge()
  var gauged = false  // checks only: size the frames as on screen
  var soak: Double?  // drops land at this second; for the welcome page and for checks
  var opened: Double?  // a card with a beginning, the welcome page: when it was opened
  var poke: SIMD2<Double>?  // a pretended pointer, for checks
  var hung: (NSImage, Double)?  // for films: a cover that turns in behind solid words, and when
  var mirror: MTLTexture?  // the backdrop with the album cover in it, while a solid title stands in front of that
  var grain = 1.0  // samples in a frame for each one that carries a surface
  var halo: [MTLTexture?] = [nil, nil, nil], pool: MTLTexture?  // see Finish.swift
  let shape = Bodies()  // see Body.swift
  let bill = Bill(), caption = Caption()  // songs without words, see Visuals.swift
  private var heard = Hearing.Moment()
  // What the Dock takes from the left and the bottom of the wallpaper, in pixels.
  private func dock() -> CGSize {
    guard offline == nil, Model.shared.mode == 3, window is OutputPanel, let s = window?.screen else { return covered }
    let k = drawableSize.height / max(1, bounds.height)
    return CGSize(width: (s.visibleFrame.minX - s.frame.minX) * k, height: (s.visibleFrame.minY - s.frame.minY) * k)
  }
  var covered = CGSize.zero, eased = false  // checks only: a pretend Dock, and changes that take their time
  var melt: (Int, Double)?  // checks only: the old backdrop and how far it has gone
  var slow = 0, fast = 0, cap = 120
  var overlay = false, last = CACurrentMediaTime()
  var scene: Int?  // backdrop thumbnails: this backdrop, without words
  var way: Direction?  // cards of the gallery: this direction
  var stuff: Int?, verse: Score?  // the same, for a material and the words it is shown on
  // Parts of the picture that belong to the controls: left, top, right, bottom. The words move over.
  var room = SIMD4<Double>(), cleared = SIMD4<Double>(), aside = SIMD4<Double>()
  var settled = false  // the free part never changes, so words may use its full width
  private let ownFinishes = Finishes()
  var shaded = true  // checks only: floating words without their shadow, which may run off the screen
  var filming = false, hollow = false  // drawing a video, see Clip.swift; hollow is without the background
  var tile: Int?  // gallery tiles play the sample verse in one fixed style
  var times = [Double]()
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    NotificationCenter.default.removeObserver(
      self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    NotificationCenter.default.removeObserver(self, name: Curtain.moved, object: nil)
    if let w = window {
      NotificationCenter.default.addObserver(
        self, selector: #selector(visibility), name: Curtain.moved, object: nil)
      NotificationCenter.default.addObserver(
        self, selector: #selector(visibility), name: NSWindow.didChangeOcclusionStateNotification,
        object: w)
    }
    visibility()
  }
  static let none = Score([])
  // What is on the stage, and what is leaving it because another song has begun.
  private struct Shown {
    var score: Score, t = 0.0, now = 0.0, way: Direction?, pick = 0, style = 0, fluid = false, aside = SIMD4<Double>()
  }
  private var showing: Shown?, going: Shown?
  var paint: Tone?  // colours of its own, for the small pictures
  private var came = -9.0, flung: Double?
  static let flight = 0.72
  // Another score never cuts in: the old words finish on their own time while they fade, then the
  // new ones come up. Returns how visible the words are.
  private func turnover(_ wanted: Score, _ t: inout Double, _ now: Double) -> Double {
    if offline != nil {
      motion.score = wanted
      return 1
    }
    if let s = showing, s.score !== wanted {
      // Nothing to fade if the stage was empty anyway.
      let bare = s.score.words.isEmpty || motion.out.isEmpty
      going = bare ? nil : going ?? s
      if bare { came = now }
    }
    showing = Shown(score: wanted, t: t, now: now, way: showing?.way, pick: showing?.pick ?? 0, style: showing?.style ?? 0, fluid: showing?.fluid ?? false, aside: showing?.aside ?? .zero)
    flung = nil
    if let g = going {
      // The words of the old song break up the way their material does. On a desktop and in a pool they only fade.
      let breaks = tile == nil && scene == nil && !overlay && g.way != nil && ![1, 12].contains(g.style) && !molten.contains(g.style)
      let part = (now - g.now) / (breaks ? Self.flight : 0.22)
      if part >= 0, part < 1, breaks {
        motion.score = g.score
        t = g.t
        (came, flung) = (now, part)
        return 1
      }
      if part >= 0, part < 1 {
        motion.score = g.score
        t = g.t + (now - g.now)
        came = now
        return 1 - smooth(part)
      }
      going = nil
      came = now
    }
    motion.score = wanted
    return smooth((now - came) / 0.18)
  }
  // The words as they were `back` seconds ago.
  private func place(_ pick: Int, _ t: Double, _ back: Double) {
    let from = motion.out.count
    motion.emit(pick, t - (flung == nil ? back : 0))
    if let flung { motion.burst(from, max(0, flung - back / Self.flight), 5, motion.stuff) }
  }
  @objc func visibility() {
    isPaused =
      window == nil || Curtain.closed || (!Model.shared.testing && window?.occlusionState.contains(.visible) != true)
    last = CACurrentMediaTime()
    times = []
  }
  init(_ transparent: Bool, tile: Int? = nil) {
    super.init(frame: .zero, device: Self.gpu)
    overlay = transparent
    self.tile = tile
    Self.all.add(self)
    Self.ever = true
    layer?.isOpaque = false
    clearColor = MTLClearColorMake(0, 0, 0, 0)
    delegate = self
    preferredFramesPerSecond = 120
  }
  required init(coder: NSCoder) { fatalError() }
  override func mouseDown(with event: NSEvent) {
    if tile == nil, Model.shared.mode == 2 { Model.shared.show(0) } else { super.mouseDown(with: event) }
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { tile == nil ? super.hitTest(point) : nil }
  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
  var offline: MTLTexture?

  private func pace(_ now: Double) {
    let m = Model.shared
    let hz = window?.screen?.maximumFramesPerSecond ?? 60
    if !quiet, now - last > 1.6 / Double(min(hz, cap, max(1, preferredFramesPerSecond))) {
      slow += 1
      fast = 0
    } else {
      slow = max(0, slow - 1)
      fast += 1
    }
    if slow > 15 {
      cap = 60
      slow = 0
    }
    if fast > 240 {
      cap = 120
      fast = 0
    }
    last = now
    let b = m.budget
    // Visualizers are made of sixtieths of a second.
    // They go on moving through a pause, so they stay smooth; only a long one saves power.
    let going = tile == nil && bill.act != nil ? Hearing.shared.paused < 60 : m.active
    let hidden = window is OutputPanel && Covered.shared.mostly
    // A wallpaper between songs has no words to keep up with.
    let waiting = window is OutputPanel && m.track == nil && !m.preview && !m.insisted
    let fps = tile != nil || bill.act != nil ? min(60, going && !hidden ? b.fps : 30) : waiting ? b.idle : hidden ? min(30, b.idle) : m.active ? min(b.fps, cap, hz) : b.idle
    if preferredFramesPerSecond != fps { preferredFramesPerSecond = fps }
  }
  // The picture may be drawn smaller than the display and scaled up, which saves the most work.
  private var sharp = 1.0
  private func fit() {
    guard offline == nil, let w = window else { return }
    let full = convertToBacking(bounds).size
    let most = Model.shared.budget.pixels
    sharp = min(1, (most / max(1, full.width * full.height)).squareRoot())
    let size = CGSize(width: (full.width * sharp).rounded(), height: (full.height * sharp).rounded())
    if autoResizeDrawable { autoResizeDrawable = false }
    // A view made before its window has a size starts at scale 0, and then nothing of it is seen.
    if let layer, layer.contentsScale != w.backingScaleFactor { layer.contentsScale = w.backingScaleFactor }
    if w.isVisible, size != drawableSize, size.width > 0 { drawableSize = size }
  }
  private(set) var quiet = false
  private var tock = false, blank = false
  private(set) var spent = [Double](), waited = [Double](), gpu = [Double](), called = [Double](), skipped = [Double]()  // --measure only
  func draw(in view: MTKView) {
    // Words that hardly move and a slow picture behind them look the same at half the pace.
    tock.toggle()
    if quiet, tock, offline == nil {
      if measure { skipped.append(CACurrentMediaTime()) }
      return
    }
    let begun = measure ? CACurrentMediaTime() : 0
    defer { if measure, tile == nil, offline == nil { spent.append((CACurrentMediaTime() - begun) * 1000); called.append(begun) } }
    fit()
    guard offline != nil || window?.occlusionState.contains(.visible) == true,
      drawableSize.height > 0
    else { return }
    drew = CACurrentMediaTime()
    stripped = false
    let m = Model.shared
    var look = m.look
    // A card of the gallery shows its own direction, whatever is set for the lyrics.
    if way != nil { (look.style, look.font, look.finish) = (0, directorsCut, nil) }
    if let stuff { (look.finish, look.font) = (stuff, "Flex") }
    let prefs = m.light
    let now = m.reviewClock ?? CACurrentMediaTime()
    if cleared != room {
      let k = 1 - exp(-clamp(now - last, 0, 0.1) / 0.16)
      cleared += (room - cleared) * k
      if (room - cleared).max() < 1e-4, (cleared - room).max() < 1e-4 { cleared = room }
    }
    pace(now)
    // Between songs the wallpaper keeps its light and no words. The sample verse is for the Studio.
    let output = tile == nil && window is OutputPanel
    let plain = tile == nil && self.scene == nil  // the real picture, not a thumbnail
    let silent = output && m.track == nil && !m.preview && !m.insisted
    let sample = !silent && (tile != nil || m.preview || m.track == nil)
    var t = m.time
    // A song without words opens with its title too. Then a visualizer takes over, with a small label.
    let bare = plain && !sample && !silent && m.score.words.isEmpty
    let since = m.reviewTime ?? now - m.origin
    let known = m.hush != nil || since >= 9
    let title = !sample && !silent && (bare ? since < m.cardEnd : t < m.curtain)
    if bare { t = since }
    let trial = plain && !output && offline == nil ? m.trial.flatMap { now < $0.until ? $0.id : nil } : nil
    if tile != nil, m.reviewTime == nil {
      t = (now - (opened ?? m.origin)).truncatingRemainder(dividingBy: demoLength)
    }
    if title { t = t.truncatingRemainder(dividingBy: 9) }
    let asp = Double(drawableSize.width / drawableSize.height)
    let cover = title && plain && !overlay ? Sleeve.shared.face(m.coverImage) : hung.flatMap { Sleeve.shared.face($0.0) }
    let tone = paint ?? (tile != nil && offline != nil ? m.tone : m.tone(now))
    let palette = tone.glow

    let reel = plain && sample && !output && verse == nil && offline == nil && m.reeling
    if reel { t = m.actTime }
    let wanted = trial != nil ? Self.none : reel ? Showreel.all[m.act].score : sample ? verse ?? demoScore : title ? m.titleScore : silent ? Self.none : m.score
    let veil = turnover(wanted, &t, now)
    motion.way = way ?? m.direction
    let grand = (title || hung != nil) && scene == nil && finish(look.finish ?? motion.way.finish).body
    aside = cover == nil || grand ? .zero : Sleeve.aside(asp)
    motion.font = look.font
    motion.weight = look.weight ?? 0
    motion.fluid = !title && look.fluid != false
    motion.inks = tone.inks
    motion.asp = settled ? asp * (1 - cleared.x - cleared.z) / min(1, 1.12 * (1 - cleared.y - cleared.w)) : asp
    motion.solid = false
    motion.afloat = overlay
    let pulse = Int((bare ? m.time : t) * 50)
    let audio = (!sample && m.analysis.indices.contains(pulse)) ? m.analysis[pulse] : Pulse()
    motion.bass = audio.bass
    motion.hit = audio.hit
    var pick = title ? (grand ? 33 : 28) : way != nil ? 0 : tile ?? look.style
    if let g = going, let way = g.way {
      // Whatever leaves does so in its own look, not in that of the next song.
      (motion.way, motion.fluid, pick, aside) = (way, g.fluid, g.pick, g.aside)
    }
    let style = motion.style(pick, t)
    if going == nil, var s = showing {
      (s.way, s.pick, s.style, s.fluid, s.aside) = (motion.way, pick, style, motion.fluid, aside)
      showing = s
    }
    let shutter = 0.030
    let score = motion.score
    let i = score.index(t)
    let moving = flung != nil || motion.busy(t, shutter)
    // Layered styles draw many copies already, so they get fewer samples.
    let budget = m.budget
    let dress = (tile == nil && !filming ? m.finishes : ownFinishes).shown(motion.made(look, t), now, offline != nil && !filming)
    let liquid = (!title || going != nil) && scene == nil && motion.runs(pick, t)
    // A body has one place at a time; several exposures of it would run together.
    let solid = dress.0.body && scene == nil
    (motion.solid, motion.stuff) = (solid, dress.0.id)
    // Words that move at all, however slowly, get every frame.
    let still = !moving && !solid
    var shots = !moving || solid ? 1 : min(budget.shots, liquid ? 6 : [4, 6].contains(style) ? 12 : 20)
    if moving, shots > 1 {
      // As many samples as the movement needs: none lies further from the next than a few pixels,
      // and fewer when the letters fill the screen many times over.
      motion.share = 1
      motion.out.removeAll(keepingCapacity: true)
      place(pick, t, 0)
      let n = motion.out.count
      place(pick, t, shutter)
      let (far, area) = motion.travel(n)
      let most = area > 1.6 ? min(shots, 10) : area > 0.8 ? min(shots, 14) : shots
      shots = min(most, max(2, Int((far / 0.011).rounded(.up)) + 1))
      // A line in hundreds of pieces: each is small and gone at once, so fewer exposures do.
      if budget != .smooth, n * shots > 900 { shots = max(min(shots, 5), 900 / n) }
    }
    motion.share = 1 / Double(shots)
    shotsNow = shots
    // Which of them carry the surface of the letters; the rest only add colour.
    let every = max(1, Int((Double(shots) / 4).rounded(.up)))
    grain = Double(shots) / Double((shots + every - 1) / every)
    // Twice at most: if the letter sheet had to be replaced, everything placed so far is void.
    for _ in 0..<2 {
      let epoch = Self.type.epoch
      motion.out.removeAll(keepingCapacity: true)
      var marks = [0]
      for k in 0..<shots {
        motion.carries = k % every == 0
        place(pick, t, shutter * Double(k) / Double(max(1, shots)))
        marks.append(motion.out.count)
      }
      motion.smear(marks)
      motion.first = marks[1]
      reach = motion.cover(motion.out.count)  // all exposures together
      // Prepare letters well ahead and one new word at a time, so none lands on a busy frame.
      let made = Self.type.made
      for k in 1..<14 where score.words.indices.contains(i + k) && Self.type.made == made {
        _ = Self.type.shape(score.words[i + k].text, motion.face(score.words[i + k].phrase), score.language)
      }
      if Self.type.epoch == epoch { break }
    }

    if scene != nil { motion.out.removeAll(keepingCapacity: true) }
    if plain, !overlay {
      // Until it is known whether the next song has words, whatever is on stays on.
      let show = trial ?? (!bare ? nil : known ? (m.visual ?? m.track.map { m.deck.deal($0.id) }) : bill.id)
      bill.want(show, drawableSize.width, drawableSize.height, budget.field, now, offline != nil && !eased)
    }
    // Only a real view crosses over. Thumbnails and checks want the finished picture.
    let (scene, leaving) =
      overlay || tile != nil || offline != nil || self.scene != nil
      ? (self.scene ?? way.flatMap { w in scenes.firstIndex { $0.id == w.scenes[0] } } ?? prefs.scene, melt) : m.scenery.shown(prefs.scene, now)
    // Halftone dots have a size of their own, and a caption is small print: both stay as they are.
    let pixels = drawableSize.width * drawableSize.height, load = reach
    // Below Smooth, frames smeared by movement are drawn a little smaller too.
    let hasty = budget != .smooth && !solid && shots >= 5 ? 0.75 : 1.0
    let coarse = plain && !bare && scenes[scene].id != 7 && leaving.map { scenes[$0.0].id != 7 } ?? true && (offline == nil || gauged)
      ? min(hasty, gauge.pick(pixels, load, solid, 1 / Double(offline != nil ? 60 : max(1, preferredFramesPerSecond)))) : 1
    let work = Gauge.work(pixels, load, solid, coarse)
    guard var cmd = Self.queue.makeCommandBuffer() else { return }
    Parcels.shared.begin()
    // For the checks: every part of a frame on its own, and what each costs.
    func lap(_ name: String) {
      guard laps != nil, let next = Self.queue.makeCommandBuffer() else { return }
      cmd.commit()
      cmd.waitUntilCompleted()
      laps![name, default: []].append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000)
      cmd = next
    }
    if Self.type.stale, let blit = cmd.makeBlitCommandEncoder() {
      blit.generateMipmaps(for: Self.type.texture)
      blit.endEncoding()
      Self.type.stale = false
    }
    let scale = offline != nil ? 2 : (window?.backingScaleFactor ?? 2) * sharp
    m.air.breathe(m.vibe, now, still: offline != nil)
    let air = tile == nil ? m.air : Air()
    let (beat, seam) = Tide.lapped(Tide.phase(now, prefs.speed * (tile == nil ? air.speed : 1)))
    let surge = score.surge(t)
    var uniforms = palette.map { SIMD4<Float>($0, 1) }
    uniforms.append(
      SIMD4(
        beat, Float(prefs.vibrancy * air.color), Float(prefs.brightness * air.light * (tile == nil && !sample ? score.light(t) : 1)), Float(prefs.blur)))
    uniforms.append(SIMD4(Float(audio.power), Float(t), Float(audio.bass), Float(audio.hit)))
    uniforms.append(SIMD4(Float(style), Float(leaving?.1 ?? 0), Float(scenes[scene].id), Float(asp)))
    uniforms.append(
      SIMD4(tile == nil && !sample || filming ? Float(surge.0) : 0, Float(look.dust), Float(max(1, scale * 0.75 * coarse)),
        Float(((now - m.session) * 14).truncatingRemainder(dividingBy: 512))))
    var old = uniforms
    uniforms += options(prefs, scene, t, seam)
    if let leaving {
      old[6].z = Float(scenes[leaving.0].id)
      old += options(prefs, leaving.0, t, seam)
    }
    let bytes = uniforms.count * 16

    sent = uniforms
    if bill.act != nil || bill.gone != nil || bare, plain {
      heard = Hearing.shared.moment(now, m, bill.act != nil || bill.gone != nil)
      for a in [bill.gone, bill.act] { a?.paint(cmd, heard, palette, asp, now) }
    }
    if !overlay, !bill.covers {
      // Two at once would miss the frame at 120 Hz. They drift slowly, so they take turns.
      let both = leaving.map { crossing ?? (-1, -1) != ($0.0, scene) } ?? false
      odd.toggle()
      // A heavy picture is refreshed every other frame when the display runs faster than 60 Hz,
      // and any picture while letters rush past in front of it.
      // Below Smooth that goes for every picture: they drift, and the words in front keep the full pace.
      let calm = scenes[scene].heavy ? preferredFramesPerSecond > 60 : false
      let rest = leaving == nil && ((calm || budget != .smooth && preferredFramesPerSecond >= 60 && !quiet) && offline == nil || coarse < 1)
        && lit == scene && fields[0] != nil && odd
      if !rest, leaving == nil || both || odd {
        shine(cmd, scene, uniforms, budget.field)
        lit = scene
      }
      if let leaving {
        if both || !odd { shine(cmd, leaving.0, old, budget.field, 1) }
      } else {
        fields[1] = nil
      }
      crossing = leaving.map { ($0.0, scene) }
    }

    lap("1 backdrop")
    // Floating lyrics between two songs or lines: a clear picture on top of a clear one is work for nothing.
    if overlay, plain, offline == nil {
      let empty = motion.out.isEmpty && !bare && cover == nil
      defer { blank = empty }
      if empty, blank { return }
    }
    var drawable: CAMetalDrawable?
    let target: MTLTexture
    if let offline {
      target = offline
    } else {
      let asked = measure ? CACurrentMediaTime() : 0
      guard let d = currentDrawable else { return }
      if measure { waited.append((CACurrentMediaTime() - asked) * 1000) }
      drawable = d
      target = d.texture
    }
    let (wide, high) = (Int(Double(target.width) * coarse), Int(Double(target.height) * coarse)), direct = coarse == 1
    let letters = Parcels.shared.pack(motion.out)
    let view = frame(score, i, t, look, prefs, asp, veil)
    var stuff = Dress(dress, palette, now - m.session, CGSize(width: wide, height: high), paper: !overlay && !bill.covers,
      motion.hit, motion.bass, Float(leaving?.1 ?? 1))
    var thrown = SIMD4<Float>()
    if plain || tile != nil, !overlay, let letters {
      // The first shutter sample alone is enough for light and shade.
      thrown = dress.0.thrown + (dress.1.thrown - dress.0.thrown) * Float(1 - dress.2)
      thrown *= Float(veil)
      thrown.y *= 1 + 0.5 * Float(motion.hit)
      throwLight(cmd, letters, view)
    }
    // Floating words have no picture of their own behind them, only somebody's windows.
    let floats = overlay && shaded && !hollow && tile == nil && letters != nil
    if floats, let letters { throwLight(cmd, letters, view) }
    lap("2 light and shade")
    // The backdrop is liquid, and the words land in it.
    var wet = SIMD4<Float>()
    var pond: MTLTexture?
    if plain || opened != nil, !overlay, !hollow, !bill.covers, budget != .saver, (prefs.waves ?? 0.5) > 0 {
      pond = water.stir(cmd, letters == nil ? nil : (halo[0]!, halo[1]!), asp, now, hand: hand)
      if pond != nil { wet.x = Float(2 * (prefs.waves ?? 0.5)) }
    }
    lap("3 water")
    let slab = cover == nil ? nil : Sleeve.shared.slab(t, hung != nil ? 1e6 : bare ? m.cardEnd : m.curtain, asp, cleared, score.ramp, grand,
      late: hung?.1 ?? (m.reviewTime != nil || offline != nil ? 0 : max(0, t - (now - Sleeve.shared.arrived))))
    mirror = nil
    if solid, wet.x > 0, let field = fields[0] {
      mirror = water.picture(cmd, field, wet.x, asp, (SIMD3(uniforms[2].x, uniforms[2].y, uniforms[2].z) + SIMD3(uniforms[3].x, uniforms[3].y, uniforms[3].z)) / 2)
    }
    if solid, grand, let cover, let slab, let field = mirror ?? fields[0] { mirror = Sleeve.shared.behind(cmd, field, cover, slab) }
    lap("4 mirror")
    var bulk: Bodies.Bulk?
    if solid, let letters {
      bulk = shape.blow(cmd, self, letters, view, target.width, target.height, motion.bulk(pick, t, dress.0, dress.2), veil, budget, Float(leaving?.1 ?? 1))
      bulk!.size.w = Float(high) / 2
    } else if liquid, let letters { pour(cmd, letters, view, target.width, target.height) }
    if trays[wide]?.first?.height != high {
      if trays.count > 5 { trays.removeAll() }
      let d = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Self.ink, width: wide, height: high, mipmapped: false)
      d.usage = .renderTarget
      d.storageMode = .memoryless
      trays[wide] = (0..<4).map { _ in Self.gpu.makeTexture(descriptor: d)! }
    }
    lap("5 bodies")
    var beads = [Splash.Bead]()
    if wet.x > 0, !title, !sample || filming || soak != nil, let (age, force, n) = soak.map({ (t - $0, 1.0, 7) }) ?? score.splash(t) {
      beads = Splash.beads(age, force * Double(min(1.2, wet.x)), n, asp)
    }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = beads.isEmpty && direct ? target : lens.sheet(wide, high)
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = clearColor
    for k in 1...4 {
      pass.colorAttachments[k].texture = trays[wide]![k - 1]
      pass.colorAttachments[k].loadAction = .clear
      pass.colorAttachments[k].storeAction = .dontCare
      pass.colorAttachments[k].clearColor = MTLClearColorMake(0, 0, 0, 0)
    }
    var enc: MTLRenderCommandEncoder! = nil
    func paper() {
      guard !overlay, !hollow else { return }
      defer {
        let part = bill.part(now)
        bill.gone?.show(enc, prefs, look.dust, bill.act == nil ? 1 - part : 1)
        bill.act?.show(enc, prefs, look.dust, part)
      }
      if bill.covers { return }
      enc.setRenderPipelineState(Self.pipes.paper)
      enc.setFragmentTexture(fields[0], index: 0)
      enc.setFragmentTexture(fields[1] ?? fields[0], index: 1)
      enc.setFragmentBytes(uniforms, length: bytes, index: 0)
      enc.setFragmentBytes(leaving != nil ? old : uniforms, length: bytes, index: 1)
      enc.setFragmentTexture(halo[0] ?? fields[0], index: 2)
      enc.setFragmentTexture(halo[1] ?? fields[0], index: 3)
      enc.setFragmentBytes(&thrown, length: 16, index: 2)
      enc.setFragmentBytes(&wet, length: 16, index: 3)
      enc.setFragmentTexture(pond ?? fields[0], index: 4)
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
    enc = cmd.makeRenderCommandEncoder(descriptor: pass)
    paper()
    if floats, let near = halo[0], let far = halo[1] {
      var how = SIMD4<Float>(0.52, 0.20, 0, 0) * Float(veil)
      enc.setRenderPipelineState(Self.pipes.under)
      enc.setFragmentTexture(near, index: 0)
      enc.setFragmentTexture(far, index: 1)
      enc.setFragmentBytes(&how, length: 16, index: 0)
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
    if let cover, let slab { Sleeve.shared.draw(enc, cover, slab, fields[0], skin: bulk == nil || !grand ? nil : shape.skin, tall: high) }
    if var bulk, let skin = shape.skin, let mass = shape.mass, let peak = shape.peak, let tilt = shape.tilt {
      enc.setRenderPipelineState(Self.pipes.body)
      enc.setVertexTexture(peak, index: 0)
      enc.setVertexBytes(&bulk, length: MemoryLayout<Bodies.Bulk>.stride, index: 0)
      enc.setFragmentBytes(&bulk, length: MemoryLayout<Bodies.Bulk>.stride, index: 0)
      enc.setFragmentTexture(skin, index: 0)
      enc.setFragmentTexture(mirror ?? fields[0] ?? skin, index: 1)
      enc.setFragmentTexture(fields[1] ?? fields[0] ?? skin, index: 2)
      enc.setFragmentTexture(mass, index: 3)
      enc.setFragmentTexture(tilt, index: 4)
      enc.setFragmentTexture(shape.soft ?? skin, index: 5)
      enc.setFragmentBytes(&stuff, length: MemoryLayout<Dress>.stride, index: 2)
      enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: peak.width * peak.height)
    } else if let letters, liquid, let pool {
      enc.setRenderPipelineState(Self.pipes.pool)
      enc.setFragmentTexture(pool, index: 0)
      enc.setFragmentTexture(fields[0] ?? pool, index: 1)
      enc.setFragmentTexture(fields[1] ?? fields[0] ?? pool, index: 2)
      enc.setFragmentBytes(view, length: 32, index: 1)
      enc.setFragmentBytes(&stuff, length: MemoryLayout<Dress>.stride, index: 2)
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      _ = letters
    } else if let buffer = letters {
      enc.setRenderPipelineState(Self.pipes.glyph)
      enc.setVertexBuffer(buffer, offset: 0, index: 0)
      enc.setVertexBytes(view, length: 32, index: 1)
      enc.setFragmentTexture(Self.type.texture, index: 0)
      enc.setFragmentTexture(fields[0] ?? Self.type.texture, index: 1)
      enc.setFragmentBytes(&stuff, length: MemoryLayout<Dress>.stride, index: 2)
      Mesh.draw(enc, motion.out.count)
      enc.setRenderPipelineState(Self.pipes.merge)
      enc.setFragmentTexture(fields[0] ?? Self.type.texture, index: 1)
      enc.setFragmentTexture(fields[1] ?? fields[0] ?? Self.type.texture, index: 2)
      enc.setFragmentBytes(&stuff, length: MemoryLayout<Dress>.stride, index: 2)
      enc.setFragmentBytes(view, length: 32, index: 1)
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
    if plain {
      let says = bare && !title && known && trial == nil
        ? m.track.map { Caption.Says(title: $0.name, artist: $0.source == "File" ? "" : $0.artist, why: (m.hush ?? .looking).text) } : nil
      caption.draw(enc, says, CGSize(width: target.width, height: target.height), dock(), overlay, heard.rhythm.bands, now)
    }
    enc.endEncoding()
    lap("6 picture")
    if !beads.isEmpty || !direct { lens.finish(cmd, lens.sheet(wide, high), target, beads) }
    if let offline, offline.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
      blit.synchronize(resource: offline)
      blit.endEncoding()
    }
    // The next frame may wait if this one was calm all over.
    let calm = still && tile == nil && budget != .smooth && preferredFramesPerSecond == 60 && going == nil && leaving == nil
      && bill.act == nil && bill.gone == nil && beads.isEmpty && slab == nil && surge.0 <= 0
    if offline == nil, tile == nil, m.powerMode == .auto {
      let fps = quiet ? preferredFramesPerSecond / 2 : preferredFramesPerSecond
      cmd.addCompletedHandler { c in
        let cost = c.gpuEndTime - c.gpuStartTime
        DispatchQueue.main.async { Engine.shared.felt(cost, fps, now) }
      }
    }
    if offline == nil, plain, letters != nil, Gauge.big(load, solid) {
      cmd.addCompletedHandler { [gauge] c in
        let cost = c.gpuEndTime - c.gpuStartTime
        DispatchQueue.main.async { gauge.felt(cost, work) }
      }
    }
    if measure, tile == nil, let d = drawable {
      cmd.addCompletedHandler { [weak self] c in
        let g = (c.gpuEndTime - c.gpuStartTime) * 1000
        DispatchQueue.main.async { self?.gpu.append(g) }
      }
      d.addPresentedHandler { [weak self] d in
        let p = d.presentedTime
        DispatchQueue.main.async { self?.record(p) }
      }
    }
    quiet = calm
    sweep(now)
    if let d = drawable { cmd.present(d) }
    Parcels.shared.post(cmd)
    cmd.commit()
    if offline != nil {
      cmd.waitUntilCompleted()
      gpuTime = cmd.gpuEndTime - cmd.gpuStartTime
      if gauged, Gauge.big(load, solid) { gauge.felt(gpuTime, work) }
      laps?["7 drops", default: []].append(gpuTime * 1000)
    }
  }
  var laps: [String: [Double]]?, shotsNow = 1, reach = 0.0
  var gpuTime = 0.0, sent = [SIMD4<Float>]()  // for the checks
  func aim(_ w: Int, _ h: Int) {
    let spec = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    spec.usage = [.renderTarget, .shaderRead]
    spec.storageMode = Self.gpu.hasUnifiedMemory ? .shared : .managed
    isPaused = true
    autoResizeDrawable = false
    drawableSize = CGSize(width: w, height: h)
    offline = Self.gpu.makeTexture(descriptor: spec)
  }
  func picture() -> CGImage? {
    guard let tex = offline else { return nil }
    let row = tex.width * 4
    var data = Data(count: row * tex.height)
    data.withUnsafeMutableBytes {
      tex.getBytes(
        $0.baseAddress!, bytesPerRow: row,
        from: MTLRegionMake2D(0, 0, tex.width, tex.height), mipmapLevel: 0)
    }
    return CGDataProvider(data: data as CFData).flatMap {
      CGImage(
        width: tex.width, height: tex.height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(
          rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue), provider: $0, decode: nil,
        shouldInterpolate: true, intent: .defaultIntent)
    }
  }
  func record(_ p: Double) {
    guard p > 0 else { return }
    times.append(p)
    if let first = times.first, p - first >= 5 {
      let a = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }.sorted()
      print(
        "presented", Double(a.count) / (p - first), "ms p50", a[a.count / 2], "p95",
        a[a.count * 95 / 100], "max", a.last!, drawableSize)
      func row(_ n: String, _ v: [Double]) { let s = v.sorted(); if !s.isEmpty { print("  ", n, String(format: "p50 %.1f p95 %.1f p99 %.1f max %.1f", s[s.count / 2], s[s.count * 95 / 100], s[s.count * 99 / 100], s.last!)) } }
      row("draw", spent)
      row("of it waiting for a drawable", waited)
      row("gpu", gpu)
      row("between calls", zip(called.dropFirst(), called).map { ($0 - $1) * 1000 })
      print("   asked for", preferredFramesPerSecond, "a second")
      (spent, waited, gpu, called, skipped) = ([], [], [], [], [])
      fflush(stdout)
      times = [p]
    }
  }
}
let measure = CommandLine.arguments.contains("--measure")
struct CanvasView: NSViewRepresentable {
  var room = SIMD4<Double>()
  func makeNSView(context: Context) -> Stage {
    let stage = Stage(false)
    Model.shared.studio = stage
    stage.room = room
    stage.cleared = room
    return stage
  }
  func updateNSView(_ view: Stage, context: Context) { view.room = room }
}
