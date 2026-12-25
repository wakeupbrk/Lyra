import Foundation

// Velocity: the graph behind every move, as in a motion editor. A word shoots in, hangs almost
// still while it is sung, creeps, and whips out. The two handles are the ones from the graph editor;
// `hang` is how far a held word goes on creeping before the next one pulls it away.
struct Curve: Codable, Equatable {
  var x1 = 0.8, y1 = 0.0, x2 = 0.06, y2 = 1.0, hang = 0.09
  var numbers: [Double] { [x1, y1, x2, y2, hang] }
  init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ hang: Double) {
    (self.x1, self.y1, self.x2, self.y2, self.hang) = (clamp(x1), clamp(y1, -0.4, 1), clamp(x2), clamp(y2, 0, 1.4), clamp(hang, 0, 0.2))
  }
  init?(_ n: [Double]?) {
    guard let n, n.count == 5, n.allSatisfy(\.isFinite) else { return nil }
    self.init(n[0], n[1], n[2], n[3], n[4])
  }
  // How far along the move is when x of its time has passed.
  func value(_ x: Double) -> Double {
    if x <= 0 { return 0 }
    if x >= 1 { return 1 }
    func at(_ s: Double, _ a: Double, _ b: Double) -> Double { s * (3 * (1 - s) * ((1 - s) * a + s * b) + s * s) }
    var lo = 0.0, hi = 1.0, s = x
    for _ in 0..<24 {
      let e = at(s, x1, x2) - x
      if abs(e) < 1e-7 { break }
      if e > 0 { hi = s } else { lo = s }
      let slope = 3 * (1 - s) * (1 - s) * x1 + 6 * (1 - s) * s * (x2 - x1) + 3 * s * s * (1 - x2)
      let next = slope > 1e-4 ? s - e / slope : -1
      s = next > lo && next < hi ? next : (lo + hi) / 2
    }
    return at(s, y1, y2)
  }
  // The same without going past either end, for moves that must not.
  var flat: Curve { Curve(x1, max(0, y1), x2, min(1, y2), hang) }
  // When the move first gets this far.
  func reaches(_ v: Double) -> Double {
    let n = 200
    return Double((0...n).first { value(Double($0) / Double(n)) >= v } ?? n) / Double(n)
  }
}
// A curve with what the timing needs to know about it.
struct Ramp {
  let curve: Curve, flat: Curve
  let anchor: Double  // the part of a move that is over when its word is sung
  let land: Double  // where it counts as arrived
  let stretch: Double  // steep curves get more time, or nobody would see their slow ends
  init(_ c: Curve) {
    curve = c
    flat = c.flat
    anchor = clamp(flat.reaches(0.85), 0.2, 0.9)
    land = clamp(flat.reaches(0.93), anchor, 0.96)
    stretch = clamp(pow(0.48 / max(0.05, flat.reaches(0.9) - flat.reaches(0.1)), 0.85), 0.9, 2.1)
  }
}
struct Velocity {
  let name: String, note: String, curve: Curve
  static let all = [
    Velocity(name: "Ramp", note: "Fast in, hangs, fast out", curve: Curve(0.80, 0, 0.06, 1, 0.13)),
    Velocity(name: "Shoot", note: "Starts fast, ends slow", curve: Curve(0.12, 0.62, 0.10, 1, 0.03)),
    Velocity(name: "Whip", note: "Starts slow, ends fast", curve: Curve(0.90, 0.04, 0.62, 0.92, 0.17)),
    Velocity(name: "Glide", note: "Eases in and out", curve: Curve(0.42, 0, 0.30, 1, 0.07)),
    Velocity(name: "Rubber", note: "Pulls back, then overshoots", curve: Curve(0.52, -0.22, 0.22, 1.28, 0.03)),
  ]
  static let own = "Custom"
  // What a song gets when nobody chose: its vibe has a hand of its own, and fast songs snap harder.
  static func auto(_ v: Vibe?, _ drive: Double) -> Curve {
    switch v {
    case .sad: Curve(0.36, 0, 0.10, 1, 0.13)
    case .calm: Curve(0.44, 0, 0.22, 1, 0.09)
    case .happy: Curve(0.56, -0.10, 0.18, 1.16, 0.05)
    case .hyped: Curve(0.88, 0, 0.04, 1, 0.12)
    case .dark: Curve(0.90, 0, 0.20, 1, 0.16)
    case nil: Curve(lerp(0.55, 0.86, drive), 0, lerp(0.14, 0.05, drive), 1, 0.12)
    }
  }
}
