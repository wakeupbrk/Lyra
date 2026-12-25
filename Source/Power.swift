import AppKit
import IOKit.ps

// How hard the Mac works for the picture. Auto follows the battery, the heat and Low Power Mode,
// and steps down when the graphics chip can't keep up, so an old Mac needs no setting at all.
enum Power: Int, CaseIterable {
  case auto, smooth, balanced, saver
  var name: String { ["Auto", "Smooth", "Balanced", "Saver"][rawValue] }
  var note: String {
    [
      "Cool and quiet. Follows your battery and heat.", "Up to 120 fps at full sharpness. Uses much more power.",
      "Up to 60 fps. Lighter on the battery.", "30 fps and a softer picture. For gaming and older Macs.",
    ][rawValue]
  }
}
struct Budget: Equatable {
  var fps: Int, idle: Int  // while music plays, and while it doesn't
  var shots: Int  // shutter samples per frame, which make the motion blur
  var field: Double  // widest light field in pixels
  var pixels: Double  // most pixels on screen; the display scales the rest
  var ask: Double  // seconds between questions to the player
  static let smooth = Budget(fps: 120, idle: 30, shots: 20, field: 4000, pixels: .infinity, ask: 0.3)
  static let balanced = Budget(fps: 60, idle: 24, shots: 10, field: 1100, pixels: 4_000_000, ask: 0.5)
  // Only Auto uses this one, on battery: as fast as Balanced with fewer pixels, before it gives up any motion.
  static let light = Budget(fps: 60, idle: 24, shots: 8, field: 860, pixels: 3_000_000, ask: 0.6)
  static let saver = Budget(fps: 30, idle: 12, shots: 6, field: 720, pixels: 2_600_000, ask: 0.8)
  static func of(_ p: Power) -> Budget { p == .saver ? saver : p == .balanced ? balanced : smooth }
}
final class Engine: ObservableObject {
  static let shared = Engine()
  @Published private(set) var battery = false
  @Published private(set) var low = false
  @Published private(set) var hot = false
  @Published private(set) var warm = false  // not hot yet, but on the way
  @Published private(set) var strain = 0  // steps taken down because frames were late
  private var heavy = 0, eased = 0.0, before = 0.0, gap = 0.0  // gap: seconds between two frames, evened out

  // What Auto stands for right now. It never picks Smooth: twice the frames on twice the pixels take the graphics
  // chip ten times the power, so that is for whoever asks for it.
  static func pick(battery: Bool, low: Bool, hot: Bool, weak: Bool, strain: Int, warm: Bool = false) -> Power {
    [.smooth, .balanced, .balanced, .saver][rung(battery: battery, low: low, hot: hot, weak: weak, strain: strain, warm: warm)]
  }
  static func rung(battery: Bool, low: Bool, hot: Bool, weak: Bool, strain: Int, warm: Bool = false) -> Int {
    min(3, (low || hot ? 3 : battery || weak || warm ? 2 : 1) + strain)
  }
  var budget: Budget {
    [.smooth, .balanced, .light, .saver][Self.rung(battery: battery, low: low, hot: hot, weak: !Stage.tiles, strain: strain, warm: warm)]
  }
  var auto: Power {
    Self.pick(battery: battery, low: low, hot: hot, weak: !Stage.tiles, strain: strain, warm: warm)
  }
  func start() {
    let c = NotificationCenter.default
    for n in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
      c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.read() }
    }
    let source = IOPSNotificationCreateRunLoopSource(
      { _ in DispatchQueue.main.async { Engine.shared.read() } }, nil)
    if let s = source?.takeRetainedValue() { CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes) }
    read()
  }
  private func read() {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    let kind = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
    let p = ProcessInfo.processInfo
    let now = (kind == kIOPMBatteryPowerKey, p.isLowPowerModeEnabled, p.thermalState.rawValue >= 2)
    if now.0 != battery { battery = now.0 }
    if now.1 != low { low = now.1 }
    if now.2 != hot { hot = now.2 }
    if (p.thermalState == .fair) != warm { warm = p.thermalState == .fair }
  }
  // Every frame of the lyrics reports what it cost. Half a second of trouble takes a step down;
  // after two quiet minutes Auto dares a step up again.
  func felt(_ gpu: Double, _ fps: Int, _ now: Double) {
    let room = 1 / Double(max(1, fps))
    gap += (min(0.1, max(0, now - before)) - gap) * 0.08
    before = now
    // A chip with time to spare slows its clock, so a long frame alone proves nothing: at 60 and below
    // the frames have to be late as well. Above that it isn't worth the heat.
    let late = gpu > room * 0.8 && (fps > 60 || gap > room * 1.07)
    heavy = late ? heavy + 1 : max(0, heavy - 1)
    if heavy > max(12, fps / 2), strain < 3 {
      strain += 1
      heavy = 0
      eased = now
    } else if strain > 0, now - eased > 120, gpu < room * 0.35 {
      strain -= 1
      eased = now
    }
  }
}
extension Model {
  var powerMode: Power {
    get { light.power.flatMap(Power.init) ?? (light.gaming ? .saver : .auto) }
    set {
      light.power = newValue.rawValue
      light.gaming = false
      persist()
    }
  }
  var budget: Budget {
    if testing, light.power != 0 { return light.power.flatMap(Power.init).map { .of($0) } ?? .smooth }
    return powerMode == .auto ? Engine.shared.budget : .of(powerMode)
  }
}
