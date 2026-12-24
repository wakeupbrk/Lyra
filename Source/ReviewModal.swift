import AppKit
#if canImport(Sparkle)
  import Sparkle
#endif

extension Model {
  // --modal: a small wallpaper in the corner has to keep moving while a message from the updater is open.
  // Longer than a second and a half without a picture counts as stuck and turns the screen black.
  func checkModal() throws {
    func panel(_ x: Double, _ width: Double) -> OutputPanel {
      let p = OutputPanel(
        contentRect: NSRect(x: x, y: 8, width: width, height: 60), styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
      p.isReleasedWhenClosed = false
      p.level = .floating
      return p
    }
    let (wall, message) = (panel(8, 96), panel(112, 24))
    let stage = Stage(false)
    stage.frame = NSRect(x: 0, y: 0, width: 96, height: 60)
    wall.contentView = stage
    wall.orderFrontRegardless()
    var longest = 0.0, seen = 0, before = 0.0
    let watch = Timer(timeInterval: 0.005, repeats: true) { _ in
      longest = max(longest, CACurrentMediaTime() - stage.last)
      if stage.last != before { (before, seen) = (stage.last, seen + 1) }
    }
    RunLoop.main.add(watch, forMode: .common)
    var bad = [String]()
    func part(_ name: String, _ body: () -> Void) {
      (longest, seen) = (0, 0)
      body()
      print(name, "pictures", seen, String(format: "longest wait %.2f s", longest))
      if longest > 0.3 || seen < 20 { bad.append(name) }
    }
    func wait(_ seconds: Double) {
      let end = Date().addingTimeInterval(seconds)
      while let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
    }
    func open() {
      let stop = Timer(timeInterval: 2.5, repeats: false) { _ in NSApp.stopModal() }
      RunLoop.main.add(stop, forMode: .common)
      NSApp.runModal(for: message)
      message.orderOut(nil)
    }
    wait(1)
    part("nothing open") { wait(1.5) }
    part("message open") { DispatchQueue.main.async { Updates.aside(open) }; wait(2.8) }
    // The way it used to be, so this check would notice if it stopped measuring the right thing.
    (longest, seen) = (0, 0)
    DispatchQueue.main.async(execute: open)
    wait(2.8)
    print("message holding up the queue: pictures", seen, String(format: "longest wait %.2f s", longest))
    if longest < 1.5 { bad.append("the old way is no longer stuck, so the check proves nothing") }
    watch.invalidate()
    wall.contentView = nil
    wall.close()
    #if canImport(Sparkle)
      let wording = [SPUNoUpdateFoundReason.unknown, .onLatestVersion, .onNewerThanLatestVersion, .systemIsTooOld].map {
        Updates.newest(NSError(domain: "", code: 0, userInfo: [SPUNoUpdateFoundReasonKey: NSNumber(value: $0.rawValue)]))
      }
      let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
      if wording != [false, true, true, false] || upToDate != "Lyra \(number) is the newest version." { bad.append("up to date wording") }
    #endif
    print(bad.isEmpty ? "PASS modal" : "modal problems: " + bad.joined(separator: ", "))
    if !bad.isEmpty { throw CocoaError(.featureUnsupported) }
  }
}
