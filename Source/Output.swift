import AppKit

class OutputPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
  override var canBecomeMain: Bool { false }
  override var canBecomeKey: Bool { false }
}
final class CinemaPanel: OutputPanel {
  override var canBecomeKey: Bool { true }
  // The pointer goes away once it has been still for a moment, and comes back when it is moved.
  static let patience = 1.5
  private var pointer: Timer?, spot = NSPoint.zero, since = 0.0
  func watchPointer() {
    (spot, since) = (NSEvent.mouseLocation, ProcessInfo.processInfo.systemUptime)
    let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] t in
      guard let self else { return t.invalidate() }
      if self.resting(NSEvent.mouseLocation, ProcessInfo.processInfo.systemUptime) { NSCursor.setHiddenUntilMouseMoves(true) }
    }
    RunLoop.main.add(timer, forMode: .common)
    pointer = timer
  }
  // Another screen may still be in use, so only a pointer that rests on this one is hidden.
  func resting(_ at: NSPoint, _ time: Double) -> Bool {
    if at != spot { (spot, since) = (at, time) }
    return time - since >= Self.patience && NSMouseInRect(at, frame, false)
  }
  func freePointer() {
    guard pointer != nil else { return }
    pointer?.invalidate()
    pointer = nil
    NSCursor.setHiddenUntilMouseMoves(false)
  }
  override func close() {
    freePointer()
    super.close()
  }
  override func cancelOperation(_ sender: Any?) { Model.shared.show(0) }
  // Any press anywhere leaves Cinema, whatever is under the pointer or whichever app is active.
  override func sendEvent(_ event: NSEvent) {
    switch event.type {
    case .leftMouseDown, .rightMouseDown, .otherMouseDown: leave()
    case .keyDown where event.keyCode == 53: leave()
    default: super.sendEvent(event)
    }
  }
  private func leave() {
    Model.shared.show(0)
    // Never outlive the click, even if the model has already moved on.
    if Model.shared.window !== self, !ignoresMouseEvents { close() }
  }
  func hint() {
    guard let view = contentView else { return }
    let text = NSTextField(labelWithString: "Click anywhere or press Esc to exit")
    text.font = .systemFont(ofSize: 14, weight: .medium)
    text.textColor = NSColor(white: 1, alpha: 0.75)
    text.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(text)
    NSLayoutConstraint.activate([
      text.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      text.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -36),
    ])
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
      NSAnimationContext.runAnimationGroup(
        { c in
          c.duration = 0.6
          text.animator().alphaValue = 0
        }, completionHandler: { text.removeFromSuperview() })
    }
  }
}
extension Model {
  func dismiss() {
    if let saved = presentation {
      NSApp.presentationOptions = saved
      presentation = nil
    }
    EscapeKey.shared.watchEscape(false)
    // Only the current window is meant to exist.
    for stray in NSApp.windows where stray is OutputPanel && stray !== window { stray.close() }
    guard let w = window else { return }
    window = nil
    (w as? CinemaPanel)?.freePointer()
    (w.contentView as? Stage)?.isPaused = true
    if w is CinemaPanel && mode == 0 {
      w.ignoresMouseEvents = true
      NSAnimationContext.runAnimationGroup(
        { c in
          c.duration = 0.15
          w.animator().alphaValue = 0
        },
        completionHandler: {
          w.orderOut(nil)
          w.contentView = nil
          w.close()
        })
    } else {
      w.orderOut(nil)
      w.contentView = nil
      w.close()
    }
  }
  func power() { show(mode == 0 ? light.output ?? 3 : 0) }
  func toggleOutput(_ n: Int) { ask(mode == n ? 0 : n) }
  // Someone who clicks Full screen wants to see it now, whether or not a song is playing.
  func ask(_ n: Int) {
    insisted = n == 2
    show(n)
  }
  func show(_ n: Int) {
    hurry()
    // Hiding the menu bar announces a screen change while this is still running. Answering that
    // with another show() used to leave a second Cinema window behind that nothing could close.
    if testing || presenting { return }
    presenting = true
    defer { presenting = false }
    if n != 2 { insisted = false }
    if n == 0 {
      mode = 0
    } else if !EscapeKey.shared.arm() {
      mode = 0
      dismiss()
      status = "Another app is using ⌃⌥⌘V. Free it to show lyrics."
      return
    } else if light.output != n {
      light.output = n
    }

    dismiss()
    if mode != n { mode = n }
    guard n > 0, !NSScreen.screens.isEmpty, n == 3 || insisted || preview || track?.playing == true else {
      return
    }
    let s = NSScreen.screens[min(screen, NSScreen.screens.count - 1)]
    let rect = s.frame
    let w =
      n == 2
      ? CinemaPanel(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
      : OutputPanel(
        contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
    window = w
    w.isReleasedWhenClosed = false
    w.hidesOnDeactivate = false
    w.animationBehavior = .none
    w.isOpaque = n != 1
    w.backgroundColor = n == 1 ? .clear : .black
    w.hasShadow = false
    w.ignoresMouseEvents = n != 2
    w.isMovable = false
    w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
    switch n {
    case 3: w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    case 2:
      NSApp.activate()
      presentation = NSApp.presentationOptions
      NSApp.presentationOptions = [.hideDock, .hideMenuBar]
      w.level = .mainMenu
      w.alphaValue = 0
    default: w.level = .floating
    }
    let stage = Stage(n == 1)
    stage.frame = NSRect(origin: .zero, size: s.frame.size)
    stage.autoresizingMask = [.width, .height]
    stage.layer?.isOpaque = n != 1
    w.contentView = stage
    w.setFrame(s.frame, display: true)
    if n == 2 {
      EscapeKey.shared.watchEscape(true)
      (w as? CinemaPanel)?.hint()
      (w as? CinemaPanel)?.watchPointer()
      w.makeKeyAndOrderFront(nil)
      NSAnimationContext.runAnimationGroup { c in
        c.duration = 0.26
        w.animator().alphaValue = 1
      }
    } else {
      w.orderFrontRegardless()
    }
    stage.visibility()
  }
}
