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
    w.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let h = w.contentView!.bounds.height
    let began = Date()
    var opened: NSMenu?, seen = Set<[String]>()
    let c = NotificationCenter.default
    let e = c.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { _ in
      print("closed", String(format: "%.1f", -began.timeIntervalSinceNow), NSApp.currentEvent.map { "\($0.type.rawValue)" } ?? "-")
    }
    let a = c.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) {
      opened = $0.object as? NSMenu
    }
    let row = Double(option("--row") ?? "") ?? 538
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
    for k in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      w.sendEvent(
        NSEvent.mouseEvent(
          with: k, location: NSPoint(x: 300, y: h - row), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
          eventNumber: 0, clickCount: 1, pressure: 1)!)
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
