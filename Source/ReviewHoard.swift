import AppKit
import MetalKit
import SwiftUI

extension Model {
  // --hoard songs|looks|scenes|visuals|cards|panel|studio [--cover file]: does something keep memory each time it happens?
  // Everything is done over and over without a window on the screen, and the process weighs itself in between.
  func checkHoard(_ part: String) throws {
    func weigh() -> (all: Double, kept: Double, graphics: Double) {
      var info = task_vm_info_data_t()
      var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
      _ = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
      }
      let mb = 1.0 / 1_048_576
      return (Double(info.phys_footprint) * mb, Double(info.ledger_purgeable_nonvolatile) * mb, Double(info.ledger_tag_graphics_footprint) * mb)
    }
    func wait(_ s: Double) { autoreleasepool { RunLoop.main.run(until: Date().addingTimeInterval(s)) } }
    let stage = Stage(false), m = self
    // --big: as many pixels as the screen of a 16 inch MacBook Pro has.
    if CommandLine.arguments.contains("--big") { stage.aim(3456, 2234) } else { stage.aim(1728, 1116) }
    let art = option("--cover").flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }?.base64EncodedString()
    let lines = "[00:00.20]Knocking on a door that isn't there\n[00:03.00]Say it slow say it loud\n[00:06.00]We were golden in the rain\n[00:09.00]Hold me down"
    func play(_ from: Double = 0) {
      score = Score(parse(lines))
      for k in 0..<24 {
        autoreleasepool {
          (reviewTime, reviewClock) = (from + Double(k) * 0.4, CACurrentMediaTime())
          stage.draw(in: stage)
        }
      }
      wait(0.05)
    }
    func offscreen<V: View>(_ v: V, _ size: CGSize) {
      autoreleasepool {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: v)
        w.orderBack(nil)
        wait(0.6)
        w.contentView = nil
        w.close()
      }
      wait(0.2)
    }
    var peaks = [(String, Double)]()
    // --hoard rest: a song in every look, then nobody looks. What is left, and does the picture come back the same?
    if part == "rest" {
      (light.level, light.online, light.power) = (2, false, 1)
      for d in directions { m.look.direction = d.id; play() }
      func still() -> [UInt8] {
        for k in 0..<3 { (reviewTime, reviewClock) = (1.2, session + 50 + Double(k)); autoreleasepool { stage.draw(in: stage) } }
        let t = stage.offline!
        var b = [UInt8](repeating: 0, count: t.width * t.height * 4)
        t.getBytes(&b, bytesPerRow: t.width * 4, from: MTLRegionMake2D(0, 0, t.width, t.height), mipmapLevel: 0)
        return b
      }
      let before = still(), busy = weigh()
      wait(Rest.patience + 0.5)
      stage.strip()  // the view of a check draws into its own picture, which look() leaves alone
      Rest.look(CACurrentMediaTime())
      precondition(Rest.asleep)
      wait(1)
      let idle = weigh()
      if CommandLine.arguments.contains("--loud") {
        for tool in [["/usr/bin/footprint", "\(getpid())"], ["/usr/bin/heap", "-s", "\(getpid())"]] {
          let p = Process()
          (p.executableURL, p.arguments) = (URL(fileURLWithPath: tool[0]), Array(tool.dropFirst()))
          try p.run()
          p.waitUntilExit()
        }
      }
      let after = still()
      let far = zip(before, after).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
      print(String(format: "rest: playing %.0f MB (graphics %.0f), asleep %.0f MB (graphics %.0f), awake again %.0f MB, largest difference in the picture %d of 255", busy.all, busy.graphics, idle.all, idle.graphics, weigh().all, far))
      precondition(idle.all < busy.all * 0.7)
      return
    }
    let steps: [(String, () -> Void)]
    switch part {
    case "songs":
      steps = (0..<14).map { i in ("song \(i)", {
        m.receive(Track(name: "Song \(i)", artist: "A", album: "B\(i)", source: "Test", time: 0, playing: true, cover: art.map { "data:" + $0 }))
        wait(0.3)
        play()
      }) }
    // Like a song that goes on: 60 frames a second for eight seconds. --fresh draws the old way, with new memory per frame.
    case "frames":
      Parcels.fresh = CommandLine.arguments.contains("--fresh")
      steps = ["Balloon", "Nightdrive", "Poster"].compactMap { n in directions.first { $0.id == n } }.map { d in (d.id, {
        m.look.direction = d.id
        m.score = Score(parse(lines))
        let from = CACurrentMediaTime()
        while case let t = CACurrentMediaTime() - from, t < 8 {
          autoreleasepool {
            (m.reviewTime, m.reviewClock) = (t, CACurrentMediaTime())
            let a = weigh().kept, made = Stage.type.made, epoch = Stage.type.epoch
            stage.draw(in: stage)
            let b = weigh().kept
            if abs(b - a) > 0.5, CommandLine.arguments.contains("--loud") {
              let n = stage.motion.out.count, screens = Int(stage.reach)
              print("   ", d.id, String(format: "%.2f s kept %.0f -> %.0f", t, a, b), "letters +\(Stage.type.made - made), \(n) pieces covering \(screens) screens, exposures \(stage.shotsNow)")
            }
          }
          wait(0.004)
        }
      }) }
    // Every look through the busiest moments: lines that change.
    case "worst": steps = directions.filter { d in option("--only").map { $0.contains(d.id) } ?? true }.map { d in (d.id, {
        var spent = 0.0
        m.look.direction = d.id
        m.score = Score(parse(lines))
        for k in 0..<150 {
          autoreleasepool {
            (m.reviewTime, m.reviewClock) = ((k < 75 ? 2.6 : 5.2) + Double(k % 75) / 60, CACurrentMediaTime())
            stage.draw(in: stage)
            spent += stage.gpuTime * 1000 / 150
          }
        }
        peaks.append((d.id, weigh().kept))
        print(String(format: "  %@ %.2f ms", d.id, spent))
        wait(0.02)
      }) }
    case "looks": steps = (directions + directions).map { d in (d.id, { m.look.direction = d.id; play() }) }
    case "scenes": steps = (scenes.indices.map { $0 } + scenes.indices).map { i in (scenes[i].name, { m.choose(i); play() }) }
    case "visuals": steps = (visuals + visuals).map { v in (v.name, { m.choose(visual: v.id); m.score = Score([]); for k in 0..<24 { autoreleasepool { (m.reviewTime, m.reviewClock) = (Double(k) * 0.1, CACurrentMediaTime()); stage.draw(in: stage) } }; wait(0.05) }) }
    case "cards": steps = (0..<4).map { r in ("round \(r)", {
        Stills.shared.age()
        for d in directions { Stills.shared.want(.look(d.id)) }
        for i in 0..<12 { Stills.shared.want(.stuff(i)) }
        for i in m.shownScenes { Stills.shared.want(.scene(i)) }
        for i in m.shownStyles { Stills.shared.want(.move(i)) }
        wait(5)
      }) }
    case "panel": steps = (0..<10).map { i in ("open and close \(i)", { offscreen(MenuPanel(tab: i % 2), CGSize(width: 382, height: 790)) }) }
    case "studio": steps = (0..<8).map { i in ("open and close \(i)", { offscreen(Studio(), CGSize(width: 1280, height: 810)) }) }
    default: fatalError("no part called \(part)")
    }
    (light.level, light.online, light.power) = (2, false, nil)
    play()
    var was = weigh()
    let first = was
    var lines2 = [String](), most = was
    for (name, act) in steps {
      autoreleasepool { act() }
      let now = weigh()
      most = (max(most.all, now.all), max(most.kept, now.kept), max(most.graphics, now.graphics))
      if abs(now.kept - was.kept) > 1 || abs(now.all - was.all) > 25 { lines2.append(String(format: "  %@: all %+.0f kept %+.0f graphics %+.0f", name, now.all - was.all, now.kept - was.kept, now.graphics - was.graphics)) }
      was = now
    }
    wait(3)
    let end = weigh()
    print(String(format: "%@, %d times: all %.0f -> %.0f MB, kept %.0f -> %.0f, graphics %.0f -> %.0f", part, steps.count, first.all, end.all, first.kept, end.kept, first.graphics, end.graphics))
    print(String(format: "  most: all %.0f, kept %.0f, graphics %.0f, buffers made %d", most.all, most.kept, most.graphics, Parcels.shared.made))
    if !peaks.isEmpty { print("  " + peaks.map { String(format: "%@ %.0f", $0.0, $0.1) }.joined(separator: ", ")) }
    print(lines2.prefix(14).joined(separator: "\n"))
  }
}
