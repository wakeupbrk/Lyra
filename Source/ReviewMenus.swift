import AppKit
import SwiftUI

extension Model {
  // --menus   picks every row of every drop-down list, then opens two of them with a click for a moment
  func checkMenus(_ out: URL) {
    func every(_ name: String, _ items: () -> [[Item]], _ now: () -> Int) {
      let n = items().joined().count
      precondition(n > 1 && items().joined().filter(\.on).count == 1, name)
      for i in 0..<n {
        let d = DropMenu(items())
        let rows = d.menu.items.filter { !$0.isSeparatorItem }
        precondition(rows.count == n && rows.allSatisfy { $0.isEnabled && !$0.title.isEmpty }, name)
        d.menu.performActionForItem(at: d.menu.index(of: rows[i]))
        precondition(now() == i, "\(name): \(rows[i].title)")
      }
      print(name, n, "rows OK")
    }
    func on(_ g: [[Item]]) -> Int { Array(g.joined()).firstIndex(where: \.on) ?? -1 }
    for l in Level.allCases {
      light.level = l.rawValue
      every("Power", { self.powerItems }, { on(self.powerItems) })
      every("Style", { self.styleItems }, { on(self.styleItems) })
      every("Colors", { self.colorItems }, { on(self.colorItems) })
      every("Background", { self.sceneItems }, { on(self.sceneItems) })
      every("Font", { self.fontItems() }, { on(self.fontItems()) })
    }
    // Now the real thing: click, watch the list while the view around it refreshes, press ↓ and return.
    NSApp.setActivationPolicy(.accessory)
    light.level = 2
    powerMode = .auto
    let w = NSPanel(
      contentRect: NSRect(x: 40, y: 60, width: 356, height: 756),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.contentViewController = NSHostingController(rootView: MenuPanel(tab: 1))
    w.appearance = NSAppearance(named: .darkAqua)
    w.setFrameOrigin(NSPoint(x: 40, y: 60))
    w.setContentSize(NSHostingView(rootView: MenuPanel(tab: 1)).fittingSize)
    precondition(w.contentView!.bounds.width == 356, "the panel is wider than it should be")
    w.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let h = w.contentView!.bounds.height
    // --rival: only the picture of the panel with the note about Lyra, whose row moves everything the clicks below aim at
    if CommandLine.arguments.contains("--rival") {
      let v = w.contentView!, rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
      v.cacheDisplay(in: v.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("panel.png"))
      // --other id: the whole way with some other app that is open: notice it, close it, notice that it is gone
      if let other = option("--other") {
        let r = Rival.shared
        r.id = other
        r.watch()
        let before = r.open
        r.quit()
        RunLoop.main.run(until: Date().addingTimeInterval(4))
        print("other app noticed", before, "still there", r.open)
        precondition(before && !r.open)
        return
      }
      print("Lyra found:", Rival.shared.running.map { "\($0.processIdentifier) policy \($0.activationPolicy.rawValue) since \($0.launchDate.map { "\($0)" } ?? "?")" })
      return
    }
    let began = Date()
    var opened: NSMenu?, seen = Set<[String]>()
    let c = NotificationCenter.default
    let e = c.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { _ in
      print("closed", String(format: "%.1f", -began.timeIntervalSinceNow), NSApp.currentEvent.map { "\($0.type.rawValue)" } ?? "-")
    }
    let a = c.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) {
      opened = $0.object as? NSMenu
    }
    let t = Timer(timeInterval: 0.1, repeats: true) { t in
      Engine.shared.objectWillChange.send()
      guard let m = opened else { return }
      seen.insert(m.items.map(\.title))
      let age = -began.timeIntervalSinceNow
      func key(_ code: UInt16, _ s: String) {
        for k in [NSEvent.EventType.keyDown, .keyUp] {
          NSApp.postEvent(
            NSEvent.keyEvent(
              with: k, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
              windowNumber: 0, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false,
              keyCode: code)!, atStart: false)
        }
      }
      if age > 1.4, m.highlightedItem == nil || m.highlightedItem?.title == "Auto" { key(125, "\u{F701}") }
      else if age > 1.4 { print("on", m.highlightedItem!.title); key(36, "\r") }
      if age > 4 { m.cancelTracking() }
    }
    RunLoop.main.add(t, forMode: .common)
    // Down the page until a list opens: that is the Power row. The switches above it are left alone,
    // since a real one would wait for the mouse to come up.
    for row in stride(from: 432.0, to: h - 50, by: 11) where opened == nil {
      for k in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        w.sendEvent(
          NSEvent.mouseEvent(
            with: k, location: NSPoint(x: 318, y: h - row), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!)
      }
      RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    t.invalidate()
    c.removeObserver(a)
    c.removeObserver(e)
    print("opened", opened != nil, "contents while open", seen, "picked", powerMode.name)
    precondition(seen.count == 1 && powerMode == .smooth)
    print("PASS menus")
  }
}
