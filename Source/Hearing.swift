import AVFoundation
import AppKit
import CoreAudio

// Follows the sound of the song for the visualizers. It comes from the player through a Tap (see
// Listen.swift), or from the file Vega plays itself, and Beat.swift makes sense of it as soon as it is
// there. Without either the picture still moves, slowly and by itself. When the song stops, the picture
// lets go of the beat at once and drifts on, slower, until the first sound takes it back. Nothing is saved, and Vega only listens while a visualizer is on
// the screen.
final class Hearing {
  static let shared = Hearing()
  static let step = 1 / 60.0, depth = 512
  static var able: Bool { if #available(macOS 14.4, *) { return true } else { return false } }
  struct Moment {
    var rhythm = Rhythm(), time = 0.0
    var late: Float = 0  // where the newest row of the past is, in rows; never above zero, it is a little old
    var tick = 0  // how many rows there have been
  }
  // Shared with the audio thread.
  private let lock = NSLock()
  private var beat = Beat(48000), looks = [Glance](), kicks = [Hit](), snares = [Hit]()
  // Everything below belongs to the main thread.
  private var r = Rhythm(), sure = 0.0, time = 0.0, last: Double?, tick = 0, seen = 0.0, target = Glance(), soft = [Double](repeating: 0, count: 48)
  private var fall = [Double](repeating: 0, count: 48), hat = Swell(0.010, 0.11), loudAt = -9.0, usual = 0.1
  private var calmAt = 0.0, dealt = 0, kickID = 0, snareID = 0
  private(set) var flow = 1.0  // how fast time goes by: slower while the song is paused, but it never stands still
  private(set) var paused = 0.0  // for how long, in seconds
  static let rest = 0.85
  private(set) var past = [UInt16](repeating: 0, count: 48 * Hearing.depth)  // newest first
  private var tap: Tap?, source = "", object = [AudioObjectID](), unheard = 0.0, tended = 0.0, again = 0.0, wanted = -9.0, played = 0.0, silent = 0.0
  private var reel: (url: URL, reel: Reel)?, readTo: Double?
  private(set) var deaf = false  // the song plays, but only silence arrives: not allowed yet
  var script: (reel: Reel?, start: Double)?  // checks only: this recording, which began at that moment, or what the check gives to take
  var listening: Bool { tap?.loud == true }

  // From the audio thread, as soon as there is some.
  func take(_ x: [Float], _ rate: Double, _ end: Double) {
    lock.withLock {
      if beat.rate != rate { beat = Beat(rate) }
      beat.hear(x, end)
      looks += beat.looks
      beat.looks.removeAll(keepingCapacity: true)
      (kicks, snares) = (beat.kicks, beat.snares)
      if looks.count > 1000 { looks.removeFirst(300) }  // nobody is looking, or headphones 4 seconds behind
    }
  }
  private static func running(_ o: AudioObjectID) -> Bool {
    guard #available(macOS 14.2, *) else { return false }
    var a = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var on = UInt32(0), size = UInt32(4)
    return AudioObjectGetPropertyData(o, &a, 0, nil, &size, &on) == noErr && on != 0
  }
  // Called a few times a second. Starts and stops listening. A pause is no reason to stop: starting
  // again takes a moment, and the song would go on without the picture. After three minutes it is,
  // because listening keeps the Mac's sound awake.
  func tend(_ m: Model, _ now: Double) {
    let playing = m.track?.playing == true
    guard now - wanted < 1.5, m.hears, m.player == nil, m.rehearsing || !m.testing, let track = m.track else { return hush() }
    if playing { played = now }
    let passed = min(0.5, now - tended)
    tended = now
    if tap != nil, now - played > 180 { return hush() }
    // Paused for long: listen again as soon as the player makes a sound, before it says so itself.
    if !playing, now - played > 180 || tap == nil { guard object.contains(where: Self.running), source.hasPrefix(track.source + " ") else { return } }
    guard tap == nil || playing else { return }
    guard let (pid, app) = m.voice else { return hush() }
    let key = track.source + " \(pid) " + app
    if tap != nil, key == source {
      let end = lock.withLock { looks.last?.at ?? 0 }
      if tap?.loud == true {
        deaf = false
        // The headphones were changed, for example, and nothing comes any more.
        if now - end < 1 || !object.contains(where: Self.running) { silent = now }
        if now - silent > 2 { hush() }
      } else if object.contains(where: Self.running) {
        unheard += passed
        guard unheard > 10 else { return }
        deaf = true
        hush()
        again = now + 20  // perhaps it has been allowed by then
      }
      return
    }
    guard now > again || key != source else { return }
    hush()
    let t = Tap(pid, app) { [weak self] b, host in
      guard let x = b.floatChannelData else { return }
      let n = Int(b.frameLength), hop = b.stride, rate = b.format.sampleRate
      self?.take(hop == 1 ? Array(UnsafeBufferPointer(start: x[0], count: n)) : (0..<n).map { x[0][$0 * hop] }, rate, host + Double(n) / rate)
    }
    (source, object, again, silent, played, unheard) = (key, Tap.sources(pid, app), now + 2, now, now, 0)
    if t.start() { tap = t }
  }
  private func hush() {
    tap?.stop()
    tap = nil
  }
  // The moment that is heard now.
  func moment(_ now: Double, _ m: Model, _ listen: Bool = true) -> Moment {
    if listen { wanted = CACurrentMediaTime() }
    let told = m.track?.playing != false
    var heard = now, real = false, playing: Bool? = told  // nil: the sound itself knows better, and sooner
    if let script {
      (real, playing) = (true, nil)
      if let reel = script.reel { read(reel, script.start, now) }
    } else if let p = m.player {
      playing = p.isPlaying
      if let url = p.url, reel?.url != url { reel = Reel(url).map { (url, $0) } }
      if m.light.wireless != false { heard -= Speaker.delay(now) }
      // A file is known beforehand, so nothing about it has to come late.
      if let reel {
        real = true
        if p.isPlaying { read(reel.reel, now - p.currentTime - 0.02, now) }
      }
    } else if tap?.loud == true {
      (real, playing) = (true, nil)
      if m.light.wireless != false { heard -= Speaker.delay(now) }
    }
    let dt = last.map { clamp(now - $0, 0, 0.1) } ?? Self.step
    last = now
    advance(dt, heard, real, told, playing)
    return Moment(rhythm: r, time: time, late: Float(Double(tick) - time * 60), tick: tick)
  }
  private func read(_ reel: Reel, _ start: Double, _ now: Double) {
    if readTo == nil || now < readTo! - 0.05 || now - readTo! > 0.5 { readTo = now - Self.step }
    let n = Int((now - readTo!) * reel.rate)
    guard n > 0 else { return }
    readTo! += Double(n) / reel.rate
    take(reel.read(readTo! - start, n), reel.rate, readTo!)
  }
  private func advance(_ whole: Double, _ heard: Double, _ sound: Bool, _ told: Bool, _ known: Bool?) {
    // Everything that has reached the ears by now.
    let (new, k, s) = lock.withLock { () -> ([Glance], [Hit], [Hit]) in
      let n = looks.firstIndex { $0.at > heard } ?? looks.count
      let out = Array(looks[..<n])
      if n > 0 { looks.removeFirst(n - (n == looks.count ? 1 : 0)) }
      return (out, kicks, snares)
    }
    var hats = 0.0
    // How long the sound usually takes to get here; it comes in portions.
    if let l = new.last, l.at > seen, heard - seen < 0.3 { usual = max(heard - seen, usual * 0.995) }
    for l in new where l.at > seen {
      (seen, target) = (l.at, l)
      hats += l.hat
      if l.loud { loudAt = l.at }
    }
    // A paused song is silent at once, long before the player says it is paused. The music goes out of
    // the picture then, and it breathes until the first sound is back.
    // A player turned down to nothing is just as silent, but says it plays: then the picture breathes.
    let real = sound && (known != nil || !told || heard - loudAt < 3)
    let moving = known ?? (real ? seen - loudAt < 0.045 && heard - seen < usual * 1.5 + 0.04 : told)
    if !moving, paused == 0 { calmAt = time + 0.4 }
    paused = moving ? 0 : paused + whole
    flow = moving ? min(1, flow + whole / 0.07) : flow + (Self.rest - flow) * (1 - exp(-whole / 0.4))
    let dt = whole * flow, music = real && moving
    guard dt > 0 else { return }
    time += dt
    sure += ((music ? 1 : 0) - sure) * (1 - exp(-whole / (music ? 0.05 : 0.25)))
    func take(_ from: [Hit], _ to: inout [Hit], _ id: inout Int) -> Int {
      var count = 0
      for h in from where h.at <= heard {
        if let i = to.firstIndex(where: { $0.id == h.id && !$0.soft }) {
          to[i].strength = h.strength
        } else if h.id > id, heard - h.at < 0.3 {
          var n = h
          n.at = time - (heard - h.at) - 0.008  // it began a little before it was noticed
          to.insert(n, at: 0)
          count += 1
        }
        id = max(id, h.id)
      }
      if to.count > 8 { to.removeLast(to.count - 8) }
      return count
    }
    if real {
      r.kickCount += take(k, &r.kicks, &kickID)
      r.snareCount += take(s, &r.snares, &snareID)
    }
    // Left alone it breathes: waves across the pitches and a soft push every few seconds.
    let t = time, q = sure
    func calm(_ b: Int) -> Double {
      let x = Double(b)
      return 0.32 * exp(-x / 60) + 0.20 * sin(t * 1.9 + x * 0.31) * sin(t * 0.8 - x * 0.13) + 0.08 * sin(t * 2.6 + x * 0.7)
    }
    if !music, q < 0.5, time > calmAt {
      dealt += 1
      // In a pause they come like light rain, one into the other, so there is no dead moment.
      let rain = paused > 0
      calmAt = time + (rain ? 0.6 + 0.5 * dice(dealt, 1) : 2.8 + 1.7 * dice(dealt, 1))
      r.kicks.insert(Hit(at: time, strength: rain ? 0.28 + 0.24 * dice(dealt, 4) : 0.42, a: dice(dealt, 2), b: dice(dealt, 3), soft: true, id: -dealt), at: 0)
      if r.kicks.count > 8 { r.kicks.removeLast() }
      r.kickCount += 1
    }
    // Two soft steps in a row, so nothing ever starts or stops with a jerk.
    let up = 1 - exp(-whole / (music ? 0.012 : 0.25)), down = 1 - exp(-whole / 0.17), ease = 1 - exp(-whole / 0.012)
    for b in 0..<48 {
      let v = Double(target.bands[b]) * q + calm(b) * (1 - q), was = Double(r.bands[b])
      soft[b] += (v - soft[b]) * (v > soft[b] ? up : down)
      let now = max(0, was + (soft[b] - was) * ease)
      r.bands[b] = Float(now)
      if now >= Double(r.peaks[b]) {
        r.peaks[b] = Float(now)
        fall[b] = 0
      } else {
        fall[b] += 0.9 * dt
        r.peaks[b] = max(Float(now), r.peaks[b] - Float(fall[b] * dt))
      }
    }
    func part(_ a: Int, _ b: Int) -> Double { (a..<b).reduce(0) { $0 + Double(r.bands[$1]) } / Double(b - a) }
    (r.bass, r.mid, r.treble) = (min(1, part(0, 12) * 1.5), min(1, part(14, 30) * 1.7), min(1, part(33, 48) * 2.0))
    r.level += (min(1, part(0, 48) * 1.8) - r.level) * (1 - exp(-dt / 0.25))
    func swell(_ list: [Hit], _ s: Swell) -> Double { Swell.soft(list.reduce(0) { $0 + $1.strength * ($1.soft ? Self.push : s).at(time - $1.at) }) }
    r.kick = swell(r.kicks, Self.kick)
    r.snare = swell(r.snares, Self.snare)
    hat.hit(hats)
    r.hat = hat.step(dt)
    r.clock += dt * (0.18 + 0.35 * (1 - q) + 1.0 * r.level + 0.85 * r.kick)
    while time * 60 >= Double(tick + 1) {
      tick += 1
      past.removeLast(48)
      past.insert(contentsOf: r.bands.map { UInt16(clamp(Double($0)) * 65535) }, at: 0)
    }
  }
  private static let kick = Swell(0.012, 0.32), snare = Swell(0.010, 0.24), push = Swell(0.22, 0.9)
  private func dice(_ n: Int, _ k: Int) -> Double {
    let x = sin(Double(n) * 12.9898 + Double(k) * 78.233) * 43758.5453
    return x - floor(x)
  }
}
extension Model {
  // Whether visualizers may listen to the player. Whoever turned on Vega Sync has already said yes to that.
  var hears: Bool {
    get { Hearing.able && (light.hear ?? (light.listen == true)) }
    set {
      light.hear = newValue
      persist()
      if newValue, !testing { Tap.ask() }
    }
  }
  // Who makes the sound of the song.
  var voice: (Int32, String)? {
    guard let track else { return nil }
    if let pid = track.pid, let app = track.app { return (pid, app) }
    guard let id = ["Spotify": "com.spotify.client", "Music": "com.apple.Music"][track.source],
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    else { return nil }
    return (app.processIdentifier, id)
  }
}
