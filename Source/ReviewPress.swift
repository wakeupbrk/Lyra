import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension Model {
  // --press   pictures for the public page. Only the built-in verse, never a real song or cover.
  func press(_ stage: Stage, _ out: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func bitmap(_ w: Int, _ h: Int) -> CGContext {
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.interpolationQuality = .high
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
      return c
    }
    // The moment the last word of a phrase has landed (--after seconds).
    func landed(_ phrase: Int) -> Double {
      let w = demoScore.words[demoScore.phrases[phrase].upperBound - 1]
      return w.start + (option("--after").flatMap(Double.init) ?? 0.2)
    }
    func frame(_ w: Int, _ h: Int, _ t: Double, _ clock: Double = 30) -> CGImage {
      if stage.offline?.width != w || stage.offline?.height != h { stage.aim(w, h) }
      reviewTime = t
      reviewClock = session + clock
      stage.draw(in: stage)
      return stage.picture()!
    }
    func set(_ palette: String, _ scene: Int, _ style: Int, _ font: String = "") {
      pretend(testPalettes[palette]!)
      light.scene = scene
      (look.style, look.font) = (style, font)
    }
    func label(_ s: String, _ x: Int, _ y: Int) {
      (s as NSString).draw(
        at: NSPoint(x: x, y: y),
        withAttributes: [.font: NSFont.systemFont(ofSize: 21, weight: .semibold), .foregroundColor: NSColor.white])
    }
    let part = option("--press") ?? "all"
    if part == "reel" {
      set("twilight", 1, 0, wildMix)
      look.dust = 0
      let fps = 14.0, n = Int(7.8 * fps)
      let gif = CGImageDestinationCreateWithURL(
        out.appendingPathComponent("reel.gif") as CFURL, UTType.gif.identifier as CFString, n, nil)!
      CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
      for k in 0..<n {
        try autoreleasepool {
          let im = frame(1440, 810, Double(k) / fps, 30 + Double(k) / fps)
          let c = bitmap(720, 405)
          c.draw(im, in: CGRect(x: 0, y: 0, width: 720, height: 405))
          CGImageDestinationAddImage(
            gif, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 0.07]] as CFDictionary)
          if k == 50 { try save(im, out.appendingPathComponent("hero.jpg")) }
        }
      }
      precondition(CGImageDestinationFinalize(gif))
    }
    if part == "styles" {
      let w = 480, h = 270, cols = 4, all = Array(moves.dropFirst())
      let inks = ["twilight", "cool", "neon", "pale"]
      let c = bitmap(cols * w, all.count / cols * h)
      for (k, s) in all.enumerated() {
        set(inks[(k + k / cols) % 4], 0, s)
        let im = frame(w * 2, h * 2, landed([0, 3, 1, 5][k % 4]))
        let x = k % cols * w, y = c.height - (k / cols + 1) * h
        c.draw(im, in: CGRect(x: x, y: y, width: w, height: h))
        label(styles[s], x + 14, y + 10)
      }
      try save(c.makeImage()!, out.appendingPathComponent("styles.jpg"))
    }
    if part == "backgrounds" {
      let w = 640, h = 360, cols = 3
      let inks = ["twilight", "cool", "neon"]
      let c = bitmap(cols * w, (scenes.count + 2) / cols * h)
      for s in scenes.indices {
        set(inks[(s + s / cols) % 3], s, 3, "Unbounded")
        let im = frame(w * 2, h * 2, 6.62)
        let x = s % cols * w, y = c.height - (s / cols + 1) * h
        c.draw(im, in: CGRect(x: x, y: y, width: w, height: h))
        label(scenes[s].name, x + 16, y + 12)
      }
      try save(c.makeImage()!, out.appendingPathComponent("backgrounds.jpg"))
    }
    if part == "windows" {
      func shot<V: View>(_ view: V, _ size: NSSize?, _ name: String, _ radius: CGFloat, _ t: Double) throws {
        let v = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
        v.appearance = NSAppearance(named: .darkAqua)
        v.frame = NSRect(origin: .zero, size: size ?? v.fittingSize)
        v.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2),
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = v.bounds.size
        v.cacheDisplay(in: v.bounds, to: rep)
        // Live Metal views don't draw into a bitmap, so the same frame is put in their place.
        func find(_ v: NSView) -> NSView? { v is Stage ? v : v.subviews.lazy.compactMap(find).first }
        let c = bitmap(rep.pixelsWide, rep.pixelsHigh)
        let whole = CGRect(x: 0, y: 0, width: c.width, height: c.height)
        c.addPath(CGPath(roundedRect: whole, cornerWidth: radius, cornerHeight: radius, transform: nil))
        c.clip()
        c.draw(rep.cgImage!, in: whole)
        let s = find(v)!
        var r = s.convert(s.bounds, to: v)
        if v.isFlipped { r.origin.y = v.bounds.height - r.maxY }
        let hole = CGRect(x: r.minX * 2, y: r.minY * 2, width: r.width * 2, height: r.height * 2).insetBy(dx: 2, dy: 2)
        let round: CGFloat = r.width > 500 ? 38 : 26
        c.addPath(CGPath(roundedRect: hole, cornerWidth: round, cornerHeight: round, transform: nil))
        c.clip()
        c.draw(frame(Int(hole.width), Int(hole.height), t), in: hole)
        try save(c.makeImage()!, out.appendingPathComponent(name))
      }
      (look, light) = (Look(), Lighting(rotate: nil))
      light.output = 3
      light.level = 2
      set("twilight", 8, 0, wildMix)
      Swatches.shared.refresh()
      Shelf.shared.refresh()
      try shot(Studio(), NSSize(width: 1280, height: 810), "studio.png", 24, landed(3))
      light.level = 1
      try shot(MenuPanel(), nil, "panel.png", 28, landed(1))
      try shot(MenuPanel(tab: 1), nil, "preferences.png", 28, landed(3))
    }
    print("PASS press", part)
  }
}
