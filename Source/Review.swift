import AVFoundation
import AppKit
import MetalKit

extension Model {
  func option(_ name: String) -> String? {
    let a = CommandLine.arguments
    return a.firstIndex(of: name).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
  }
  func save(_ im: CGImage, _ url: URL) throws {
    let png = url.pathExtension == "png"
    try NSBitmapImageRep(cgImage: im).representation(
      using: png ? .png : .jpeg, properties: png ? [:] : [.compressionFactor: 0.86])!.write(to: url)
  }
  // Windowless Metal checks. No application windows, playback probes, or desktop output.
  // --sheet a,b,c   contact sheets (--from, --step, --cells, --cols, --width)
  // --surface       full-resolution surface scan, --fonts font overrides, --timing GPU cost
  // --colors        covers, themes and the colour panel, with contrast checks
  // --fontpack      the font download, from --base or the real address, into the check folder
  // --languages     every script: a black face for each letter, whole lines on screen
  // --levels        the menu panel and Studio at each settings level
  // --flow          no blank frames, no jumps when seeking
  // --backdrops, --field   see BackdropReview.swift
  // --movie         short reel, --album reads the current player's cover
  func check() throws {
    precondition(testing && window == nil)
    setvbuf(stdout, nil, _IONBF, 0)  // keep the reason visible if a check traps
    let args = CommandLine.arguments
    let out = option("--out").map { URL(fileURLWithPath: $0) }
      ?? URL(fileURLWithPath: "Review/Edition")
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    // --lyrics "title|artist|album|seconds" reports the match without printing any words.
    if let q = option("--lyrics") {
      let f = q.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
      let sem = DispatchSemaphore(value: 0)
      Task.detached {
        switch await findLyrics(f[0], f[1], f[2], Double(f[3])) {
        case .lyrics(let rows, let source):
          let score = Score(rows)
          let sizes = score.words.filter { !$0.text.isEmpty }.map { $0.size * score.feel.size($0.phrase) }
          let sorted = sizes.sorted(), at = { (q: Double) in sorted[Int(q * Double(sorted.count - 1))] }
          let hooked = zip(score.phrases.indices, score.phrases).filter { !score.words[$0.1.lowerBound].text.isEmpty }.map(\.0)
          let mean = { (l: [Int]) in l.reduce(0) { $0 + score.feel.size($1) } / Double(max(1, l.count)) }
          print(String(format: "size p5 %.2f half %.2f p95 %.2f  biggest step between words %.2f  verse %.2f chorus %.2f",
            at(0.05), at(0.5), at(0.95), zip(sizes, sizes.dropFirst()).map { abs($0 - $1) }.max() ?? 0,
            mean(hooked.filter { !score.feel.hook[$0] }), mean(hooked.filter { score.feel.hook[$0] })))
          print("found on", source, rows.count, "lines", score.words.count, "words, estimated", score.estimated,
            "first", rows.first?.t ?? -1, "last", rows.last?.t ?? -1, "language", score.language,
            "drive", score.feel.drive)
        case .words(let text): print("words only,", text.split(whereSeparator: \.isNewline).count, "lines")
        case let other: print(other)
        }
        sem.signal()
      }
      sem.wait()
      return
    }
    if let part = option("--hoard") {
      try checkHoard(part)
      return
    }
    if args.contains("--live") {
      try checkLive(out)
      return
    }
    if args.contains("--promo") {
      try checkPromo(out)
      return
    }
    if args.contains("--vega") {
      try checkVega(out)
      return
    }
    if args.contains("--fontpack") {
      try checkFontPack(out)
      return
    }
    if args.contains("--algeria") {
      try checkAlgeria(out)
      return
    }
    if args.contains("--languages") {
      try checkLanguages(out)
      return
    }
    if args.contains("--colors") {
      try checkColors(out)
      return
    }
    if args.contains("--menus") {
      checkMenus(out)
      return
    }
    if args.contains("--sync") {
      setvbuf(stdout, nil, _IOLBF, 0)
      try checkSync()
      return
    }
    if let what = option("--visuals") {
      setvbuf(stdout, nil, _IOLBF, 0)
      try checkVisuals(what, out)
      return
    }
    if args.contains("--levels") {
      try checkLevels(out)
      return
    }
    let only = [
      "--sheet", "--surface", "--fonts", "--timing", "--movie", "--album", "--flow", "--backdrops",
      "--field", "--turn",
    ]
    let every = !only.contains {
      args.contains($0)
    }
    look = Look()
    light = Lighting(rotate: nil)
    light.scene = option("--backdrop").flatMap { Int($0) } ?? 0
    if let face = option("--font") { look.font = face }
    if args.contains("--steady") { look.fluid = false }
    // --palette cool,pale… and --set '{"center":0.8}' apply to every check below.
    if let name = option("--palette"), let p = testPalettes[name] { pretend(p) }
    if let file = option("--cover"), let im = NSImage(contentsOfFile: file) {
      sample(im)
      tint.start = -10
    }
    if let extra = option("--set") {
      var all = try JSONSerialization.jsonObject(with: JSONEncoder().encode(light)) as! [String: Any]
      all.merge(try JSONSerialization.jsonObject(with: Data(extra.utf8)) as! [String: Any]) { $1 }
      light = try JSONDecoder().decode(Lighting.self, from: JSONSerialization.data(withJSONObject: all))
    }
    if let p = option("--power").flatMap({ Int($0) }) { light.power = p }
    let stage = Stage(false)
    try checkBackdrops(stage, out, args)
    if args.contains("--album") {
      guard let live = detect(false), live.cover != nil else {
        print("No cover")
        return
      }
      receive(live)
      let deadline = Date().addingTimeInterval(18)
      while coverImage == nil && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
      }
      print(artworkLabel)
      guard coverImage != nil else { return }
      var update = live
      update.cover = nil
      update.time += 3
      receive(update)
      precondition(track?.cover != nil && coverImage != nil)
      reviewClock = session + 24
      reviewTime = 2
      stage.aim(1280, 720)
      stage.draw(in: stage)
      try save(stage.picture()!, out.appendingPathComponent("Current-title.png"))
      return
    }
    // --verse "a|b"   with --gap: these lines instead
    // --gap 5   the sheets play one verse with that many seconds a line: 5 is a ballad, 1.2 is rap
    if let gap = option("--gap").flatMap(Double.init) {
      let verse = option("--verse")?.split(separator: "|").map(String.init) ?? [
        "Streetlights low and nobody home", "I still hear you on the phone", "Hold on to the night with me",
        "Hold on till the morning", "Every road is running out", "Tell me what we talked about",
        "Hold on to the night with me", "Hold on till the morning", "Hold on to the night with me", "Hold on till the morning",
      ]
      track = Track(name: "Check", artist: "Test", album: "", source: "Test", time: 0, playing: true)
      lines = verse.enumerated().map { n, s in
        parse(String(format: "[%02d:%05.2f]%@", Int(Double(n) * gap) / 60, (Double(n) * gap).truncatingRemainder(dividingBy: 60), s))[0]
      }
      let c = Choreographer(Stage.type)
      c.score = score
      print("drive", score.feel.drive, "word glide", score.words.map(\.length).max()!)
      for (n, r) in score.phrases.enumerated() where !score.words[r.lowerBound].text.isEmpty {
        print(String(format: "%@ heat %.2f %@", styles[c.style(0, score.words[r.lowerBound].time)] as NSString, score.feel.heat(n), score.feel.hook[n] ? "chorus" : ""))
      }
    }
    if let list = option("--sheet") ?? (every ? "all" : nil) {
      let from = option("--from").flatMap(Double.init) ?? 0.02
      let step = option("--step").flatMap(Double.init) ?? 0.2
      let cells = option("--cells").flatMap(Int.init) ?? 10
      let cols = option("--cols").flatMap(Int.init) ?? 10
      let w = option("--width").flatMap(Int.init) ?? 240
      let h = w * 9 / 16
      let chosen = list == "all" ? Array(moves.dropFirst()) : list.split(separator: ",").compactMap { Int($0) }
      let rows = (cells + cols - 1) / cols
      stage.aim(w * 2, h * 2)
      let c = CGContext(
        data: nil, width: cols * w, height: rows * h * chosen.count, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.interpolationQuality = .high
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
      for (n, s) in chosen.enumerated() {
        look.style = s
        for k in 0..<cells {
          reviewTime = from + Double(k) * step
          reviewClock = session + 30 + reviewTime!
          stage.draw(in: stage)
          let x = k % cols * w
          let y = c.height - (n * rows + k / cols + 1) * h
          c.draw(stage.picture()!, in: CGRect(x: x + 1, y: y + 1, width: w - 2, height: h - 2))
          if k == 0 {
            (styles[s] as NSString).draw(
              at: NSPoint(x: x + 5, y: y + 3),
              withAttributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
                .foregroundColor: NSColor.white, .backgroundColor: NSColor.black,
              ])
          }
        }
      }
      let name = option("--name") ?? "Motion"
      try save(c.makeImage()!, out.appendingPathComponent(name + ".jpg"))
      print("PASS sheet", chosen.count, "styles")
    }
    let size = NSScreen.main?.frame.size ?? CGSize(width: 1728, height: 1117)
    let factor = NSScreen.main?.backingScaleFactor ?? 2
    let w = Int(size.width * factor)
    let h = Int(size.height * factor)
    if every || args.contains("--surface") {
      stage.aim(w, h)
      reviewClock = session + 2
      func rest(_ i: Int) -> Double { demoScore.words[i].start + demoScore.words[i].length + 0.24 }
      reviewTime = rest(12)
      look.style = 1
      for n in ["Wallpaper", "Overlay", "Cinema"] {
        stage.overlay = n == "Overlay"
        stage.draw(in: stage)
        try save(stage.picture()!, out.appendingPathComponent(n + "-surface.png"))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        stage.offline!.getBytes(
          &bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        var edge = [Int]()
        for col in 0..<w { edge += [col, (h - 1) * w + col] }
        for row in 0..<h { edge += [row * w, row * w + w - 1] }
        let gaps = edge.filter {
          bytes[4 * $0 + 3] != (stage.overlay ? 0 : 255)
            || bytes[$0 * 4...$0 * 4 + 2].allSatisfy { $0 > 245 }
        }.count
        print(n, w, h, "edge defects", gaps)
        precondition(gaps == 0)
        reviewClock! += 4
      }
      // No style may be cut off by the screen edge once its word has landed.
      // Rail, Outline and Tunnel run off the frame by design.
      stage.aim(960, 600)
      (stage.overlay, stage.shaded) = (true, false)
      var cut = [String]()
      for s in moves.dropFirst() where !passing.contains(s) {
        look.style = s
        for (px, py) in [(light.x, light.y), (0.5, -0.4), (-0.5, 0.4)] {
          let kept = light
          light.x = px
          light.y = py
          // The last word of each phrase has the fullest composition.
          for phrase in demoScore.phrases.prefix(4) {
            // Mixed type hands whole phrases over, so look just before the camera leaves.
            reviewTime = rest(phrase.upperBound - 1) - (mixes[look.font] != nil ? 0.05 : 0)
            stage.draw(in: stage)
            var bytes = [UInt8](repeating: 0, count: 960 * 600 * 4)
            stage.offline!.getBytes(
              &bytes, bytesPerRow: 3840, from: MTLRegionMake2D(0, 0, 960, 600), mipmapLevel: 0)
            let ink =
              (0..<960).contains { bytes[$0 * 4 + 3] > 8 || bytes[(599 * 960 + $0) * 4 + 3] > 8 }
              || (0..<600).contains { bytes[$0 * 3840 + 3] > 8 || bytes[$0 * 3840 + 3839] > 8 }
            if ink { cut.append("\(styles[s]) \(px),\(py) @\(reviewTime!)") }
          }
          light = kept
        }
      }
      (stage.overlay, stage.shaded) = (false, true)
      print("cut off at rest:", cut.isEmpty ? "none" : cut.joined(separator: " | "))
      precondition(cut.isEmpty)
      // Smart size at its largest: a chorus of long, held and repeated words at full scale, in every face.
      let loud = Score(parse("[00:00.00]a quiet word with you\n[00:04.00]it was only the rain\n[00:08.00]Everlasting tonight!\n[00:13.00]Baby baby baby\n[00:18.00]we were by the river\n[00:22.00]Everlasting tonight!\n[00:27.00]Baby baby baby\n[00:32.00]and then it was over"))
      let settings = (light, look)
      track = Track(name: "Loud", artist: "Test", album: "", source: "Test", time: 0, playing: true)
      score = loud
      precondition(loud.feel.size(2) > loud.feel.size(0) * 1.2 && loud.words[loud.phrases[3].upperBound - 1].size >= loud.words[loud.phrases[3].lowerBound].size)
      (light.x, light.y, light.scale) = (0, 0, 1)
      stage.aim(960, 600)
      (stage.overlay, stage.shaded) = (true, false)
      var over = [Bool: Set<String>]()
      // --part 0/3 checks a third of the styles, so that several can run at once.
      let part = (option("--part") ?? "0/1").split(separator: "/").compactMap { Int($0) }
      // Flat letters first; --solid checks the ones with a body, in the moves those are given. Drops may fly out.
      let body = args.contains("--solid")
      look.direction = body ? "Balloon" : "Poster"
      stage.motion.dry = true
      for steady in [true, false] {
        look.fluid = steady ? false : nil
        for s in moves.dropFirst() where !passing.contains(s) && s % part[1] == part[0] && !(body && airy.contains(s)) {
          look.style = s
          for face in wildFaces + [wildMix, boldMix] {
            look.font = face
            for n in [2, 3, 5, 6] {
              for j in loud.phrases[n] {
                let next = loud.words[j + 1].start
                // Once it has landed, and just before it starts to creep towards the next one.
                let landed = min(next - 0.02, loud.words[j].start + max(0.5, loud.words[j].length * 1.15))
                let still = stride(from: next - 0.02, to: landed, by: -0.02).first { loud.position($0) - Double(j) < 0.02 } ?? landed
                for at in [landed, still] {
                  // The mix hands whole phrases over, and the camera leaves the frame on purpose then.
                  if mixes[face] != nil, stage.motion.handover(n, at) < 1 || stage.motion.handover(n + 1, at) > 0 { continue }
                  reviewTime = at
                  stage.draw(in: stage)
                  var bytes = [UInt8](repeating: 0, count: 960 * 600 * 4)
                  stage.offline!.getBytes(&bytes, bytesPerRow: 3840, from: MTLRegionMake2D(0, 0, 960, 600), mipmapLevel: 0)
                  if (0..<960).contains(where: { bytes[$0 * 4 + 3] > 24 || bytes[(599 * 960 + $0) * 4 + 3] > 24 })
                    || (0..<600).contains(where: { bytes[$0 * 3840 + 3] > 24 || bytes[$0 * 3840 + 3839] > 24 })
                  {
                    if args.contains("--edges"), ![4, 8].contains(s) {
                      let top = (0..<960).contains { bytes[$0 * 4 + 3] > 24 }, foot = (0..<960).contains { bytes[(599 * 960 + $0) * 4 + 3] > 24 }
                      let side = (0..<600).contains { bytes[$0 * 3840 + 3] > 24 || bytes[$0 * 3840 + 3839] > 24 }
                      print("edge", steady ? "steady" : "smart", styles[s], face, loud.words[j].text, String(format: "%.2f", at - loud.words[j].start), top ? "top" : "", foot ? "foot" : "", side ? "side" : "")
                    }
                    over[steady, default: []].insert("\(styles[s]) \(face.isEmpty ? "Vega" : face)")
                  }
                }
              }
            }
          }
        }
      }
      let worse = (over[false] ?? []).subtracting(over[true] ?? [])
      print("full size, touching the edge before:", (over[true] ?? []).sorted().joined(separator: ", "))
      print("full size, only with smart size:", worse.isEmpty ? "none" : worse.sorted().joined(separator: ", "))
      precondition(worse.isEmpty)
      // Climb and Helix run off the frame on their way by design, and in Voyage the far words drift past
      // its edges. Nothing else may, in any face.
      let stray = (over[true] ?? []).filter { !$0.hasPrefix("Climb") && !$0.hasPrefix("Helix") && !$0.hasPrefix("Voyage") }
      precondition(stray.isEmpty)
      (light, look) = settings
      (stage.overlay, stage.shaded) = (false, true)
      track = nil
      score = Score([])
      print("PASS surfaces")
    }
    if every || args.contains("--timing") {
      // Worst case: full screen, mid-transition, every shutter sample drawn.
      stage.aim(w, h)
      // --melt 12 holds the hand-over from that backdrop halfway, when both are drawn.
      stage.melt = option("--melt").flatMap { Int($0) }.map { ($0, 0.5) }
      defer { stage.melt = nil }
      var worst = (0.0, "")
      for s in moves {
        look.style = s
        var total = 0.0
        var cpu = 0.0
        for k in 0..<12 {
          // Auto mix costs most while one phrase hands over to the next.
          let word = s == 0 ? demoScore.words[demoScore.phrases[1 + k % 4].lowerBound] : demoScore.words[6 + k % 4]
          reviewTime = word.start + word.length * Double(k) / 11
          reviewClock = session + reviewTime!
          // Other apps share the GPU, so each frame is drawn five times and the quickest counts.
          var best = (Double.infinity, Double.infinity)
          for _ in 0..<(k > 3 ? 5 : 1) {
            let a = CACurrentMediaTime()
            stage.draw(in: stage)
            let wall = CACurrentMediaTime() - a
            var gpu = stage.gpuTime
            if stage.melt != nil {
              // The two backdrops take turns, so judge a frame of each and keep the slower.
              stage.draw(in: stage)
              gpu = max(gpu, stage.gpuTime)
            }
            best = (min(best.0, gpu), min(best.1, wall - stage.gpuTime))
          }
          if k > 3 {
            total += best.0 * 1000 / 8
            cpu += best.1 * 1000 / 8
          }
        }
        print(String(format: "%-10@ gpu %5.2f ms  cpu %5.2f ms", styles[s] as NSString, total, cpu))
        if total > worst.0 { worst = (total, styles[s]) }
      }
      print("slowest", worst)
    }
    if every || args.contains("--flow") {
      // Fast, slow, one-word and repeated lines. The stage may never blink empty while someone
      // sings, seeking must land on the same picture, and nothing may be NaN.
      let songs = [
        "[00:00.00]Run run run run run run run run\n[00:00.90]Go\n[00:01.10]Now\n[00:01.30]I said it again and again and again and again\n[00:02.60]Extraordinarily complicated circumstances\n[00:04.00]Go",
        "[00:00.00]Hold me\n[00:03.00]Hold me\n[00:06.00]Until the morning light comes home\n[00:09.50]Hold me",
        // Real files give two or three words the same moment, whole lines too, or go back in time.
        "[00:00.00]<00:00.00>Lamps <00:00.40>by <00:00.40>the <00:00.90>staircase\n[00:01.60]<00:01.60>All <00:01.60>at <00:01.60>once <00:02.20>again\n[00:03.00]<00:03.00>Wait <00:03.50>for <00:03.40>me <00:03.90>now\n[00:04.60]Together\n[00:04.60]Together\n[00:05.40]<00:05.40>Goodbye <00:05.40>now",
      ].map { Score(parse($0)) } + [demoScore]
      let m = Choreographer(Stage.type)
      m.inks = tone.inks
      var bad = [String]()
      for font in ["", wildMix, boldMix] {
        m.font = font
        for (n, song) in songs.enumerated() {
          m.score = song
          let last = song.words.last { !$0.text.isEmpty }!.time + 0.6
          for s in moves {
            var t = song.words[0].time + 0.15
            while t < last {
              m.out = []
              m.emit(s, t)
              let first = m.out
              m.out = []
              m.emit(s, t + 5)
              m.out = []
              m.emit(s, t)
              // Letters inside the frame, or crossing it, count as something to look at.
              let seen = first.reduce(Float(0)) { $0 + max(0, $1.ink.w) }
              // Breaks are meant to be empty.
              let i = max(0, song.index(t))
              let rest = (max(0, i - 1)...min(song.words.count - 1, i + 1)).contains { song.words[$0].text.isEmpty }
              if seen < 0.25, !rest { bad.append("\(styles[s]) song \(n) empty at \(t)") }
              if first.count != m.out.count || zip(first, m.out).contains(where: { $0.word != $1.word || $0.cam != $1.cam || $0.move != $1.move }) {
                bad.append("\(styles[s]) song \(n) seek differs at \(t)")
              }
              if first.contains(where: { !($0.word.sum() + $0.cam.sum() + $0.move.sum() + $0.ink.sum() + $0.fx.sum()).isFinite }) {
                bad.append("\(styles[s]) song \(n) not finite at \(t)")
              }
              t += 1 / 60
            }
          }
        }
      }
      // The mixes: only its own faces, neighbours differ, and whatever is sung again keeps its face.
      for mix in [wildMix, boldMix] { for song in songs {
        m.font = mix
        m.score = song
        let lines = song.phrases.indices.filter { !song.words[song.phrases[$0].lowerBound].text.isEmpty }
        let faces = lines.map { m.face($0) }
        print(mix, faces.map { $0.isEmpty ? "Lyra Grotesk" : $0 })
        let said = lines.map { n in
          Set(song.words[song.phrases[n]].map { $0.text.lowercased().filter { $0.isLetter || $0.isNumber } })
        }
        for k in lines.indices {
          precondition(mixes[mix]!.contains(faces[k]))
          guard k > 0 else { continue }
          if said[k].isSubset(of: said[k - 1]) {
            precondition(faces[k] == faces[k - 1])
          } else if !said[..<k].contains(said[k]) {
            precondition(faces[k] != faces[k - 1])
          }
        }
      } }
      m.score = Score(parse("[00:00.00]Do it again\n[00:02.00]Again\n[00:04.00]again, again!\n[00:06.00]Again again again\n[00:08.00]Something else\n[00:10.00]again"))
      let echo = m.score.phrases.indices.map { m.face($0) }
      precondition(Set(echo[0...3]).count == 1 && echo[4] != echo[3] && echo[5] == echo[3])
      // A word sung again right away stays as it is, and changing the mix deals the faces anew.
      m.score = Score(parse("[00:00.00]Baby baby baby\n[00:03.00]Good night"))
      precondition(wildFaces.count == 10 && boldFaces.count == 7)
      for font in [wildMix, boldMix] {
        m.font = font
        precondition(m.score.phrases.indices.allSatisfy { mixes[font]!.contains(m.face($0)) } && m.face(0) != m.face(1))
        var seen = Set<SIMD4<Float>>()
        for n in 0..<60 {
          m.out.removeAll(keepingCapacity: true)
          m.emit(1, 0.9 + Double(n) / 60)
          m.out.forEach { seen.insert($0.uv) }
        }
        // Four letters in two cases at most: B, a, b, y.
        precondition(!seen.isEmpty && seen.count <= 4)
      }
      // Cinema's pointer: hidden after a rest, back on any move, never while it is on another screen.
      let panel = CinemaPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.borderless], backing: .buffered, defer: true)
      let spot = NSPoint(x: 300, y: 300)
      precondition(!panel.resting(spot, 10) && !panel.resting(spot, 11.4) && panel.resting(spot, 11.6) && panel.resting(spot, 60))
      precondition(!panel.resting(NSPoint(x: 301, y: 300), 60.2) && panel.resting(NSPoint(x: 301, y: 300), 62))
      precondition(!panel.resting(NSPoint(x: 900, y: 300), 63) && !panel.resting(NSPoint(x: 900, y: 300), 70))
      print("flow problems:", bad.isEmpty ? "none" : "\(bad.count) " + bad.prefix(12).joined(separator: " | "))
      precondition(bad.isEmpty)
      print("PASS flow")
    }
    if every || args.contains("--fonts") {
      stage.aim(640, 360)
      // An instrumental break must leave the stage completely empty in every style.
      let gap = Score(parse("[00:00.00]One two three four\n[00:12.00]Five six"))
      track = Track(name: "Break", artist: "Test", album: "", source: "Test", time: 0, playing: true)
      score = gap
      for s in moves {
        look.style = s
        for at in [6.0, 9.0, 11.5] {
          reviewTime = at
          stage.draw(in: stage)
          let left = stage.motion.out.filter { $0.ink.w > 0.004 }.count
          if left > 0 { print("left on stage:", styles[s], at, left) }
          precondition(left == 0)
        }
        reviewTime = 12.6
        stage.draw(in: stage)
        precondition(stage.motion.out.contains { $0.ink.w > 0.004 })
      }
      track = nil
      score = Score([])
      print("PASS instrumental breaks", moves.count)
      reviewTime = 2.6
      for s in moves {
        for font in displayFamilies + ["Courier", wildMix, boldMix] {
          look.style = s
          look.font = font
          stage.draw(in: stage)
          precondition(!stage.motion.out.isEmpty)
        }
      }
      look.font = ""
      print("PASS font overrides", moves.count * (displayFamilies.count + 2))
    }
    if every || args.contains("--movie") { try movie(stage, out) }
  }
  private func movie(_ stage: Stage, _ out: URL) throws {
    let w = 1280
    let h = 800
    stage.aim(w, h)
    look.style = option("--style").flatMap(Int.init) ?? 0
    let url = out.appendingPathComponent("Reel-\(Int(Date().timeIntervalSince1970)).mov")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
      ])
    let adapter = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
      ])
    writer.add(input)
    precondition(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    let frames = Int(demoLength * 60)
    for frame in 0..<frames {
      try autoreleasepool {
        reviewTime = Double(frame) / 60
        reviewClock = session + 30 + reviewTime!
        stage.draw(in: stage)
        while !input.isReadyForMoreMediaData && writer.status == .writing {
          Thread.sleep(forTimeInterval: 0.002)
        }
        var pixel: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adapter.pixelBufferPool!, &pixel)
        let buf = pixel!
        CVPixelBufferLockBaseAddress(buf, [])
        stage.offline!.getBytes(
          CVPixelBufferGetBaseAddress(buf)!, bytesPerRow: CVPixelBufferGetBytesPerRow(buf),
          from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        CVPixelBufferUnlockBaseAddress(buf, [])
        guard adapter.append(buf, withPresentationTime: CMTime(value: Int64(frame), timescale: 60))
        else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
      }
    }
    input.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    precondition(writer.status == .completed)
    print("PASS movie", url.lastPathComponent, frames)
  }
}
