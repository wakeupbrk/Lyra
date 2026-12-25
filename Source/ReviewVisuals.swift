import AVFoundation
import AppKit
import CoreAudio

extension Model {
  // --visuals rules               what has to hold, without sound or pictures
  // --visuals pause               a drum that stops and goes on: how soon the picture lets go and is back, silently
  // --visuals change              one song giving way to the next, as twenty pictures
  // --visuals labels              the label with long and foreign names, the Dock, no visualizer, Overlay
  // --visuals ID --song s.wav --from 20 --len 3 [--glow name]   one visualizer: a picture, its cost, how evenly it moves
  // --visuals hear --song s.wav --aloud   the same song through the real listener and from the file: do the
  //   kicks agree? This can be HEARD on the speakers, so ask whoever sits at the Mac first.
  func checkVisuals(_ what: String, _ out: URL) throws {
    (light, look) = (Lighting(rotate: nil), Look())
    let stage = Stage(false)
    func pretend(_ title: String, _ artist: String, _ why: Hush?, at: Double = 0) {
      (lines, track) = ([], Track(name: title, artist: artist, album: "", source: "Test", time: 0, playing: true))
      (titleScore, hush, hushAt) = (Self.title(track), nil, at)
      hush = why
    }
    func draw(_ s: Double) -> CGImage {
      (reviewTime, reviewClock) = (s, session + 100 + s)
      stage.draw(in: stage)
      return stage.picture()!
    }
    func bytes(_ im: CGImage) -> [UInt8] { [UInt8](im.dataProvider!.data! as Data) }
    // Average difference to another picture, or to black.
    func apart(_ b: [UInt8], _ o: [UInt8]? = nil) -> Double {
      var sum = 0.0, n = 0.0
      for i in stride(from: 1, to: b.count, by: 4 * 37) {
        sum += abs(Double(b[i]) - Double(o?[i] ?? 0))
        n += 1
      }
      return sum / n
    }
    switch what {
    case "rules":
      precondition(Set(visuals.map(\.id)).count == 12 && !visuals.contains { $0.id == 8 })
      let old = try JSONDecoder().decode(Lighting.self, from: Data(#"{"speed":0.5,"vibrancy":1,"brightness":1,"blur":0.5,"opacity":1,"x":0,"y":0,"scale":1,"gaming":false,"favorites":[]}"#.utf8))
      precondition(old.visual == nil && old.hear == nil)
      // Settings: none, one, and one that is not there any more.
      visual = 0
      precondition(visualName == "Off")
      visual = 5
      precondition(visualName == "Gold dust")
      light.visual = 8
      precondition(visual == nil && visualName == "New every song")
      light.visual = nil
      precondition(!hears)
      light.listen = true
      precondition(hears == Hearing.able)
      light.hear = false
      precondition(!hears)
      (light.listen, light.hear) = (nil, nil)
      // A song keeps its visualizer, and the last five don't come back.
      let d = Deck()
      let picks = (0..<200).map { d.deal("song \($0)") }
      precondition(picks.indices.allSatisfy { $0 < 5 || !picks[($0 - 5)..<$0].contains(picks[$0]) })
      precondition((0..<200).allSatisfy { d.deal("song \($0)") == picks[$0] } && Set(picks).count == 12)
      // The title finishes its line before the label takes over, and a known answer needs no title.
      pretend("A", "B", nil)
      precondition(cardEnd == 9)
      for (at, end) in [(0.1, 0.0), (1.5, 4.8), (4.4, 4.8), (6, 8.8)] {
        pretend("A", "B", .instrumental, at: at)
        precondition(cardEnd == end)
      }
      // Words arriving after all end it.
      lines = parse("[00:01.00]one two three")
      precondition(hush == nil)
      // Left alone: it moves, it breathes, and nothing breaks.
      let h = Hearing(), m0 = h.moment(1000, self)
      var pushes = 0, low = 1.0, high = 0.0
      for k in 1...3600 {
        let m = h.moment(1000 + Double(k) / 60, self)
        precondition(m.rhythm.bands.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1.2 } && m.late > -1.001 && m.late <= 0.001)
        (low, high, pushes) = (min(low, m.rhythm.level), max(high, m.rhythm.level), m.rhythm.kickCount)
      }
      precondition(pushes > 10 && pushes < 25 && h.moment(1060, self).time > m0.time + 59)
      // 120 Hz, 30 Hz and a stalled screen see the same time go by.
      for hz in [30.0, 119.88, 47] {
        let h = Hearing(), a = h.moment(50, self).time
        var last = a
        for k in 1...Int(hz * 4) {
          let t = h.moment(50 + Double(k) / hz, self).time
          precondition(abs(t - last - 1 / hz) < 1e-6)
          last = t
        }
        precondition(h.moment(60, self).time - last < 0.1)
      }
      // One takes over from another without a gap, and in the end only one is left.
      let b = Bill()
      let end = CACurrentMediaTime() + 5
      while b.id != 1, CACurrentMediaTime() < end {
        b.want(1, 640, 360, 4000, 10, false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
      }
      precondition(b.id == 1 && b.gone == nil && !b.covers && b.part(10) == 0)
      b.want(1, 640, 360, 4000, 12, false)
      precondition(b.covers && b.part(12) == 1)
      _ = Kit.get(visuals[1], wait: true)
      b.want(2, 640, 360, 4000, 13, false)
      precondition(b.id == 2 && b.gone?.visual.id == 1 && !b.covers)
      b.want(nil, 640, 360, 4000, 13.5, false)
      precondition(b.id == 2 && b.part(13.8) > 0.3)  // finishes first
      b.want(nil, 640, 360, 4000, 15, false)
      precondition(b.id == nil && b.gone?.visual.id == 2)
      b.want(nil, 640, 360, 4000, 17, false)
      precondition(b.gone == nil && b.act == nil)
      // What listening costs the main thread, with noise for sound.
      let ear = Beat(48000), noise = (0..<800).map { _ in Float.random(in: -0.3...0.3) }
      let began = CACurrentMediaTime()
      for k in 0..<2000 {
        ear.hear(noise, Double(k) / 60)
        ear.looks.removeAll(keepingCapacity: true)
      }
      print("RULES PASS, calm pushes a minute:", pushes, String(format: "listening %.3f ms a frame", (CACurrentMediaTime() - began) / 2))
    case "pause":
      // A drum every half second in portions as the Mac hands them over, with a pause in the middle.
      pretend("A", "B", .instrumental)
      func drum(_ t: Double) -> Float {
        let a = t.truncatingRemainder(dividingBy: 0.5)
        return Float(0.02 * sin(t * 2 * .pi * 440) + 0.7 * sin(2 * .pi * (50 * a + 3 * (1 - exp(-a * 40)))) * exp(-a * 14))
      }
      for (portion, behind, name) in [(512, 0.012, "usual"), (4096, 0.03, "big portions"), (480, 0.0, "nothing arrives during the pause")] {
        let h = Hearing()
        h.script = (nil, 0)
        var fed = 0, calm: Double?, full: Double?, first: Double?, half = [Double](), up = false, before = 0.0, frozen = 0, breaths = 0, id = 0
        let quiet = portion == 480 ? nil : Float(0), off = 8.13, on = 14.41
        for f in 0..<Int(20 * 60) {
          let now = 100 + Double(f) / 60, t = now - 100
          while Double(fed + portion) / 48000 + behind <= t {
            let from = Double(fed) / 48000
            // The song itself stands still during the pause.
            let x: [Float?] = (0..<portion).map { let s = from + Double($0) / 48000; return s < off ? drum(s) : s < on ? quiet : drum(s - on + off) }
            fed += portion
            let sound = x.compactMap { $0 }
            if !sound.isEmpty { h.take(sound, 48000, 100 + Double(fed) / 48000) }
          }
          track?.playing = t < off + 0.8 || t > on + 0.8  // the player tells it that late
          let m = h.moment(now, self), new = m.rhythm.kicks.first { !$0.soft }?.id ?? 0
          if f > 0, m.time - before < 0.4 / 60 { frozen += 1 }
          before = m.time
          if t > off, t < on {
            if calm == nil, h.paused > 0 { calm = t - off }
            if t > off + 0.4 { precondition(new == id, name) }  // no beat without music
            breaths = m.rhythm.kicks.filter(\.soft).count
          }
          if t >= on {
            if h.flow == 1, full == nil { full = t - on }
            if new != id, first == nil { first = t - on - 0.37 }  // the next drum
          } else {
            id = new
          }
          if t < 4 || t > off - 0.3 && t < on + 0.3 { up = m.rhythm.kick > 0.5 } else {
            let s = t < off ? t : t - on + off
            if m.rhythm.kick > 0.5, !up { half.append(s.truncatingRemainder(dividingBy: 0.5)) }
            up = m.rhythm.kick > 0.5
          }
        }
        half.sort()
        print(String(format: "PAUSE %@: pause noticed after %.0f ms, %d breaths, %d frozen frames, full speed %.0f ms after the sound is back, first drum caught after %.0f ms, kicks seen after %.0f ms (worst %.0f), %d kicks",
          name, (calm ?? 9) * 1000, breaths, frozen, (full ?? 9) * 1000, (first ?? 9) * 1000, half[half.count / 2] * 1000, half.last! * 1000, half.count))
        precondition(calm! < 0.2 && full! < 0.25 && first! < 0.2 && frozen == 0 && breaths >= 1 && half.count >= 14)
      }
      // Turned down to nothing while the song goes on: after a while it breathes instead of standing still.
      let h = Hearing()
      h.script = (nil, 0)
      var still = 0
      track?.playing = true
      for f in 0..<Int(20 * 60) {
        let t = Double(f) / 60
        h.take((0..<800).map { t < 5 ? drum(t + Double($0) / 48000) : 0 }, 48000, 100 + t)
        let was = h.moment(100 + t - 1e-4, self).time
        if t > 9, h.moment(100 + t, self).time <= was { still += 1 }
      }
      precondition(still == 0)
      print("PAUSE PASS")
    case "change":
      // Words, an instrumental, another one, words again: twenty pictures of how one gives way to the next.
      stage.aim(1280, 720)
      stage.eased = true
      let base = session + 100
      visuals.forEach { _ = Kit.get($0, wait: true) }
      var shots = [CGImage](), steps = [(Double, Double)](), was = [UInt8](), songAt = 0.0
      let words = parse("[00:00.50]We are the first words\n[00:02.50]And here come the second")
      func song(_ n: Int, _ s: Double) {
        songAt = s
        pretend("Song \(n)", "Artist \(n)", nil)
        origin = base + s
      }
      let times = [2, 3.4, 4.2, 5, 6, 7.6, 8.6, 9.5, 11, 13, 14.2, 15, 15.6, 16.4, 18, 19.5, 21, 21.8, 22.6, 24.0]
      for k in 0..<Int(24.1 * 60) {
        let s = Double(k) / 60
        switch k {
        case 0:
          song(1, 0)
          lines = words
        case 180: song(2, 3)
        case 270: quiet(.instrumental); hushAt = 1.5
        case 780: song(3, 13)
        case 840: quiet(.missing); hushAt = 1
        case 1200: song(4, 20)
        case 1260: lines = words
        default: break
        }
        (reviewTime, reviewClock) = (s - songAt, base + s)
        stage.draw(in: stage)
        let im = stage.picture()!, b = bytes(im)
        if !was.isEmpty { steps.append((abs(apart(b) - apart(was)), s)) }
        was = b
        if shots.count < times.count, s >= times[shots.count] { shots.append(im) }
      }
      let c = CGContext(data: nil, width: 5 * 400, height: 4 * 225, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.interpolationQuality = .high
      for (n, im) in shots.enumerated() { c.draw(im, in: CGRect(x: n % 5 * 400, y: (3 - n / 5) * 225, width: 398, height: 223)) }
      try save(c.makeImage()!, out.appendingPathComponent("Change.jpg"))
      let top = steps.sorted { $0.0 > $1.0 }.prefix(4).map { String(format: "%.1f at %.2f s", $0.0, $0.1) }
      print("CHANGE largest brightness steps:", top.joined(separator: ", "))
    case "labels":
      let c = CGContext(data: nil, width: 1920, height: 1620, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.interpolationQuality = .high
      let cases: [(String, String, Hush?, Int?, CGSize, Double)] = [
        ("FE!N", "Travis Scott", .instrumental, 1, .zero, 7),
        ("The Assassination of Jesse James by the Coward Robert Ford, Pt. 2 (Original Motion Picture Soundtrack)", "Nick Cave & Warren Ellis with the Budapest Festival Orchestra and Friends", .missing, 7, .zero, 7),
        ("ديدي", "الشاب خالد", .untimed, 5, .zero, 7), ("夜に駆ける", "YOASOBI", .offline, 9, CGSize(width: 0, height: 150), 7),
        ("Song", "Artist", .instrumental, 0, .zero, 7), ("Song", "Artist", .instrumental, 3, .zero, 17), ("Song", "Artist", nil, 6, .zero, 3),
        ("Song", "Artist", nil, 6, .zero, 13), ("Song", "Artist", .instrumental, 11, .zero, 2),
      ]
      for (n, (title, artist, why, id, dock, at)) in cases.enumerated() {
        let s = Stage(false)
        s.aim(1920, 1080)
        s.covered = dock
        light.visual = id
        pretend(title, artist, why, at: n == 8 ? 1 : 0)
        for t in stride(from: max(0, at - 5), through: at, by: 0.05) {
          (reviewTime, reviewClock) = (t, session + 100 + Double(n) * 60 + t)
          s.draw(in: s)
        }
        c.draw(s.picture()!, in: CGRect(x: n % 3 * 640, y: 1620 - (n / 3 + 1) * 540 + 90, width: 638, height: 359))
      }
      try save(c.makeImage()!, out.appendingPathComponent("Labels.jpg"))
      // Over other windows it says why, then leaves nothing behind.
      let o = Stage(true)
      o.aim(1280, 720)
      pretend("Song", "Artist", .instrumental)
      func alpha(_ t: Double) -> Int {
        (reviewTime, reviewClock) = (t, session + 900 + t)
        o.draw(in: o)
        let b = bytes(o.picture()!)
        return stride(from: 3, to: b.count, by: 4).reduce(0) { $0 + (b[$1] > 2 ? 1 : 0) }
      }
      _ = alpha(0.5)
      let (on, off) = (alpha(4), alpha(12))
      precondition(on > 3000 && off == 0)
      print("LABELS PASS, overlay pixels", on, "then", off)
    case "hear":
      guard CommandLine.arguments.contains("--aloud") else { return print("this plays out loud, ask first and add --aloud") }
      guard let file = option("--song"), #available(macOS 14.4, *) else { return print("which song?") }
      let url = URL(fileURLWithPath: file), sound = try AVAudioPlayer(contentsOf: url)
      sound.volume = 0
      sound.play()
      RunLoop.main.run(until: Date().addingTimeInterval(1))
      let me = ProcessInfo.processInfo.processIdentifier
      let d = CATapDescription(monoMixdownOfProcesses: Tap.sources(me, "studio.lyra.dev"))
      (d.isPrivate, d.muteBehavior) = (true, .muted)
      var mute = AudioObjectID(0)
      guard AudioHardwareCreateProcessTap(d, &mute) == noErr else { return print("could not mute, so nothing is played") }
      defer { AudioHardwareDestroyProcessTap(mute) }
      (rehearsing, light.hear) = (true, true)
      pretend("Song", "Artist", .instrumental)
      track?.pid = me
      track?.app = "studio.lyra.dev"
      sound.currentTime = 0
      sound.volume = 1
      let ears = Hearing()
      var kicks = [Double](), count = 0, late = [Double](), gaps = 0, last = 0.0
      let begin = CACurrentMediaTime(), len = option("--len").flatMap(Double.init) ?? 25
      while CACurrentMediaTime() - begin < len {
        RunLoop.main.run(until: Date().addingTimeInterval(1 / 120))
        let now = CACurrentMediaTime()
        ears.tend(self, now)
        let m = ears.moment(now, self)
        if last > 0, m.time - last > 0.06 || m.time < last - 1e-6 { gaps += 1 }
        last = m.time
        if m.rhythm.kickCount > count, let k = m.rhythm.kicks.first {
          count = m.rhythm.kickCount
          if ears.listening { kicks.append(sound.currentTime - (m.time - k.at)) }
        }
      }
      guard ears.listening else { return print("HEARS NOTHING: this copy has no permission") }
      // The same song straight from the file.
      let reel = Reel(url)!
      var truth = [Double]()
      let own = Beat(reel.rate)
      for k in 1...Int(len * 60) {
        let was = own.kicks.last?.id
        own.hear(reel.read(Double(k) / 60, Int(reel.rate / 60)), Double(k) / 60)
        own.looks.removeAll()
        if let n = own.kicks.last, n.id != was { truth.append(n.at) }
      }
      for k in kicks { if let t = truth.min(by: { abs($0 - k) < abs($1 - k) }), abs(t - k) < 0.15 { late.append(k - t) } }
      late.sort()
      print(String(format: "heard %d kicks, the file has %d, matched %d, seen %.0f ms after the sound (90%% within %.0f ms), jumps %d", kicks.count, truth.count, late.count,
        (late.isEmpty ? 0 : late[late.count / 2]) * 1000, (late.isEmpty ? 0 : late[late.count * 9 / 10]) * 1000, gaps))
    default:
      guard let id = Int(what), visuals.contains(where: { $0.id == id }), let file = option("--song"), let reel = Reel(URL(fileURLWithPath: file)) else { return print("which one?") }
      if let g = option("--glow") {
        let v = g.split(separator: ",").compactMap { Double($0) }
        let c = (0..<4).map { LCH(RGB(v[$0 * 3], v[$0 * 3 + 1], v[$0 * 3 + 2])) }
        tint.cover.glow = c
        (tint.key, tint.start) = (nil, -10)
      }
      let from = option("--from").flatMap(Double.init) ?? 20, len = option("--len").flatMap(Double.init) ?? 2
      light.visual = id
      pretend("Song", "Artist", .instrumental)
      Hearing.shared.script = (reel, session + 100)
      // --pause 5,11: silence from there to there in the recording. How much moves in every half second?
      let hold = (option("--pause") ?? "").split(separator: ",").compactMap { Double($0) }
      stage.aim(1600, 900)
      let fluid = visuals.first { $0.id == id }!.fluid
      // The sound before it, so the listener knows the song; a liquid also needs its past.
      if fluid { for k in 0..<Int(from * 60) { _ = draw(Double(k) / 60) } } else { for k in 0..<Int(from * 60) { _ = Hearing.shared.moment(session + 100 + Double(k) / 60, self) } }
      var costs = [Double](), moves = [Double](), bright = [Double](), was = [UInt8]()
      for k in 0..<Int(len * 60) {
        if hold.count == 2 { let t = from + Double(k) / 60; track?.playing = t < hold[0] + 0.8 || t > hold[1] + 0.8 }
        let im = draw(from + Double(k) / 60)
        if k == 0 { try save(im, out.appendingPathComponent(String(format: "%02d.jpg", id))) }
        costs.append(stage.gpuTime * 1000)
        let b = bytes(im)
        if !was.isEmpty { moves.append(apart(b, was)) }
        was = b
        bright.append(apart(b))
      }
      if hold.count == 2 {
        print(String(format: "%2d moves", id), stride(from: 0, to: moves.count - 29, by: 30).map { String(format: "%.1f", moves[$0..<$0 + 30].reduce(0, +) / 30) }.joined(separator: " "), "| least", String(format: "%.2f", moves.min()!))
      }
      let jump = zip(bright, bright.dropFirst()).map { abs($0 - $1) }.max()!
      let c = costs.sorted(), s = moves.sorted()
      print(String(format: "%2d gpu %.2f ms (95%% %.2f) | brightness %.0f to %.0f, largest step %.2f | movement %.2f, largest %.2f", id, c[c.count / 2], c[c.count * 95 / 100], bright.min()!, bright.max()!, jump, s[s.count / 2], s.last!))
      precondition(bright.max()! > 2 && jump < 8)
    }
  }
}
