import AppKit

// Behind a locked or sleeping screen nobody can see anything, so nothing is drawn there. macOS goes on calling such
// windows visible. The answer is asked for again and again instead of trusting a single message about unlocking,
// so that nothing can ever stay frozen.
enum Curtain {
  static let moved = Notification.Name("studio.lyra.vega.curtain")
  private(set) static var closed = false
  // Checks run behind a locked screen all the time and have to draw; --curtain lets them rest too.
  static var asked: () -> Bool = {
    guard !CommandLine.arguments.contains("--check") || CommandLine.arguments.contains("--curtain") else { return false }
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?["CGSSessionScreenIsLocked"] as? Bool == true || CGDisplayIsAsleep(CGMainDisplayID()) != 0
  }
  private static var since: Double?, last = -10.0
  static func start() {
    for name in ["com.apple.screenIsUnlocked", "com.apple.screenIsLocked"] {
      DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { _ in look(CACurrentMediaTime(), true) }
    }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
      look(CACurrentMediaTime(), true)
    }
  }
  // Several times a second from poll(). It closes two seconds after locking and opens at once.
  static func look(_ now: Double, _ hurry: Bool = false) {
    guard hurry || now - last > 0.3 else { return }
    last = now
    if asked() { since = since ?? now } else { since = nil }
    let shut = since.map { now - $0 > 2 } ?? false
    guard shut != closed else { return }
    closed = shut
    NotificationCenter.default.post(name: moved, object: nil)
  }
}
