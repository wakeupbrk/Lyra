import SwiftUI

// Signed updates from GitHub through Sparkle. Development builds leave the framework out.
#if canImport(Sparkle)
  import Sparkle

  final class Updates: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updates()
    static let ready = true
    private lazy var controller = SPUStandardUpdaterController(
      startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    // A menu bar app is rarely in front, so an update found in the background must step forward.
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverWillHandleShowingUpdate(
      _ handle: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) { if handle { NSApp.activate() } }
    func start() { controller.startUpdater() }
    @objc func check() {
      Shell.shared.closePanel()
      NSApp.activate()
      controller.checkForUpdates(nil)
    }
    // 0 only when asked, 1 look daily and ask, 2 install when Lyra quits
    var mode: Int {
      get {
        let u = controller.updater
        return !u.automaticallyChecksForUpdates ? 0 : u.automaticallyDownloadsUpdates ? 2 : 1
      }
      set {
        let u = controller.updater
        if newValue == 0 { u.automaticallyDownloadsUpdates = false }
        u.automaticallyChecksForUpdates = newValue != 0
        if newValue != 0 { u.automaticallyDownloadsUpdates = newValue == 2 }
      }
    }
  }
#else
  final class Updates: NSObject {
    static let shared = Updates()
    static let ready = false
    var mode = 1
    func start() {}
    @objc func check() {}
  }
#endif
let updateModes = ["Only when I ask", "Notify me", "Automatic"]
