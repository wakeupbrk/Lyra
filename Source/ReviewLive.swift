import AppKit
import SwiftUI

extension Model {
  // --live song.wav [--lines file.lrc] [--every seconds]: the real window while a song really plays, with
  // the sound at zero from its first moment. One picture of the window every few seconds.
  func checkLive(_ out: URL) throws {
    typealias Grab = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"), let song = option("--live") else { return }
    let grab = unsafeBitCast(sym, to: Grab.self), u = URL(fileURLWithPath: song)
    NSApplication.shared.setActivationPolicy(.accessory)
    // --live welcome: the page that greets a new user, in a real window; glass isn't drawn without one.
    if song == "welcome" {
      let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: 40, y: 60), size: WhatsNew.size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
      (w.titleVisibility, w.titlebarAppearsTransparent, w.backgroundColor) = (.hidden, true, .black)
      let view = NSHostingView(rootView: WhatsNew(news: News.current!) {}.ignoresSafeArea())
      view.sizingOptions = []
      w.contentView = view
      w.setContentSize(WhatsNew.size)
      if CommandLine.arguments.contains("--aside") { w.setFrameOrigin(NSPoint(x: -6000, y: 60)) }  // out of the user's sight
      NSApp.finishLaunching()
      w.orderFront(nil)
      for k in 0..<4 {
        let end = Date().addingTimeInterval(k == 0 ? 1.2 : 0.9)
        while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } }
        if let im = grab(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0)?.takeRetainedValue() { try save(im, out.appendingPathComponent("welcome\(k).jpg")) }
      }
      w.close()
      return
    }
    // --live panel: the menu bar panel in a real window, at every level, with the showreel in its preview.
    if song == "panel" {
      let w = NSPanel(contentRect: NSRect(x: 40, y: 60, width: 356, height: 756), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      (light.level, light.online, showreel) = (0, false, true)
      (w.appearance, w.isOpaque, w.backgroundColor) = (NSAppearance(named: .darkAqua), false, .clear)
      NSApp.finishLaunching()
      Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in self.reel() }
      // macOS gives no frames to a window beside the screen, so its preview is asked for them.
      func stages(_ v: NSView) -> [Stage] { (v as? Stage).map { [$0] } ?? v.subviews.flatMap(stages) }
      Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { _ in w.contentView.map(stages)?.forEach { $0.draw(in: $0) } }
      for l in Level.allCases {
        light.level = l.rawValue
        w.contentViewController = NSHostingController(rootView: MenuPanel())
        w.setContentSize(NSHostingView(rootView: MenuPanel()).fittingSize)
        w.setFrameOrigin(CommandLine.arguments.contains("--aside") ? NSPoint(x: -6000, y: 60) : NSPoint(x: 40, y: 60))
        w.orderFront(nil)
        for k in 0..<4 {
          let end = Date().addingTimeInterval(k == 0 ? 1.8 : 0.8)
          while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } }
          if let im = grab(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0)?.takeRetainedValue() { try save(im, out.appendingPathComponent("panel\(l.rawValue)\(k).jpg")) }
        }
      }
      w.close()
      return
    }
    light.level = 2
    light.online = false
    light.power = option("--power").flatMap(Int.init)
    if light.power == 0 { Engine.shared.start() }  // Auto as it is on this Mac right now
    if let l = option("--lines") {
      let t = Track(name: u.deletingPathExtension().lastPathComponent, artist: "Local", album: "", source: "File", time: 0, playing: true)
      try FileManager.default.createDirectory(at: lib, withIntermediateDirectories: true)
      try String(contentsOfFile: l, encoding: .utf8).write(to: file(t), atomically: true, encoding: .utf8)
    }
    if let way = option("--way") {
      guard let d = directions.first(where: { $0.id == way }) else { fatalError("no look called \(way)") }
      look.direction = d.id
    }
    // --wall: the wallpaper instead of the Studio, made the way show(3) makes it, with a pretended click every two seconds.
    // --float: floating over everything, the way show(1) makes it; the pictures get a half white, half dark desktop.
    let floating = CommandLine.arguments.contains("--float"), wall = floating || CommandLine.arguments.contains("--wall")
    let w: NSWindow
    if wall, let s = NSScreen.main {
      let p = OutputPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      p.isOpaque = !floating
      p.hasShadow = false
      p.backgroundColor = floating ? .clear : .black
      p.ignoresMouseEvents = true
      p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
      p.level = floating ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
      let stage = Stage(floating)
      stage.layer?.isOpaque = !floating
      stage.frame = NSRect(origin: .zero, size: s.frame.size)
      p.contentView = stage
      p.setFrame(s.frame, display: true)
      print("pointer on the wallpaper", stage.hand.map { "\($0)" } ?? "elsewhere", "pixels", stage.drawableSize)
      (mode, window, w) = (floating ? 1 : 3, p, p)
      NSApp.finishLaunching()
      p.orderFrontRegardless()
      stage.visibility()
      Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
        let t = CACurrentMediaTime().truncatingRemainder(dividingBy: 2)
        (stage.poke, stage.water.tapped) = ([0.75, 0.35], t < 0.06)
      }
    } else {
      let n = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 1280, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
      n.titleVisibility = .hidden
      n.titlebarAppearsTransparent = true
      n.appearance = NSAppearance(named: .darkAqua)
      n.contentView = NSHostingView(rootView: Studio())
      NSApp.finishLaunching()
      n.setFrameOrigin(NSPoint(x: 0, y: 40))  // a strip of it stays uncovered, or macOS shows no frames at all
      n.orderFront(nil)
      w = n
    }
    func wait(_ s: Double) {
      let end = Date().addingTimeInterval(s)
      while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } }
    }
    wait(CommandLine.arguments.contains("--reel") ? 2.6 : 0.5)
    // --live idle: the Studio before any music plays
    let idle = song == "idle"
    if !idle { try playFile(u, muted: true) }
    showreel = idle || CommandLine.arguments.contains("--reel")  // --reel: the song begins in the middle of the showreel
    if idle { Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in self.reel() } }  // what poll() does in the app
    precondition(idle || player?.volume == 0)
    let from = option("--start").flatMap(Double.init) ?? 0
    if from > 0 { player!.currentTime = from }
    // --curtain: does it rest behind a locked screen, and is it back at once? The real lock first, if there is one.
    if CommandLine.arguments.contains("--curtain") {
      Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in Curtain.look(CACurrentMediaTime()) }
      func state(_ name: String, _ s: Double) -> Bool {
        wait(s)
        let a = studio?.last ?? 0, cpu = clock()
        wait(1)
        let moved = (studio?.last ?? 0) > a
        print(name, "closed", Curtain.closed, "paused", studio?.isPaused ?? true, "drawing", moved, String(format: "%.0f%% cpu", Double(clock() - cpu) / Double(CLOCKS_PER_SEC) * 100))
        return moved
      }
      print("really locked:", Curtain.asked())
      _ = state("as it is", 3)
      Curtain.asked = { false }
      precondition(state("unlocked", 0.4) && studio?.isPaused == false)
      Curtain.asked = { true }
      precondition(state("just locked", 0.2))
      precondition(!state("locked", 2.5) && studio?.isPaused == true)
      studio?.strip()  // as after a long time behind it, see Rest.swift
      precondition(studio?.stripped == true && studio?.fields[0] == nil)
      Curtain.asked = { false }
      precondition(state("unlocked again", 0.4))
      precondition(studio?.stripped == false && studio?.fields[0] != nil)
      if let im = grab(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0)?.takeRetainedValue() { try save(im, out.appendingPathComponent("awake.jpg")) }
      // A song that is already paused leaves the showreel alone; once it plays it takes over, and stays when it is paused.
      func old(_ playing: Bool) -> Track { Track(name: "Last night", artist: "A", album: "B", source: "Test", time: 40, playing: playing) }
      for _ in 0..<4 { receive(old(false)); wait(0.2) }
      precondition(track == nil && reeling)
      receive(old(true)); wait(0.3)
      precondition(track?.name == "Last night" && !reeling)
      for _ in 0..<12 { receive(old(false)); wait(0.2) }
      precondition(track?.playing == false && !reeling, "paused songs stay")
      for _ in 0..<12 { receive(nil); wait(0.2) }
      precondition(track == nil && reeling, "the player was closed")
      print("paused song OK")
      // The app keeps the cover it has while the helper's answers come without one, and takes the next song's.
      func heard(_ n: String, _ c: String?, _ t: Double) -> Track { Track(name: n, artist: "A", album: "B", source: "Test", time: t, playing: true, cover: c) }
      for (k, c) in ["one", nil, nil, nil].enumerated() {
        receive(heard("First", c, Double(k) * 0.3))
        wait(0.3)
        precondition(track?.cover == "one", "\(k) \(track?.cover ?? "no cover")")
      }
      for (k, c) in ["two", "two", nil, nil].enumerated() {
        receive(heard("Second", c, Double(k) * 0.3))
        wait(0.3)
      }
      precondition(track?.name == "Second" && track?.cover == "two", track?.cover ?? "no cover")
      print("PASS curtain")
      return
    }
    let every = option("--every").flatMap(Double.init) ?? 1.5, long = (option("--until").flatMap(Double.init) ?? player?.duration ?? 12) - from, cols = 6, cw = 312, ch = 195
    var shots = [CGImage](), notes = [String]()
    let began = CACurrentMediaTime()
    while CACurrentMediaTime() - began < long - 0.2 {
      wait(every)
      // The file has no picture of its own. It gets one late, the way it comes from the net.
      if !idle, coverImage == nil, let art = option("--cover") { coverImage = NSImage(contentsOfFile: art) }
      precondition(idle || player?.volume == 0)
      if let im = grab(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0)?.takeRetainedValue() { shots.append(im) }
      notes.append(String(format: "%.1f %@ way %@ vibe %@ frames %d bpm %.0f", time, score.words.indices.contains(score.index(time)) ? score.words[score.index(time)].text : "-", direction.id, vibe?.name ?? "-", studio?.times.count ?? 0, bpm))
    }
    let rows = (shots.count + cols - 1) / cols
    print("seen", w.occlusionState.contains(.visible), "drawn", (studio?.last ?? 0) > began)
    let c = CGContext(data: nil, width: cols * (cw + 4), height: rows * (ch + 4), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    for (k, im) in shots.enumerated() {
      let r = CGRect(x: k % cols * (cw + 4), y: (rows - 1 - k / cols) * (ch + 4), width: cw, height: ch)
      if floating {
        for (i, g) in [0.96, 0.16].enumerated() {
          c.setFillColor(CGColor(gray: g, alpha: 1))
          c.fill(CGRect(x: r.minX + r.width / 2 * CGFloat(i), y: r.minY, width: r.width / 2, height: r.height))
        }
      }
      c.draw(im, in: r)
    }
    try save(c.makeImage()!, out.appendingPathComponent("live.jpg"))
    if idle, let last = shots.last { try save(last, out.appendingPathComponent("window.jpg")) }
    print(notes.joined(separator: "\n"))
    player?.stop()
    // --power 1...3 with --measure: what a frame costs in that mode, and how many there were.
    if measure, let stage = w.contentView as? Stage, !stage.gpu.isEmpty {
      let g = stage.gpu.sorted(), span = (stage.called.last ?? 0) - (stage.called.first ?? 0)
      print(String(format: "COST %@ %@ gpu p50 %.1f p90 %.1f p99 %.1f, %.0f frames a second, asked for %d, %.0f x %.0f", direction.id, Power(rawValue: light.power ?? 0)!.name + (light.power == 0 ? " steps down \(Engine.shared.strain)" : ""),
        g[g.count / 2], g[g.count * 9 / 10], g[g.count * 99 / 100], Double(stage.called.count) / max(0.1, span), stage.preferredFramesPerSecond, stage.drawableSize.width, stage.drawableSize.height))
    }
    // How even the frames came, the first two seconds left out.
    if measure, let stage = w.contentView as? Stage, let first = stage.called.first {
      let c = stage.called.filter { $0 > first + 2 }, gaps = zip(c.dropFirst(), c).map { ($0 - $1) * 1000 }.sorted()
      // Those between which a frame was left out on purpose, because the words stood nearly still, are not late.
      var meant = 0, late = 0, k = 0
      for (a, b) in zip(c, c.dropFirst()) where b - a > 0.025 {
        while k < stage.skipped.count, stage.skipped[k] < a { k += 1 }
        if k < stage.skipped.count, stage.skipped[k] < b, b - a < 0.042 { meant += 1 } else { late += 1 }
      }
      if gaps.count > 50 { print("frames", gaps.count, "left out on purpose", meant, "late", late, terminator: " ") }
      if gaps.count > 50 { print(String(format: "EVEN p50 %.1f p95 %.1f p99 %.1f worst %.1f ms, later than half a frame: %.1f%%", gaps[gaps.count / 2], gaps[gaps.count * 95 / 100], gaps[gaps.count * 99 / 100], gaps.last!, 100 * Double(gaps.filter { $0 > 25 }.count) / Double(gaps.count))) }
    }
    w.close()
  }
}
