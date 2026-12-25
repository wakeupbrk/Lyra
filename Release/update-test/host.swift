import AppKit
import Sparkle
// Updates a copy of the app without asking, and prints what happens. host <app> <feed>
final class Driver: NSObject, SPUUserDriver {
  func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) { reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false)) }
  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { print("checking") }
  func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) { print("found", item.displayVersionString, item.versionString); reply(.install) }
  func showUpdateReleaseNotes(with d: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ e: Error) {}
  func showUpdateNotFoundWithError(_ e: Error, acknowledgement: @escaping () -> Void) { print("nothing newer:", e.localizedDescription); acknowledgement(); exit(3) }
  func showUpdaterError(_ e: Error, acknowledgement: @escaping () -> Void) { print("ERROR", e as NSError); acknowledgement(); exit(2) }
  func showDownloadInitiated(cancellation: @escaping () -> Void) { print("downloading") }
  func showDownloadDidReceiveExpectedContentLength(_ n: UInt64) { print("expects", n) }
  func showDownloadDidReceiveData(ofLength n: UInt64) {}
  func showDownloadDidStartExtractingUpdate() { print("unpacking") }
  func showExtractionReceivedProgress(_ p: Double) {}
  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { print("ready"); reply(.install) }
  func showInstallingUpdate(withApplicationTerminated t: Bool, retryTerminatingApplication r: @escaping () -> Void) { print("installing") }
  func showUpdateInstalledAndRelaunched(_ r: Bool, acknowledgement: @escaping () -> Void) { print("installed"); acknowledgement(); exit(0) }
  func showUpdateInFocus() {}
  func dismissUpdateInstallation() { print("done") }
}
final class Feed: NSObject, SPUUpdaterDelegate {
  func feedURLString(for u: SPUUpdater) -> String? { CommandLine.arguments[2] }
  func updaterShouldRelaunchApplication(_ u: SPUUpdater) -> Bool { false }
}
setvbuf(stdout, nil, _IOLBF, 0)
let d = Driver(), f = Feed(), b = Bundle(url: URL(fileURLWithPath: CommandLine.arguments[1]))!
let u = SPUUpdater(hostBundle: b, applicationBundle: b, userDriver: d, delegate: f)
do { try u.start() } catch { print("START", error); exit(1) }
u.checkForUpdates()
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("too slow"); exit(4) }
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
