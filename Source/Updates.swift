import SwiftUI

// Signed updates from GitHub through Sparkle. Development builds leave the framework out.
#if canImport(Sparkle)
  import Sparkle

  // Inside a class of Apple's, the plain word version means something else.
  let upToDate: String = "Lyra \(version) is the newest version."
  final class Updates: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updates()
    static let ready = true
    // Sparkle opens its messages from a job on the main queue. Until they are closed nothing else on
    // that queue gets a turn: no pictures, so the wallpaper went black, and no news from the player.
    // The run loop opens them just as well without holding anything up.
    static func aside(_ show: @escaping () -> Void) {
      RunLoop.main.perform(inModes: [.common], block: show)
    }
    private final class Driver: SPUStandardUserDriver {
      override func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        Updates.aside {
          guard Updates.newest(error as NSError) else {
            return super.showUpdateNotFoundWithError(error, acknowledgement: acknowledgement)
          }
          // Sparkle's own words name the newest version it knows of. Right after a release that can
          // be an older one than the one running, which reads like a mistake.
          self.dismissUpdateInstallation()  // the window that says it is checking
          let a = NSAlert()
          (a.messageText, a.informativeText) = ("You're up to date", upToDate)
          a.runModal()
          acknowledgement()
        }
      }
      override func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        Updates.aside { super.showUpdaterError(error, acknowledgement: acknowledgement) }
      }
      override func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        Updates.aside { super.showUpdateInstalledAndRelaunched(relaunched, acknowledgement: acknowledgement) }
      }
    }
    static func newest(_ e: NSError) -> Bool {
      let why = (e.userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber)?.int32Value
      return why == SPUNoUpdateFoundReason.onLatestVersion.rawValue || why == SPUNoUpdateFoundReason.onNewerThanLatestVersion.rawValue
    }
    private lazy var updater = SPUUpdater(
      hostBundle: .main, applicationBundle: .main, userDriver: Driver(hostBundle: .main, delegate: self), delegate: nil)
    // A menu bar app is rarely in front, so an update found in the background must step forward.
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverWillHandleShowingUpdate(
      _ handle: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) { if handle { NSApp.activate() } }
    func start() {
      do { try updater.start() } catch { NSLog("Updates are off: %@", error.localizedDescription) }
    }
    @objc func check() {
      Shell.shared.closePanel()
      NSApp.activate()
      updater.checkForUpdates()
    }
    // 0 only when asked, 1 look daily and ask, 2 install when Lyra quits
    var mode: Int {
      get {
        let u = updater
        return !u.automaticallyChecksForUpdates ? 0 : u.automaticallyDownloadsUpdates ? 2 : 1
      }
      set {
        let u = updater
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
    static func aside(_ show: @escaping () -> Void) { show() }
  }
#endif
let updateModes = ["Only when I ask", "Notify me", "Automatic"]
