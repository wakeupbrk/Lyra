import Foundation
import simd

// How a line goes: each material in its own way. Crystal, chrome and pearl crack and fall in pieces,
// a balloon loses its air and shoots off, mercury runs into drops, jelly ducks and jumps. Print is cut
// into slices that slide apart, light and lava break up into embers, ink blooms away in the water.
// Everything the line has drawn is taken apart afterwards, so it works for every move and every script.
extension Choreographer {
  // The pieces of a letter are the cells around scattered points. Stage.metal scatters the same ones.
  static func seat(_ x: Int, _ y: Int, _ size: Double) -> SIMD2<Double> {
    var h = (UInt32(x + 512) &* 374_761_393 &+ UInt32(y + 512) &* 668_265_263) ^ 0x5bd1e995
    h = (h ^ (h >> 13)) &* 1_274_126_177
    h ^= h >> 16
    let r = SIMD2(Double(h & 0xFFFF), Double(h >> 16)) / 65535
    return (SIMD2(Double(x), Double(y)) + 0.5 + (r - 0.5) * 0.74) * size
  }
  // from: the first letter of the line that goes; v: how far along the change is; n: the line that comes
  static let slope = 0.32, slice = 0.155  // how much the cuts through printed letters lean, and how far apart they are, em
  func burst(_ from: Int, _ v: Double, _ n: Int, _ stuff: Int) {
    guard v > 0, from < out.count else { return }
    let whole = Array(out[from...])
    out.removeSubrange(from...)
    for (i, g) in whole.enumerated() {
      guard g.fx.w < 0.5, g.ink.w > 0 else {
        var d = g
        d.ink.w *= Float(1 - smooth(v / 0.3))
        out.append(d)
        continue
      }
      // Where a place in the letter is seen.
      func at(_ e: SIMD2<Double>) -> SIMD2<Double> {
        var q = (e + SIMD2(Double(g.move.x), Double(g.move.y)))
        q.x += Double(g.turn.w) * q.y
        q *= SIMD2(Double(g.word.z), Double(g.word.w))
        func spun(_ p: SIMD2<Double>, _ a: Double) -> SIMD2<Double> { SIMD2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y) }
        q = spun(q, Double(g.turn.z)) + SIMD2(Double(g.word.x), Double(g.word.y))
        return spun(q, Double(g.cam.w)) * Double(g.cam.z) + SIMD2(Double(g.cam.x), Double(g.cam.y))
      }
      let low = SIMD2(Double(g.rect.x), Double(g.rect.y)), high = SIMD2(Double(g.rect.z), Double(g.rect.w)), mid = at((low + high) / 2)
      // Shades and copies of a letter go where the letter goes.
      let own = solid ? i : Int(g.shard.w)
      func dice(_ k: Int) -> Double { chance(n * 57 + own * 13 + k) }
      var one = g
      switch stuff {
      case 8:
        // Let go of a balloon: a last swell, then it whizzes off in curls and gets smaller all the way.
        let a = max(0, (v - 0.05 - 0.16 * dice(1)) / 0.79)
        let swell = 1 + 0.10 * sin(min(1, a / 0.12) * .pi), size = swell * lerp(1, 0.22, smooth(a * 1.15))
        let way = atan2(mid.y + 0.25, mid.x / asp + 0.35 * (dice(2) - 0.5)), far = 2.5 * asp.squareRoot() * pow(a, 1.45)
        let curl = (0.30 * sin(a * (11 + 7 * dice(3)) + 6 * dice(4)) - 0.30 * sin(6 * dice(4))) * smooth(a / 0.35)
        one.fly = [Float(mid.x), Float(mid.y), Float(cos(way) * far - sin(way) * curl), Float(sin(way) * far + cos(way) * curl)]
        one.whirl = [Float((dice(5) < 0.5 ? -1 : 1) * (2 + 5 * dice(6)) * a * a + 0.5 * curl), Float(size), Float(size), 0]
        one.body.x *= Float(lerp(1, 0.45, smooth(a * 1.3)))
        out.append(one)
      case 10:
        // Ducks, then jumps out of the picture, one letter after the other.
        let a = clamp((v - 0.22 * dice(1)) / 0.78), down = sin(min(1, a / 0.34) * .pi), up = max(0, (a - 0.24) / 0.76)
        let tall = 1 - 0.42 * down + 0.45 * smooth(up * 3), foot = at(SIMD2((low.x + high.x) / 2, low.y + 0.12))
        one.fly = [Float(foot.x), Float(foot.y), Float((mid.x * 0.25 + 0.5 * (dice(2) - 0.5)) * up), Float(3.0 * pow(up, 1.25))]
        one.whirl = [Float(0.9 * (dice(3) - 0.5) * up), Float(1 / tall.squareRoot()), Float(tall), 0]
        out.append(one)
      case 0, 1:
        // Cut through: the slices jump apart, hang there for a moment, and are gone to both sides.
        let c = [low.y + Self.slope * low.x, low.y + Self.slope * high.x, high.y + Self.slope * low.x, high.y + Self.slope * high.x]
        let k0 = Int((c.min()! / Self.slice).rounded(.down)), k1 = Int((c.max()! / Self.slice).rounded(.down))
        let along = atan2(-Self.slope * Double(g.word.w), Double(g.word.z)) + Double(g.turn.z + g.cam.w)
        for k in k0...max(k0, k1) {
          let side = (k % 2 == 0) == (n % 2 == 0) ? 1.0 : -1.0, r = chance(n * 57 + (k + 40) * 7)
          let jump = 0.05 + 0.10 * r, late = 0.16 * chance(n * 57 + (k + 40) * 11)
          let b = clamp((v - 0.26 - late) / (0.74 - late))
          let far = (jump * (1 - exp(-v * 22)) + 0.10 * v) * min(1, 1.7 * Double(g.word.w * g.cam.z)) + 3.4 * asp * pow(b, 3)
          var p = g
          p.fly = [Float(mid.x), Float(mid.y), Float(cos(along) * far * side), Float(sin(along) * far * side)]
          p.whirl = [0, 1, 1, Float(-Self.slice)]
          p.shard = [Float(k), Float(Self.slope), Float(0.016 * smooth(v / 0.05)), 0]
          out.append(p)
        }
      case 5:
        // Ink in water: it swells, frays and is carried off.
        let a = clamp((v - 0.16 * dice(1)) / 0.84), sway = 6 * dice(2)
        one.life.y = max(one.life.y, Float(1.05 * smooth(a * 1.1)))
        one.fx.x += Float(0.030 * smooth(a * 2) * (1 - a))
        one.fx.y = max(one.fx.y, Float(0.075 * a))
        one.fly = [Float(mid.x), Float(mid.y), Float(0.16 * a * sin(a * 3 + sway) - 0.16 * a * sin(sway)), Float(0.30 * a * a)]
        one.whirl = [Float(0.5 * (dice(3) - 0.5) * a), Float(1 + 0.55 * a), Float(1 + 0.75 * a), 0]
        one.ink.w *= Float(1 - smooth((a - 0.45) / 0.5))
        out.append(one)
      case 4, 7:
        // Embers: it comes apart from one side to the other, and what is left floats up and goes out.
        let size = 0.20, x0 = Int((low.x / size - 0.4).rounded(.down)), x1 = Int((high.x / size + 0.4).rounded(.down))
        let y0 = Int((low.y / size - 0.4).rounded(.down)), y1 = Int((high.y / size + 0.4).rounded(.down)), way = n % 2 == 0 ? 1.0 : -1.0
        for y in y0...max(y0, y1) {
          for x in x0...max(x0, x1) {
            let k = (x + 40) * 97 + (y + 40), seat = Self.seat(x, y, size), here = at(seat)
            guard seat.x > low.x, seat.x < high.x, seat.y > low.y, seat.y < high.y else { continue }
            let late = 0.34 * clamp(0.5 + way * here.x / (2 * asp)) + 0.14 * dice(k + 1), b = clamp((v - late) / (1 - late))
            var p = g
            let wind = 0.16 * sin(b * 5 + here.y * 3 + 6 * dice(k + 2)) - 0.16 * sin(here.y * 3 + 6 * dice(k + 2))
            p.fly = [Float(here.x), Float(here.y), Float((wind + way * 0.55 * b * b + 0.5 * (dice(k + 3) - 0.5) * b) * (1 + dice(k + 4))), Float(b * b * (0.55 + 1.5 * dice(k + 5)))]
            let left = max(0.05, 1 - smooth(b * 1.15) * 0.92)
            p.whirl = [Float(3 * (dice(k + 6) - 0.5) * b), Float(left), Float(left), Float(size)]
            p.shard = [Float(x), Float(y), 0, Float(smooth(b / 0.22))]
            p.ink.w *= Float(1 - smooth((b - 0.55) / 0.4))
            out.append(p)
          }
        }
      default:
        // Broken pieces, sharp for crystal and round for mercury.
        let liquid = stuff == 9, size = liquid ? 0.21 : 0.30
        let crack = smooth(v / 0.10), a = clamp((v - (liquid ? 0.03 : 0.10)) / 0.90)
        let (x0, x1) = (Int(((low.x + 0.06) / size - 0.7).rounded(.down)), Int(((high.x - 0.06) / size + 0.7).rounded(.down)))
        let (y0, y1) = (Int(((low.y + 0.06) / size - 0.7).rounded(.down)), Int(((high.y - 0.06) / size + 0.7).rounded(.down)))
        for y in y0...max(y0, y1) {
          for x in x0...max(x0, x1) {
            let k = (x + 40) * 97 + (y + 40), seat = Self.seat(x, y, size), here = at(seat)
            guard seat.x > low.x - size, seat.x < high.x + size, seat.y > low.y - size, seat.y < high.y + size else { continue }
            var p = g
            // Away from the middle of the line, up a little at first, and then down for good.
            let late = liquid ? 0.22 * dice(k + 1) : 0.10 * dice(k + 1), b = max(0, a - late)
            let push = SIMD2(here.x * 0.55 + 1.1 * (dice(k + 2) - 0.5), here.y * 0.45 + (liquid ? 0.55 : 0.75) * dice(k + 3))
            let fall = (liquid ? 3.1 : 2.7) * b * b, near = liquid ? 1 : 1 + 1.3 * pow(dice(k + 4), 3) * b
            p.fly = [Float(here.x), Float(here.y), Float(push.x * b * (liquid ? 0.7 : 1.35)), Float(push.y * b * 1.5 - fall)]
            let flip = liquid ? 1 : max(0.30, abs(cos((solid ? 3 + 7 * dice(k + 5) : 2 + 4 * dice(k + 5)) * b)))
            // A falling drop is longer than wide.
            let long = liquid ? 1 + 0.30 * min(1, b * 2) : 1
            p.whirl = [Float(liquid ? 0 : (dice(k + 6) - 0.5) * (solid ? 9 : 5) * b), Float(near * flip / long), Float(near * long), Float(size)]
            p.shard = [Float(x), Float(y), Float(0.12 * (1 - crack)), Float(liquid ? smooth((a - 0.5 * late) / 0.30) : 0)]
            p.ink.w *= Float(1 - smooth((b - 0.70) / 0.25))
            out.append(p)
          }
        }
      }
    }
  }
}

private func chance(_ k: Int) -> Double { dice(k, 90) }
