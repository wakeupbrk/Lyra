import AppKit
import MetalKit

// --vega "style/finish/backdrop id/font/theme,…" draws one row per entry, --at seconds,… one column each.
// Every part may be left out. --words "[00:00.00]…" uses other words, --width the size of a cell,
// --cost prints what a frame costs at full size, --film N writes numbered frames at 60 a second.
extension Model {
  func checkVega(_ out: URL) throws {
    look = Look()
    look.keys = [Key(), Key(time: 1)]
    look.size = option("--size").flatMap { Double($0) } ?? 1
    light = Lighting(rotate: nil)
    // Lines with | between them, or the path of a song.
    let words = option("--words").map { $0.hasSuffix(".lrc") ? (try? String(contentsOfFile: $0, encoding: .utf8)) ?? "" : $0.replacingOccurrences(of: "|", with: "\n") }
    // The star of the icon is not a word, so the parser would throw it out.
    let star = [0.0, 12].map { Line(t: $0, words: ["✦"], times: [$0]) }
    let shownScore = words.map { Score($0 == "✦" ? star : parse($0)) } ?? demoScore
    if let rows = words.map({ $0 == "✦" ? star : parse($0) }) { lines = rows; track = Track(name: "Song", artist: "Someone", album: "", source: "File", time: 0, playing: true); curtain = 0 }
    let rows = (option("--vega") ?? "0").split(separator: ",").map { $0.split(separator: "/", omittingEmptySubsequences: false).map(String.init) }
    // --cover picture.jpg shows the opening of a song: its title beside its cover
    if let file = option("--cover"), let im = NSImage(contentsOfFile: file) {
      coverImage = im
      track = Track(name: option("--song") ?? "Midnight Drive", artist: "Someone", album: "", source: "File", time: 0, playing: true)
      titleScore = Self.title(Track(name: option("--song") ?? "Midnight Drive", artist: "Someone Else", album: "", source: "Spotify", time: 0, playing: true))
      lines = parse("[00:07.00]Turn the city down low")
      curtain = 6.7
    }
    let times = (option("--at") ?? "0.6,1.2,2.4,3.2").split(separator: ",").compactMap { Double($0) }
    let w = option("--width").flatMap { Int($0) } ?? 560, h = option("--tall").flatMap { Int($0) } ?? w * 10 / 16
    let stage = Stage(false)
    stage.aim(w, h)
    let afloat = CommandLine.arguments.contains("--afloat")  // as floating lyrics, over a light and a dark desktop
    stage.overlay = afloat
    stage.motion.forced = option("--cut").flatMap { Int($0) }
    func set(_ r: [String]) {
      func part(_ i: Int) -> String? { r.indices.contains(i) && !r[i].isEmpty ? r[i] : nil }
      let named = part(0).flatMap { Vega.direction($0) }
      look.direction = named?.id
      look.style = part(0).flatMap { Int($0) } ?? 0
      look.finish = part(1).flatMap { Int($0) }
      light.backdrop = part(2).flatMap { Int($0) } ?? named?.scenes[0] ?? 1
      look.font = part(3).map { $0 == "-" ? "" : $0 } ?? (named == nil ? "Flex" : directorsCut)
      look.theme = part(4)
      look.vibe = part(5).flatMap { n in Vibe.allCases.first { $0.name == n } }?.rawValue
      look.velocity = part(6)
      demoScore = Score(demo, vibe: look.vibe.flatMap(Vibe.init), curve: look.graph)
      if words != nil { lines = Array(lines) }
      tint.start = -10
      _ = tone
      tint.start = -10
    }
    stage.shape.fine = option("--mass").flatMap(Double.init)
    stage.gauged = CommandLine.arguments.contains("--gauge")
    stage.soak = option("--soak").flatMap(Double.init)  // as if a chorus began at this second
    func shot(_ t: Double) -> CGImage? {
      // --wet: the second before the picture is drawn too, so that the water has had time to move.
      if CommandLine.arguments.contains("--wet") {
        for k in stride(from: 72, to: 0, by: -1) where t - Double(k) / 60 > 0 {
          reviewTime = t - Double(k) / 60
          reviewClock = session + 40 + reviewTime!
          // --touch: a pointer drawing a figure of eight
          if CommandLine.arguments.contains("--touch") { stage.poke = [0.5 + 0.36 * sin(reviewTime! * 2.6), 0.5 + 0.3 * sin(reviewTime! * 5.2)] }
          // --tap 0.6: a click at that second, right of the middle
          if let at = option("--tap").flatMap(Double.init) { (stage.poke, stage.water.tapped) = ([0.72, 0.42], abs(reviewTime! - at) < 0.05) }
          stage.draw(in: stage)
        }
      }
      reviewTime = t
      reviewClock = session + 40 + t
      stage.draw(in: stage)
      if CommandLine.arguments.contains("--trace") {
        let q = stage.motion, k = max(0, score.index(t)), w = score.words[k], n = w.phrase
        print(String(format: "%.2f word %d %.2f-%.2f pos %.2f phrase %d next at %.2f over %.2f %.2f style %d turn %d inked %d", t, k, w.start, w.start + w.length, score.position(t), n, n + 1 < score.phrases.count ? score.words[score.phrases[n + 1].lowerBound].time : -1, q.handover(n, t), q.handover(n + 1, t), q.style(0, t), q.turning(n + 1), q.out.filter { $0.ink.w > 0.02 }.count), w.text.count)
      }
      return stage.picture()
    }
    if let n = option("--film").flatMap({ Int($0) }) {
      set(rows[0])
      let from = times.first ?? 0, fps = Double(option("--fps") ?? "60")!
      let began = CACurrentMediaTime()
      for k in 0..<n {
        guard let im = shot(from + Double(k) / fps) else { continue }
        try save(im, out.appendingPathComponent(String(format: "f%05d.jpg", k)))
      }
      print("frames", n, "gpu ms", stage.gpuTime * 1000, "seconds", CACurrentMediaTime() - began)
      return
    }
    // --shelf: every small picture of the Studio, looks first, then moves, then materials
    if CommandLine.arguments.contains("--shelf") {
      set(rows[0])
      let s = Stage(false, tile: 0), cols = 9
      s.aim(336, 208)
      let shows = directions.map { Show.look($0.id) } + moves.map { Show.move($0) } + Vega.finishes.map { Show.stuff($0.id) }
      let down = (shows.count + cols - 1) / cols
      let c = CGContext(data: nil, width: cols * 250, height: down * 156, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      for (k, show) in shows.enumerated() {
        show.still(s)
        (reviewTime, reviewClock) = (show.moment, session + 40)
        s.draw(in: s)
        c.draw(s.picture()!, in: CGRect(x: k % cols * 250, y: (down - 1 - k / cols) * 156, width: 246, height: 152))
      }
      try save(c.makeImage()!, out.appendingPathComponent("shelf.jpg"))
      print("shelf", shows.count)
      return
    }
    // --meet: the title of the welcome page
    if CommandLine.arguments.contains("--meet") {
      let s = Stage(false, tile: 0)
      Show.meet.dress(s)
      s.aim(780, 770)
      let c = CGContext(data: nil, width: 780 * 4, height: 1540, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      for (k, t) in [0.6, 2, 4.8, 7.4, 8.8, 10, 12, 14.4].enumerated() {
        (reviewTime, reviewClock) = (t, session + 40 + t)
        s.draw(in: s)
        c.draw(s.picture()!, in: CGRect(x: k % 4 * 780, y: k < 4 ? 770 : 0, width: 780, height: 770))
      }
      try save(c.makeImage()!, out.appendingPathComponent("meet.jpg"))
      return
    }
    // --deal folder: which look every song in there gets on Auto, played one after the other
    if let folder = option("--deal") {
      let director = Director()
      var got = [String: Int]()
      for f in try FileManager.default.contentsOfDirectory(atPath: folder).sorted() where f.hasSuffix(".lrc") {
        let q = Score(parse(try String(contentsOfFile: folder + "/" + f, encoding: .utf8)))
        let mood = Sentiment.judge(q.words.map(\.text), drive: q.feel.drive)
        let d = director.deal(f + (option("--salt") ?? ""), q.feel.drive, mood)
        got[d.id, default: 0] += 1
        print(f, String(format: "%.2f", q.feel.drive), mood?.name ?? "-", d.id)
      }
      print("DEAL", directions.map { "\($0.id) \(got[$0.id] ?? 0)" }.joined(separator: ", "))
      return
    }
    // --blank folder: no word of the songs (.lrc) in there may be sung to an empty screen, in any look
    // --hooks folder: when the choruses of real songs begin, which is when drops hit the lens
    if let folder = option("--hooks") {
      for f in try FileManager.default.contentsOfDirectory(atPath: folder).sorted() where f.hasSuffix(".lrc") {
        let q = Score(parse(try String(contentsOfFile: folder + "/" + f, encoding: .utf8)))
        let at = q.splashes.map { q.words[q.phrases[$0].lowerBound].time }
        // and how its lines hand over when they are made of ice: the last one, 7, is breaking up
        let m = Choreographer(Stage.type)
        m.score = q
        m.way = directions.first { $0.finish == 11 } ?? directions[0]
        (m.font, m.solid, m.stuff, m.asp) = (directorsCut, true, 11, 1.6)
        let turns = q.phrases.indices.dropFirst().map { m.turning($0) }
        print(f, q.words.count, at.map { String(Int($0)) }.joined(separator: " "), "| lines", q.phrases.count, "ways", (0...7).map { k in String(turns.filter { $0 == k }.count) }.joined(separator: " "))
      }
      return
    }
    if let folder = option("--blank") {
      let m = Choreographer(Stage.type)
      var bad = [String: Int](), all = 0
      for f in try FileManager.default.contentsOfDirectory(atPath: folder).sorted() where f.hasSuffix(".lrc") {
        let s = Score(parse(try String(contentsOfFile: folder + "/" + f, encoding: .utf8)))
        m.score = s
        for d in directions {
          (m.way, m.font, m.solid, m.asp) = (d, directorsCut, finish(d.finish).body, 1.6)
          for (j, w) in s.words.enumerated() where !w.text.isEmpty && w.text.contains(where: { $0.isLetter }) {
            let t = w.start + w.length * 0.9
            // While a line leaves and the next one comes there may be a gap.
            guard m.handover(w.phrase, t) >= 1, m.handover(w.phrase + 1, t) <= 0 else { continue }
            m.out.removeAll()
            m.emit(0, t)
            all += 1
            let shown = m.out.contains { $0.ink.w > 0.25 && ($0.body.x > 0.05 || !m.solid) && abs($0.word.x * $0.cam.z + $0.cam.x) < 1.9 && abs($0.word.y * $0.cam.z + $0.cam.y) < 1.2 }
            if !shown { bad["\(d.id) \(styles[m.style(0, t)])", default: 0] += 1 }
            _ = j
          }
        }
      }
      print("words", all, "sung to an empty screen", bad.values.reduce(0, +), bad.sorted { $0.value > $1.value }.prefix(24).map { "\($0.key) \($0.value)" }.joined(separator: ", "))
      precondition(bad.isEmpty)
      print("PASS blank")
      return
    }
    // --mix folder: how varied every direction stages the songs (.lrc) in there
    if let folder = option("--mix") {
      let m = Choreographer(Stage.type)
      for f in try FileManager.default.contentsOfDirectory(atPath: folder).sorted() where f.hasSuffix(".lrc") {
        let s = Score(parse(try String(contentsOfFile: folder + "/" + f, encoding: .utf8)))
        m.score = s
        var out = [String]()
        for d in directions {
          m.way = d
          var n = [Int: Int](), same = 0, last = -1
          for r in s.phrases where !s.words[r.lowerBound].text.isEmpty {
            let k = m.style(0, s.words[r.lowerBound].start + 0.001)
            n[k, default: 0] += 1
            same += k == last ? 1 : 0
            last = k
          }
          let all = n.values.reduce(0, +), top = n.max { $0.value < $1.value }!
          out.append("\(d.id.prefix(5)) \(n.count)/\(styles[top.key]) \(top.value * 100 / max(1, all))%")
        }
        print(f, String(format: "drive %.2f", s.feel.drive), out.joined(separator: " | "))
      }
      return
    }
    // --clip shape: a short video of the first look, as the app saves it; --hollow without a background
    if let n = option("--clip").flatMap({ Int($0) }) {
      set(rows[0])
      let c = Clipper.shared, from = times.first ?? 0, began = CACurrentMediaTime()
      (c.shape, c.hollow) = (n, CommandLine.arguments.contains("--hollow"))
      let at = Clipper.place("clip\(n)", c.hollow ? "mov" : "mp4", out)
      var done = false
      Task { @MainActor in
        do { try await c.film(from, times.count > 1 ? times[1] : from + 4, at) { _ in } } catch { print("FAILED", error) }
        done = true
      }
      while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
      print("clip", at.path, "seconds", CACurrentMediaTime() - began)
      return
    }
    if CommandLine.arguments.contains("--cost") {
      let big = Stage(false)
      let share = min(1, ((option("--mp").flatMap(Double.init).map { $0 * 1e6 } ?? (option("--power") == "2" ? 6e6 : 1e9)) / (3456 * 2234.0)).squareRoot())
      big.aim(Int(3456 * share), Int(2234 * share))
      for r in rows {
        set(r)
        var cost = [Double](), cpu = [Double]()
        big.shape.fine = option("--mass").flatMap(Double.init)
        // --laps: every part of the frame by itself; --power 2: as in Balanced
        if CommandLine.arguments.contains("--laps") { big.laps = [:] }
        big.gauged = CommandLine.arguments.contains("--gauge")
        light.power = option("--power").flatMap(Int.init)
        var worst = [(Double, Double, Int, Int, Int, Double, Double)]()
        for k in 0..<(option("--frames").flatMap(Int.init) ?? 90) {
          reviewTime = (times.first ?? 0) + Double(k) / 30
          reviewClock = session + 40 + reviewTime!
          let a = CACurrentMediaTime()
          big.draw(in: big)
          cost.append(big.gpuTime * 1000)
          worst.append((big.gpuTime * 1000, reviewTime!, big.shotsNow, big.motion.out.count, big.motion.style(0, reviewTime!), big.reach, big.gauge.last))
          cpu.append((CACurrentMediaTime() - a) * 1000 - big.gpuTime * 1000)
        }
        if let laps = big.laps {
          print(r.joined(separator: "/"), laps.sorted { $0.key < $1.key }.map { k, v in String(format: "%@ %.1f", k, v.sorted()[v.count / 2]) }.joined(separator: ", "))
          continue
        }
        cost.sort(); cpu.sort()
        print(r.joined(separator: "/"), String(format: "gpu ms median %.1f worst %.1f, cpu median %.1f worst %.1f", cost[cost.count / 2], cost[cost.count - 2], cpu[cpu.count / 2], cpu[cpu.count - 2]))
        if CommandLine.arguments.contains("--worst") { for w in worst.sorted(by: { $0.0 > $1.0 }).prefix(option("--worst").flatMap(Int.init) ?? 14) { print(String(format: "  %.1f ms at %.2f, %d exposures, %d glyphs, move %d, cover %.2f, size %.2f", w.0, w.1, w.2, w.3, w.4, w.5, w.6)) } }
      }
      return
    }
    let cols = option("--cols").flatMap { Int($0) } ?? times.count
    let cells = rows.flatMap { r in times.map { (r, $0) } }
    let down = (cells.count + cols - 1) / cols
    let c = CGContext(data: nil, width: cols * (w + 6), height: down * (h + 6), bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(gray: 0.25, alpha: 1)
    c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
    for (i, (r, t)) in cells.enumerated() {
      set(r)
      guard let im = shot(t) else { continue }
      if afloat {
        c.setFillColor(i % 2 == 0 ? CGColor(red: 0.95, green: 0.95, blue: 0.94, alpha: 1) : CGColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 1))
        c.fill(CGRect(x: (i % cols) * (w + 6) + 3, y: (down - 1 - i / cols) * (h + 6) + 3, width: w, height: h))
      }
      c.draw(im, in: CGRect(x: (i % cols) * (w + 6) + 3, y: (down - 1 - i / cols) * (h + 6) + 3, width: w, height: h))
    }
    try save(c.makeImage()!, out.appendingPathComponent((option("--name") ?? "vega") + ".jpg"))
    print("drawn", cells.count, "words", shownScore.words.count)
  }
}

// The checks say where they failed: an optimised build otherwise just stops.
func precondition(_ ok: @autoclosure () -> Bool, _ note: @autoclosure () -> String = "", file: StaticString = #fileID, line: UInt = #line) {
  if ok() { return }
  print("FAILED", file, line, note())
  fflush(stdout)
  exit(1)
}
