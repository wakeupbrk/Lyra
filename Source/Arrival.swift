import Foundation
import ServiceManagement

// The first start on a Mac that already has Lyra: its fonts, its own lyrics and the few choices that
// are about the person and not about the look come along. Lyra's folder is only read.
enum Arrival {
  static func signUp() {
    if CommandLine.arguments.contains("--login-again") { try? SMAppService.mainApp.register() }
  }
  // An update keeps the file it replaces, so Lyra becomes Vega but is still called Lyra.app. It takes its own name and
  // starts again. Where that isn't allowed, or a Vega is there already, it runs under the old one just as well.
  static func rename(_ here: URL = Bundle.main.bundleURL, _ again: (URL) -> Bool = open) {
    let there = here.deletingLastPathComponent().appendingPathComponent("Vega.app"), files = FileManager.default
    guard here.lastPathComponent == "Lyra.app", !files.fileExists(atPath: there.path) else { return }
    do { try files.moveItem(at: here, to: there) } catch { return }
    if again(there) { exit(0) }
    try? files.moveItem(at: there, to: here)
  }
  private static func open(_ app: URL) -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    // macOS remembers what opens at login by its place, so Vega signs up again under the new one.
    let login = SMAppService.mainApp.status == .enabled ? ["--login-again"] : []
    p.arguments = ["-n", app.path, "--args"] + login + CommandLine.arguments.dropFirst()
    do { try p.run() } catch { return false }
    p.waitUntilExit()
    return p.terminationStatus == 0
  }
  static func settle(_ old: URL = URL.applicationSupportDirectory.appendingPathComponent("Lyra"), _ new: URL = root) {
    let files = FileManager.default
    guard files.fileExists(atPath: old.path) else { return }
    try? files.createDirectory(at: new, withIntermediateDirectories: true)
    for folder in ["Fonts", "Library"] {
      let from = old.appendingPathComponent(folder), to = new.appendingPathComponent(folder)
      let there = (try? files.contentsOfDirectory(atPath: to.path)) ?? []
      if there.isEmpty, files.fileExists(atPath: from.path) {
        try? files.removeItem(at: to)
        try? files.copyItem(at: from, to: to)
      }
    }
    let mine = new.appendingPathComponent("Studio.json")
    guard !files.fileExists(atPath: mine.path),
      let was = try? JSONDecoder().decode(Lighting.self, from: Data(contentsOf: old.appendingPathComponent("Studio.json")))
    else { return }
    var now = Lighting()
    (now.level, now.power, now.output, now.online) = (was.level, was.power, was.output, was.online)
    (now.youtube, now.wireless, now.fonts) = (was.youtube, was.wireless, was.fonts)
    (now.nudges, now.ears, now.favorites) = (was.nudges, was.ears, was.favorites)
    try? JSONEncoder().encode(now).write(to: mine, options: .atomic)
  }
}
