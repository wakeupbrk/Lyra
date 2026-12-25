import AppKit
import Metal

// Vega sits in the menu bar all day, so it has to weigh next to nothing while nobody looks at it. Whatever a picture
// needs is made when it is drawn and let go a few seconds after the last one.
enum Rest {
  static let patience = 6.0
  private(set) static var asleep = false
  private static var looked = -10.0
  // Several times a second from poll(), and about once a second when nothing is on.
  static func look(_ now: Double) {
    guard now - looked > 1 else { return }
    looked = now
    let stages = Stage.all.allObjects
    for s in stages where s.offline == nil && now - s.drew > patience { s.strip() }
    guard Clipper.shared.progress == nil, !stages.contains(where: { now - $0.drew < patience }) else { return asleep = false }
    // Nothing has been drawn since Vega was opened: there is nothing to put away, and asking for it would make it.
    guard !asleep, Stage.ever else { return }
    asleep = true
    if !Shell.shared.watching { Stills.shared.rest() }
    Stage.type.rest()
    Parcels.shared.rest()
    Sleeve.shared.rest()
    // Each connection to a lyrics service holds on to a few hundred kilobytes.
    URLSession.shared.flush { DispatchQueue.main.async { malloc_zone_pressure_relief(nil, 0) } }
  }
}

// A wallpaper behind a large window is still "visible" to macOS if a strip of it shows beside the menu bar. Then it
// goes on, but slower. It never stops: some windows can be seen through, and nothing here can tell.
final class Covered {
  static let shared = Covered()
  private(set) var mostly = false
  private var looked = -10.0, busy = false
  // How much of a screen lies under ordinary windows, from 0 to 1.
  static func part(_ screen: CGRect, _ windows: [CGRect]) -> Double {
    let (nx, ny) = (32, 20)
    var n = 0
    for y in 0..<ny { for x in 0..<nx {
      let p = CGPoint(x: screen.minX + (Double(x) + 0.5) / Double(nx) * screen.width, y: screen.minY + (Double(y) + 0.5) / Double(ny) * screen.height)
      if windows.contains(where: { $0.contains(p) }) { n += 1 }
    } }
    return Double(n) / Double(nx * ny)
  }
  func look(_ now: Double, _ m: Model) {
    guard m.mode == 3, !m.testing, let w = m.window, let first = NSScreen.screens.first else { return mostly = false }
    guard now - looked > 1.5, !busy else { return }
    (looked, busy) = (now, true)
    // Windows are measured from the top of the first screen, frames from its bottom.
    let f = w.frame, screen = CGRect(x: f.minX, y: first.frame.maxY - f.maxY, width: f.width, height: f.height)
    DispatchQueue.global(qos: .utility).async {
      let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
      let there = all.compactMap { d -> CGRect? in
        guard d[kCGWindowLayer as String] as? Int == 0, d[kCGWindowAlpha as String] as? Double ?? 0 > 0.95,
          let b = d[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: b)
      }
      let part = Self.part(screen, there)
      DispatchQueue.main.async { (self.mostly, self.busy) = (part > 0.9, false) }
    }
  }
}
extension Stage {
  // Everything a picture is made of that can be made again. The view keeps its place and starts afresh.
  func strip() {
    guard !stripped else { return }
    stripped = true
    fields = [nil, nil]
    (halo, pool, mirror) = ([nil, nil, nil], nil, nil)
    forget()
    water.rest()
    lens.rest()
    shape.rest()
    bill.rest()
    releaseDrawables()
  }
  // While it plays: what this look has not used for a while.
  func sweep(_ now: Double) {
    guard now - swept > 2 else { return }
    swept = now
    if now - poured > 8 { pool = nil }
    lens.sweep(now)
    shape.sweep(now)
  }
}
