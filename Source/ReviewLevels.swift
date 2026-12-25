import AppKit
import SwiftUI

extension Model {
  // --levels   the menu panel and the Studio at Basic, Medium and Pro, drawn without a window
  func checkLevels(_ out: URL) throws {
    func shot<V: View>(_ view: V, _ size: NSSize? = nil, _ wait: Double = 0.25) -> NSBitmapImageRep {
      let v = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
      v.appearance = NSAppearance(named: .darkAqua)
      v.frame = NSRect(origin: .zero, size: size ?? v.fittingSize)
      v.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(wait))
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      rep.size = v.bounds.size
      v.cacheDisplay(in: v.bounds, to: rep)
      return rep
    }
    func sheet(_ shots: [NSBitmapImageRep], _ name: String) throws {
      let w = shots.reduce(0) { $0 + $1.pixelsWide + 24 }
      let h = shots.map(\.pixelsHigh).max()!
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.setFillColor(gray: 0.3, alpha: 1)
      c.fill(CGRect(x: 0, y: 0, width: w, height: h))
      var x = 0
      for r in shots {
        c.draw(r.cgImage!, in: CGRect(x: x, y: h - r.pixelsHigh, width: r.pixelsWide, height: r.pixelsHigh))
        x += r.pixelsWide + 24
      }
      try save(c.makeImage()!, out.appendingPathComponent(name))
    }
    // Settings from before levels existed open, and an unknown level is harmless.
    precondition(Lighting().level == nil)
    // A new installation gets Smart mix, Wild mix and a new backdrop every song. Older settings stay.
    precondition(Look().style == 0 && Look().font == directorsCut && Look().dust == 0 && Look().fluid == nil && Lighting().rotate == true && Lighting().follow == nil)
    var chosen = Lighting(backdrop: 14)
    chosen.rotate = nil
    let older = try JSONDecoder().decode(Lighting.self, from: JSONEncoder().encode(chosen))
    precondition(older.rotate == nil && older.backdrop == 14)
    light.level = 9
    precondition(level == .basic)

    // The page about this version comes once, and it fits the smallest MacBook screen.
    precondition(News.due(nil, "1.1") && News.due("1.0", "1.1") && !News.due("1.1", "1.1"))
    let page = shot(WhatsNew(news: News.current!))
    print("what's new", page.pixelsWide / 2, page.pixelsHigh / 2)
    precondition(page.pixelsHigh / 2 < 780)
    precondition(News.current!.groups.flatMap(\.items).allSatisfy { NSImage(systemSymbolName: $0.icon, accessibilityDescription: nil) != nil })
    try sheet([page], "News.png")

    var panels = [NSBitmapImageRep]()
    var heights = [Int]()
    for l in Level.allCases {
      light.level = l.rawValue
      var tall = Set<Int>()
      for (tab, where_) in [(0, 3), (0, 1), (1, 3)] {
        light.output = where_
        let s = shot(MenuPanel(tab: tab))
        tall.insert(s.pixelsHigh / 2)
        panels.append(s)
      }
      print(l.name, "menu height", tall.sorted())
      // Neither the page nor where lyrics show may resize the panel under the pointer.
      precondition(tall.count == 1 && tall.first! < 770)
      heights.append(tall.first!)
    }
    precondition(heights == heights.sorted())
    light.output = 3
    light.rotate = true
    panels.append(shot(MenuPanel()))
    precondition(panels.last!.pixelsHigh / 2 == heights.last!)
    light.rotate = nil
    try sheet(panels, "Menu.png")

    // Auto: every reason to slow down does, and nothing goes past the slowest.
    func auto(_ b: Bool, _ l: Bool, _ h: Bool, _ w: Bool, _ s: Int) -> Power {
      Engine.pick(battery: b, low: l, hot: h, weak: w, strain: s)
    }
    // Smooth is only for whoever picks it.
    precondition(auto(false, false, false, false, 0) == .balanced && Engine.rung(battery: false, low: false, hot: false, weak: false, strain: 0) == 1 && auto(true, false, false, false, 0) == .balanced)
    precondition(auto(false, true, false, false, 0) == .saver && auto(false, false, true, false, 0) == .saver)
    precondition(auto(false, false, false, true, 0) == .balanced && auto(true, true, true, true, 2) == .saver)
    let e = Engine()
    for k in 0..<90 { e.felt(0.012, 120, Double(k) / 60) }
    precondition(e.strain == 1)
    for k in 0..<60 * 130 { e.felt(0.001, 60, 2 + Double(k) / 60) }
    precondition(e.strain == 0)
    // At 60 a long frame counts only when frames are late too, and the lowest step comes last.
    for k in 0..<600 { e.felt(0.015, 60, 200 + Double(k) / 60) }
    precondition(e.strain == 0)
    for k in 0..<120 { e.felt(0.020, 60, 300 + Double(k) / 45) }
    precondition(e.strain >= 1 && Engine.rung(battery: false, low: false, hot: false, weak: false, strain: 1) == 2)
    precondition(Engine.rung(battery: false, low: false, hot: false, weak: false, strain: 0, warm: true) == 2)
    precondition(Engine.pick(battery: false, low: false, hot: false, weak: false, strain: 1) == .balanced)
    let desk = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    precondition(Covered.part(desk, []) == 0 && Covered.part(desk, [CGRect(x: 0, y: 40, width: 1600, height: 960)]) > 0.9)
    precondition(abs(Covered.part(desk, [CGRect(x: 0, y: 0, width: 800, height: 1000)]) - 0.5) < 0.01)
    light.power = nil
    light.gaming = true
    precondition(powerMode == .saver)
    light.gaming = false
    precondition(powerMode == .auto)

    // Choices made in Pro stay on offer below it.
    let folds = scenes.firstIndex { !$0.basic }!
    (look.style, look.theme, light.scene, look.font) = (22, "Candy", folds, "Courier")
    light.level = 0
    precondition(shownStyles.contains(22) && shownScenes.contains(folds))
    precondition(shownThemes.contains { $0.name == "Candy" })
    let before = tone
    for l in Level.allCases {
      level = l
      precondition(tone == before && look.style == 22 && light.scene == folds && look.font == "Courier")
    }
    // Turning the option on keeps the picture; picking a backdrop by hand turns it off again.
    light.rotate = true
    precondition(rotating && light.scene == folds)
    choose(3)
    precondition(!rotating && light.scene == 3)
    (look, light) = (Look(), Lighting(rotate: nil))

    // The page for songs without words: Basic, off, everything, and allowed but hearing nothing.
    var quiet = [NSBitmapImageRep]()
    for (l, v, hear, dead) in [(0, nil, false, false), (0, 0, false, false), (1, 5, true, false), (2, nil, true, true)] as [(Int, Int?, Bool, Bool)] {
      (light.level, light.visual, light.hear, deaf) = (l, v, hear, dead)
      quiet.append(shot(VisualDials().padding(18).frame(width: 286).background(Skin.panel)))
    }
    (light.level, light.visual, light.hear, deaf) = (0, nil, nil, false)
    try sheet(quiet, "Visualizers.png")
    var dials = [NSBitmapImageRep]()
    for (l, on) in [(1, nil), (2, true)] as [(Int, Bool?)] {
      (light.level, light.cursor) = (l, on)
      dials.append(shot(BackdropDials().padding(18).frame(width: 286).background(Skin.panel)))
    }
    light.cursor = nil
    try sheet(dials, "Dials.png")

    var rooms = [NSBitmapImageRep]()
    for l in Level.allCases {
      light.level = l.rawValue
      rooms.append(shot(Studio(watching: false), NSSize(width: 1280, height: 810), 1.0))
    }
    rooms.append(shot(Studio(watching: false), NSSize(width: 1040, height: 706), 0.4))
    (light.rotate, light.level) = (true, 0)
    rooms.append(shot(Studio(watching: false), NSSize(width: 1280, height: 810), 0.4))
    // The Music and Look pages with a song playing, which is when the timing dial shows.
    track = Track(name: "夜の街", artist: "Test", album: "", source: "Test", time: 0, playing: true)
    lines = parse("[00:01.00]夜の街を歩いてゆく\n[00:05.00]君の声が聞こえるまで")
    precondition(nudge == 0 && wait == 0)
    nudge = 0.35
    precondition(wait == 0.35 && light.nudges?.count == 1)
    let saved = try JSONDecoder().decode(Lighting.self, from: JSONEncoder().encode(light))
    precondition(saved.nudges == light.nudges && saved.follow == nil)
    (light.rotate, light.level) = (nil, 2)
    FontPack.shared.asking = true
    try sheet([shot(Studio(side: .adjust, watching: false), NSSize(width: 1280, height: 810), 0.4)], "Offer.jpg")
    FontPack.shared.asking = false
    if Listener.able {
      syncAsking = true
      try sheet([shot(Studio(side: .settings, watching: false), NSSize(width: 1280, height: 810), 0.4)], "Sync.jpg")
      answerSync(false)
      precondition(!syncAsking && !listens && light.offered == true)
      answerSync(true)
      precondition(listens && learned == nil)
    }
    let pages = Aisle.allCases.map { a in shot(Studio(aisle: a, side: .adjust, watching: false), NSSize(width: 1280, height: 810), 0.4) } + [shot(Studio(side: .settings, watching: false), NSSize(width: 1280, height: 810), 0.4)]
    try sheet(pages, "Pages.jpg")
    nudge = 0
    precondition(light.nudges == nil)
    for (r, n) in zip(rooms, ["basic", "medium", "pro", "small", "rotate"]) {
      try save(r.cgImage!, out.appendingPathComponent("Studio-\(n).jpg"))
    }
    print("PASS levels")
  }
}
