import MetalKit
import SwiftUI

final class Stage: MTKView, MTKViewDelegate {
  static let gpu = MTLCreateSystemDefaultDevice()!
  static let type = TypeCase(gpu)
  // Apple chips merge the letters inside tile memory. --plain takes the Intel road for testing.
  #if RELEASE
    static let tiles = gpu.supportsFamily(.apple2)
  #else
    static let tiles = gpu.supportsFamily(.apple2) && !CommandLine.arguments.contains("--plain")
  #endif
  static let ink = MTLPixelFormat.rgba16Float
  static let film = MTLPixelFormat.rgb10a2Unorm  // two more bits keep dark gradients smooth
  struct Lines {
    let light: MTLRenderPipelineState, paper: MTLRenderPipelineState
    let glyph: MTLRenderPipelineState, merge: MTLRenderPipelineState
  }
  static let pipes: Lines = {
    // Compiled by shaders.sh, once for each kind of graphics chip.
    let lib = try! gpu.makeLibrary(
      URL: Bundle.main.url(forResource: tiles ? "Stage1" : "Stage0", withExtension: "metallib")!)
    func make(_ v: String, _ f: String, _ plates: Bool, _ set: (MTLRenderPipelineDescriptor) -> Void)
      -> MTLRenderPipelineState
    {
      let p = MTLRenderPipelineDescriptor()
      p.vertexFunction = lib.makeFunction(name: v)
      p.fragmentFunction = lib.makeFunction(name: f)
      p.colorAttachments[0].pixelFormat = !tiles && f == "glyphFragment" ? .invalid : .bgra8Unorm
      if plates, tiles || f == "glyphFragment" { for i in 1...2 { p.colorAttachments[i].pixelFormat = ink } }
      set(p)
      return try! gpu.makeRenderPipelineState(descriptor: p)
    }
    return Lines(
      light: make("screenVertex", "lightFragment", false) { $0.colorAttachments[0].pixelFormat = film },
      paper: make("screenVertex", "backdropFragment", true) { p in
        if tiles { for i in 1...2 { p.colorAttachments[i].writeMask = [] } }
      },
      glyph: make("glyphVertex", "glyphFragment", true) { p in
        p.colorAttachments[0].writeMask = []
        // Shutter samples add up to exactly one, which is what makes the smear look optical.
        for i in 1...2 {
          let c = p.colorAttachments[i]!
          c.isBlendingEnabled = true
          c.sourceRGBBlendFactor = .one
          c.destinationRGBBlendFactor = .one
          c.sourceAlphaBlendFactor = .one
          c.destinationAlphaBlendFactor = .one
        }
      },
      merge: make("screenVertex", "mergeFragment", true) { p in
        if tiles { for i in 1...2 { p.colorAttachments[i].writeMask = [] } }
        let c = p.colorAttachments[0]!
        c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .oneMinusSourceAlpha
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
      })
  }()
  static let queue = gpu.makeCommandQueue()!
  let motion = Choreographer(Stage.type)
  var plates = [MTLTexture]()
  var fields: [MTLTexture?] = [nil, nil]  // the backdrop, and the one it is replacing
  private var crossing: (Int, Int)?, odd = false, lit = -1  // lit: the backdrop in fields[0]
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
  var tile: Int?  // gallery tiles play the sample verse in one fixed style
  var times = [Double]()
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    NotificationCenter.default.removeObserver(
      self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    if let w = window {
      NotificationCenter.default.addObserver(
        self, selector: #selector(visibility), name: NSWindow.didChangeOcclusionStateNotification,
        object: w)
    }
    visibility()
  }
  static let none = Score([])
  private var showing: (score: Score, t: Double, now: Double)?, going: (score: Score, t: Double, now: Double)?
  private var came = -9.0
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
    showing = (wanted, t, now)
    if let g = going {
      let part = (now - g.now) / 0.22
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
  @objc func visibility() {
    isPaused =
      window == nil || (!Model.shared.testing && window?.occlusionState.contains(.visible) != true)
    last = CACurrentMediaTime()
    times = []
  }
  init(_ transparent: Bool, tile: Int? = nil) {
    super.init(frame: .zero, device: Self.gpu)
    overlay = transparent
    self.tile = tile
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
    if now - last > 1.6 / Double(min(hz, cap, max(1, preferredFramesPerSecond))) {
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
    let fps = tile != nil || bill.act != nil ? min(60, going ? b.fps : 30) : m.active ? min(b.fps, cap, hz) : b.idle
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
    if w.isVisible, size != drawableSize, size.width > 0 { drawableSize = size }
  }
  func draw(in view: MTKView) {
    fit()
    guard offline != nil || window?.occlusionState.contains(.visible) == true,
      drawableSize.height > 0
    else { return }
    let m = Model.shared
    let look = m.look
    let prefs = m.light
    let now = m.reviewClock ?? CACurrentMediaTime()
    pace(now)
    // Between songs the wallpaper keeps its light and no words. The sample verse is for the Studio.
    let output = tile == nil && window is OutputPanel
    let plain = tile == nil && self.scene == nil  // the real picture, not a thumbnail
    let silent = output && m.track == nil && !m.preview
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
      t = (now - m.origin).truncatingRemainder(dividingBy: demoLength)
    }
    if title { t = t.truncatingRemainder(dividingBy: 9) }
    let asp = Double(drawableSize.width / drawableSize.height)
    let tone = tile != nil && offline != nil ? m.tone : m.tone(now)
    let palette = tone.glow

    let wanted = trial != nil ? Self.none : sample ? demoScore : title ? m.titleScore : silent ? Self.none : m.score
    let veil = turnover(wanted, &t, now)
    motion.font = look.font
    motion.weight = look.weight ?? 0
    motion.fluid = !title && look.fluid != false
    motion.inks = tone.inks
    motion.asp = asp
    let pulse = Int((bare ? m.time : t) * 50)
    let audio = (!sample && m.analysis.indices.contains(pulse)) ? m.analysis[pulse] : Pulse()
    motion.bass = audio.bass
    motion.hit = audio.hit
    let pick = title ? 13 : tile ?? look.style
    let style = motion.style(pick, t)
    let shutter = 0.030
    let score = motion.score
    let i = score.index(t)
    let moving = motion.busy(t, shutter)
    // Layered styles draw many copies already, so they get fewer samples.
    let budget = m.budget
    let shots = moving ? min(budget.shots, [4, 6].contains(style) ? 12 : 20) : restless.contains(style) ? 2 : 1
    motion.share = 1 / Double(shots)
    // Twice at most: if the letter sheet had to be replaced, everything placed so far is void.
    for _ in 0..<2 {
      let epoch = Self.type.epoch
      motion.out.removeAll(keepingCapacity: true)
      var marks = [0]
      for k in 0..<shots {
        motion.emit(pick, t - shutter * Double(k) / Double(max(1, shots)))
        marks.append(motion.out.count)
      }
      motion.smear(marks)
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
      ? (self.scene ?? prefs.scene, melt) : m.scenery.shown(prefs.scene, now)
    guard let cmd = Self.queue.makeCommandBuffer() else { return }
    if Self.type.stale, let blit = cmd.makeBlitCommandEncoder() {
      blit.generateMipmaps(for: Self.type.texture)
      blit.endEncoding()
      Self.type.stale = false
    }
    let scale = offline != nil ? 2 : (window?.backingScaleFactor ?? 2) * sharp
    let (beat, seam) = Tide.lapped(Tide.phase(now, prefs.speed))
    var uniforms = palette.map { SIMD4<Float>($0, 1) }
    uniforms.append(
      SIMD4(
        beat, Float(prefs.vibrancy), Float(prefs.brightness * (tile == nil && !sample ? score.light(t) : 1)), Float(prefs.blur)))
    uniforms.append(SIMD4(Float(audio.power), Float(t), Float(audio.bass), Float(audio.hit)))
    uniforms.append(SIMD4(Float(style), Float(leaving?.1 ?? 0), Float(scenes[scene].id), Float(asp)))
    uniforms.append(
      SIMD4(0, Float(look.dust), Float(max(1, scale * 0.75)),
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
      // A heavy picture is refreshed every other frame when the display runs faster than 60 Hz.
      let rest = leaving == nil && scenes[scene].heavy && offline == nil && preferredFramesPerSecond > 60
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

    var drawable: CAMetalDrawable?
    let target: MTLTexture
    if let offline {
      target = offline
    } else {
      guard let d = currentDrawable else { return }
      drawable = d
      target = d.texture
    }
    if plates.first?.width != target.width || plates.first?.height != target.height {
      let d = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Self.ink, width: target.width, height: target.height, mipmapped: false)
      d.usage = Self.tiles ? .renderTarget : [.renderTarget, .shaderRead]
      d.storageMode = Self.tiles ? .memoryless : .private
      plates = (0..<2).map { _ in Self.gpu.makeTexture(descriptor: d)! }
    }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = clearColor
    let inks = Self.tiles ? pass : MTLRenderPassDescriptor()
    for k in 1...2 {
      inks.colorAttachments[k].texture = plates[k - 1]
      inks.colorAttachments[k].loadAction = .clear
      inks.colorAttachments[k].storeAction = Self.tiles ? .dontCare : .store
      inks.colorAttachments[k].clearColor = clearColor
    }
    // Without tile memory the letters are drawn first, in a pass of their own.
    let first = Self.tiles ? nil : cmd.makeRenderCommandEncoder(descriptor: inks)
    var enc: MTLRenderCommandEncoder! = first
    func paper() {
      guard !overlay else { return }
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
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
    func begin() {
      first?.endEncoding()
      enc = cmd.makeRenderCommandEncoder(descriptor: pass)
      paper()
    }
    if Self.tiles { begin() }
    if !motion.out.isEmpty,
      let buffer = Self.gpu.makeBuffer(
        bytes: motion.out, length: motion.out.count * MemoryLayout<Glyph>.stride,
        options: .storageModeShared)
    {
      var through = 0.5
      if score.words.indices.contains(i) {
        let r = score.phrases[score.words[i].phrase]
        let from = score.words[r.lowerBound].time
        let to = r.upperBound < score.words.count ? score.words[r.upperBound].time : from + 4
        through = clamp((t - from) / max(0.01, to - from))
      }
      let key = look.pose(through)
      let zoom = key.scale * look.size * (overlay ? prefs.scale : 1)
      // Floating lyrics can move only as far as the whole composition stays on screen.
      let room = overlay ? max(0, 1 - 0.95 * zoom) : 2
      let dx = clamp(2 * (key.x + (overlay ? prefs.x : 0)), -room, room) * asp
      let dy = clamp(-2 * (key.y + (overlay ? prefs.y : 0)), -room, room)
      let view: [SIMD4<Float>] = [
        SIMD4(Float(dx), Float(dy), Float(zoom), Float(asp)),
        SIMD4(Float((overlay ? prefs.opacity : 1) * veil), 0, 0, 0),
      ]
      enc.setRenderPipelineState(Self.pipes.glyph)
      enc.setVertexBuffer(buffer, offset: 0, index: 0)
      enc.setVertexBytes(view, length: 32, index: 1)
      enc.setFragmentTexture(Self.type.texture, index: 0)
      enc.drawPrimitives(
        type: .triangle, vertexStart: 0, vertexCount: 288, instanceCount: motion.out.count)
      if !Self.tiles {
        begin()
        enc.setFragmentTexture(plates[0], index: 0)
        enc.setFragmentTexture(plates[1], index: 1)
      }
      enc.setRenderPipelineState(Self.pipes.merge)
      enc.setFragmentBytes(view, length: 32, index: 1)
      enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    } else if !Self.tiles {
      begin()
    }
    if plain {
      let says = bare && !title && known && trial == nil
        ? m.track.map { Caption.Says(title: $0.name, artist: $0.source == "File" ? "" : $0.artist, why: (m.hush ?? .looking).text) } : nil
      caption.draw(enc, says, CGSize(width: target.width, height: target.height), dock(), overlay, heard.rhythm.bands, now)
    }
    enc.endEncoding()
    if let offline, offline.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
      blit.synchronize(resource: offline)
      blit.endEncoding()
    }
    if offline == nil, tile == nil, m.powerMode == .auto {
      let fps = preferredFramesPerSecond
      cmd.addCompletedHandler { c in
        let cost = c.gpuEndTime - c.gpuStartTime
        DispatchQueue.main.async { Engine.shared.felt(cost, fps, now) }
      }
    }
    if measure, tile == nil, let d = drawable {
      d.addPresentedHandler { [weak self] d in
        let p = d.presentedTime
        DispatchQueue.main.async { self?.record(p) }
      }
    }
    if let d = drawable { cmd.present(d) }
    cmd.commit()
    if offline != nil {
      cmd.waitUntilCompleted()
      gpuTime = cmd.gpuEndTime - cmd.gpuStartTime
    }
  }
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
      fflush(stdout)
      times = [p]
    }
  }
}
let measure = CommandLine.arguments.contains("--measure")
struct CanvasView: NSViewRepresentable {
  func makeNSView(context: Context) -> Stage {
    let stage = Stage(false)
    Model.shared.studio = stage
    return stage
  }
  func updateNSView(_ view: Stage, context: Context) {}
}
struct TileView: NSViewRepresentable {
  let style: Int
  func makeNSView(context: Context) -> Stage { Stage(false, tile: style) }
  func updateNSView(_ view: Stage, context: Context) { view.tile = style }
}
