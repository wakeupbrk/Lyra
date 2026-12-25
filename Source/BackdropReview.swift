import AppKit
import MetalKit
import SwiftUI

extension Model {
  // Checks only: pretend a cover gave exactly this palette, with no fade.
  func pretend(_ p: Palette) {
    let c = p.map { LCH(RGB($0)) }
    adopt(Cover(lead: c[2], support: c[3], card: LCH(0.94, 0.035, c[3].h), glow: c))
    tint.start = -10
  }
}
let testPalettes: [String: Palette] = [
  "twilight": twilight.tone().glow,
  "cool": [[0.010, 0.030, 0.060], [0.10, 0.34, 0.62], [0.08, 0.72, 0.86], [0.46, 0.80, 0.96]],
  "pale": [[0.18, 0.16, 0.14], [0.74, 0.69, 0.62], [0.80, 0.70, 0.58], [0.88, 0.85, 0.80]],
  "mono": [[0.02, 0.02, 0.02], [0.32, 0.32, 0.33], [0.52, 0.52, 0.53], [0.80, 0.80, 0.80]],
  "neon": [[0.03, 0.00, 0.06], [0.42, 0.06, 0.78], [1.00, 0.10, 0.62], [0.16, 0.95, 0.78]],
]
extension Model {
  // --backdrops [a,b]   every backdrop side by side, one row per --palettes entry
  //   --at 4,30,70 plays each at several moments instead, --bare leaves the words out
  // --turn              a new backdrop for every song, and the hand-over between two
  // --field             cost of the light pass on its own, centre and edge light, banding
  func checkBackdrops(_ stage: Stage, _ out: URL, _ args: [String]) throws {
    let picked = option("--backdrops").flatMap { list -> [Int]? in
      let a = list.split(separator: ",").compactMap { Int($0) }
      return a.isEmpty ? nil : a
    } ?? Array(scenes.indices)
    if args.contains("--backdrops") {
      // The mouse is over a stage, in a window that is never shown: only felt when asked for, and forgotten by Reset's nil.
      do {
        let at = NSEvent.mouseLocation, was = light.cursor
        let w = NSWindow(contentRect: NSRect(x: at.x - 200, y: at.y - 200, width: 400, height: 400), styleMask: [.borderless], backing: .buffered, defer: true)
        let s = Stage(false)
        w.isReleasedWhenClosed = false
        w.contentView = s
        precondition(Lighting().cursor == nil)
        light.cursor = nil
        precondition(s.hand == nil, "the backdrop follows the mouse without being asked")
        light.cursor = true
        precondition(s.hand.map { abs($0.x - 0.5) < 0.2 && abs($0.y - 0.5) < 0.2 } == true, "turned on, it doesn't: \(String(describing: s.hand))")
        light.cursor = false
        precondition(s.hand == nil)
        light.cursor = was
        w.contentView = nil
        print("cursor OK")
      }
      // The swell must be free of steps, the clock must not jump with the speed dial, and an
      // unknown index or settings saved by an older version must still load.
      let rise = (0..<16000).map { swell(demoScore, Double($0) / 1000) }
      precondition(zip(rise, rise.dropFirst()).allSatisfy { abs($0 - $1) < 0.012 } && rise.max()! <= 1)
      let before = Tide.phase(session + 100, 0.5), after = Tide.phase(session + 100, 1.5)
      precondition(abs(before - 50) < 1e-6 && abs(after - before) < 1e-6)
      precondition(abs(Tide.phase(session + 101, 1.5) - before - 1.5) < 1e-6)
      precondition(Lighting(backdrop: 99).scene == 0 && Lighting(backdrop: -1).scene == 0)
      // Numbers are for life: none twice, none of the retired ones back, and those open as the first.
      let retired = [0, 2, 4, 5, 8, 9, 11, 16]
      precondition(Set(scenes.map(\.id)).count == scenes.count && scenes.allSatisfy { !retired.contains($0.id) })
      precondition(retired.allSatisfy { Lighting(backdrop: $0).scene == 0 })
      for i in scenes.indices {
        var l = Lighting()
        l.scene = i
        precondition(l.scene == i && l.backdrop == scenes[i].id)
      }
      let old = #"{"speed":0.5,"vibrancy":1,"brightness":1,"blur":0.5,"opacity":1,"x":0,"y":0,"scale":1,"gaming":false,"favorites":[],"backdrop":3}"#
      let loaded = try JSONDecoder().decode(Lighting.self, from: Data(old.utf8))
      precondition(scenes[loaded.scene].name == "Prism" && loaded.hole == scenes[loaded.scene].hole)
      let inks = (option("--palettes") ?? option("--palette") ?? "twilight").split(separator: ",").map(String.init)
      let times = (option("--at") ?? "30").split(separator: ",").compactMap { Double($0) }
      let w = option("--width").flatMap(Int.init) ?? 480
      let h = w * 9 / 16
      let count = picked.count * inks.count * times.count
      let cols = option("--cols").flatMap(Int.init) ?? min(count, 4)
      let rows = (count + cols - 1) / cols
      stage.aim(w * 2, h * 2)
      let c = CGContext(
        data: nil, width: cols * w, height: rows * h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.interpolationQuality = .high
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
      var k = 0
      for s in picked {
        for ink in inks {
          if let p = testPalettes[ink], option("--cover") == nil { pretend(p) }
          for at in times {
            light.scene = s
            stage.scene = args.contains("--bare") ? s : nil
            reviewTime = option("--from").flatMap(Double.init) ?? 6.62
            reviewClock = session + at
            stage.draw(in: stage)
            let x = k % cols * w
            let y = c.height - (k / cols + 1) * h
            c.draw(stage.picture()!, in: CGRect(x: x + 1, y: y + 1, width: w - 2, height: h - 2))
            ("\(s) \(scenes[s].name)" as NSString).draw(
              at: NSPoint(x: x + 5, y: y + 3),
              withAttributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor(white: 0.8, alpha: 1), .backgroundColor: NSColor.black,
              ])
            k += 1
          }
        }
      }
      stage.scene = nil
      try save(c.makeImage()!, out.appendingPathComponent((option("--name") ?? "Backdrops") + ".jpg"))
      print("PASS backdrops", picked.count)
    }
    if args.contains("--turn") {
      // A song keeps its direction, neighbours differ, every one gets its turn, and ballads stay gentle.
      let s = Director()
      var last = [String]()
      for i in 0..<400 {
        let d = s.deal("Artist \(i) - Song \(i)", Double(i % 11) / 10)
        precondition(!last.suffix(3).contains(d.id))
        last.append(d.id)
        if i % 11 == 0 { precondition(d.heat.lowerBound < 0.4) }
        if i % 11 == 10 { precondition(d.heat.upperBound > 0.7) }
      }
      precondition(Set(last).count == directions.count)
      precondition(s.deal("Artist 7 - Song 7", 0.7).id == last[7])
      for d in directions {
        precondition(d.scenes.allSatisfy { id in scenes.contains { $0.id == id } } && d.faces.allSatisfy { cutOf($0) != nil })
        precondition(cutOf(d.pair.0) != nil && cutOf(d.pair.1) != nil && (d.verse + d.hook).allSatisfy { moves.contains($0) })
      }
      // The hand-over runs once from start to finish and a second change waits for the first.
      let v = Scenery()
      precondition(v.shown(3, 0).1 == nil && v.shown(3, 1).1 == nil)
      v.gentle = true
      precondition(v.shown(5, 2).0 == 5 && v.shown(5, 3).1!.0 == 3)
      precondition(v.shown(9, 4.3).0 == 5 && v.shown(9, 4.5).0 == 9 && v.shown(9, 4.6).1!.0 == 5)
      precondition(v.shown(9, 6).1 == nil)
      // In pixels: it starts as the old picture, ends as the new one, and never leaps between.
      stage.aim(480, 270)
      reviewTime = 6.62
      reviewClock = session + 30
      look.dust = 0
      func frame(_ a: Int, _ b: Int, _ part: Double?) -> [UInt8] {
        light.scene = b
        stage.melt = part.map { (a, $0) }
        stage.draw(in: stage)
        var out = [UInt8](repeating: 0, count: 480 * 270 * 4)
        stage.offline!.getBytes(&out, bytesPerRow: 1920, from: MTLRegionMake2D(0, 0, 480, 270), mipmapLevel: 0)
        return out
      }
      func gap(_ a: [UInt8], _ b: [UInt8]) -> Double {
        zip(a, b).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(a.count)
      }
      let pairs = [(0, 9), (10, 7), (7, 3), (6, 2), (8, 1), (5, 12)]
      var steepest = 0.0
      for (a, b) in pairs {
        let start = frame(0, a, nil)
        let end = frame(0, b, nil)
        var was = frame(a, b, 1e-4)
        precondition(gap(was, start) < 0.6 && gap(frame(a, b, 0.9999), end) < 0.6, "\(a) \(b) \(gap(was, start)) \(gap(frame(a, b, 0.9999), end)) again \(gap(frame(0, b, nil), end))")
        let whole = gap(start, end)
        for k in 1...143 {
          let next = frame(a, b, Double(k) / 144)
          steepest = max(steepest, gap(was, next) / max(1, whole))
          was = next
        }
      }
      print(String(format: "largest step in one frame %.1f%% of the change", steepest * 100))
      precondition(steepest < 0.05)
      look.dust = Look().dust
      stage.aim(640, 360)
      let c = CGContext(
        data: nil, width: 8 * 320, height: pairs.count * 180, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      for (row, (a, b)) in pairs.enumerated() {
        for k in 0..<8 {
          light.scene = b
          stage.melt = (a, max(1e-4, Double(k) / 7 * 0.9999))
          reviewTime = 6.62 + Double(k) * 0.3
          reviewClock = session + 30 + Double(k) * 0.34
          stage.draw(in: stage)
          c.draw(stage.picture()!, in: CGRect(x: k * 320, y: (pairs.count - 1 - row) * 180, width: 319, height: 179))
        }
      }
      try save(c.makeImage()!, out.appendingPathComponent("Turn.jpg"))
      stage.melt = nil
      print("PASS turn")
    }
    if args.contains("--field") {
      let w = 3456, h = 2234
      let kept = look.dust
      look.dust = 0
      for s in picked {
        light.scene = s
        stage.scene = s
        var cost = [Double](), whole = [Double]()
        stage.aim(w, h)
        for k in 0..<24 {
          reviewTime = 6.6
          reviewClock = session + 30 + Double(k) * 0.3
          stage.draw(in: stage)
          whole.append(stage.gpuTime * 1000)
          // The light pass again, alone in its own command buffer.
          let cmd = Stage.queue.makeCommandBuffer()!
          for _ in 0..<8 { stage.shine(cmd, s, stage.sent, 4000) }
          cmd.commit()
          cmd.waitUntilCompleted()
          cost.append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000 / 8)
        }
        // Brightness out of 255, averaged over the middle and the rim, over a stretch of time.
        stage.aim(480, 300)
        var middle = 0.0, peak = 0.0, rim = 0.0
        for k in 0..<12 {
          reviewClock = session + Double(k) * 17
          stage.draw(in: stage)
          var b = [UInt8](repeating: 0, count: 480 * 300 * 4)
          stage.offline!.getBytes(&b, bytesPerRow: 1920, from: MTLRegionMake2D(0, 0, 480, 300), mipmapLevel: 0)
          var sums = (0.0, 0.0, 0.0, 0.0)
          for y in 0..<300 {
            for x in 0..<480 {
              let i = (y * 480 + x) * 4
              let v = 0.0722 * Double(b[i]) + 0.7152 * Double(b[i + 1]) + 0.2126 * Double(b[i + 2])
              if abs(x - 240) < 130, abs(y - 150) < 75 {
                sums.0 += v
                sums.1 += 1
              } else if x < 60 || x >= 420 || y < 38 || y >= 262 {
                sums.2 += v
                sums.3 += 1
              }
            }
          }
          middle += sums.0 / sums.1 / 12
          peak = max(peak, sums.0 / sums.1)
          rim += sums.2 / sums.3 / 12
        }
        print(String(
          format: "%2d %-16@ field %4d px %.2f ms (median %.2f)  with grain pass %.2f  centre %5.1f max %5.1f  rim %5.1f",
          s, scenes[s].name as NSString, Int(scenes[s].across), cost.min()!, cost.sorted()[12], whole.min()!,
          middle, peak, rim))
      }
      look.dust = kept
      stage.scene = nil
    }
  }
}
