import CoreAudio
import Foundation
import QuartzCore

// How far behind the player the sound is. Over a cable that is a few milliseconds, but wireless
// headphones and AirPlay hold on to it for a moment, and words that don't wait come too early.
enum Speaker {
  private static var last = 0.0, asked = -9.0
  // Seconds, or 0 for anything wired.
  static func delay(_ now: Double) -> Double {
    if now - asked > 2 {
      asked = now
      last = measure()
    }
    return last
  }
  private static func number<T>(
    _ object: AudioObjectID, _ what: AudioObjectPropertySelector, _ none: T,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeOutput
  ) -> T {
    var at = AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var value = none
    var size = UInt32(MemoryLayout<T>.size)
    let ok = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &at, 0, nil, &size, $0) }
    return ok == noErr ? value : none
  }
  static func wireless(_ transport: UInt32) -> Bool {
    [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeAirPlay]
      .contains(transport)
  }
  private static func measure() -> Double {
    let any = kAudioObjectPropertyScopeGlobal
    let device = number(
      AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0), any)
    guard device != 0, wireless(number(device, kAudioDevicePropertyTransportType, UInt32(0), any)) else { return 0 }
    let rate = number(device, kAudioDevicePropertyNominalSampleRate, 0.0, any)
    guard rate > 0 else { return 0 }
    var frames = number(device, kAudioDevicePropertyLatency, UInt32(0))
    frames += number(device, kAudioDevicePropertySafetyOffset, UInt32(0))
    frames += number(device, kAudioDevicePropertyBufferFrameSize, UInt32(0), any)
    frames += number(number(device, kAudioDevicePropertyStreams, AudioObjectID(0)), kAudioStreamPropertyLatency, UInt32(0), any)
    return clamp(Double(frames) / rate, 0, 2.5)
  }
}
extension Track {
  // A video starts at another moment than the album version, so it has a correction of its own.
  var timing: String { source == "YouTube" ? uri ?? id : id }
}
extension Model {
  // How much later than the player says the words should come: the sound's own delay, and whatever
  // was set by hand for this song.
  var wait: Double {
    guard let track else { return 0 }
    let player = ["Spotify", "Music"].contains(track.source) && light.wireless != false
    // Lyra listens before the sound goes out, so what it found needs the same delay.
    let delay = (player || learned != nil && light.wireless != false) ? Speaker.delay(CACurrentMediaTime()) : 0
    return delay + nudge + drift(CACurrentMediaTime())
  }
  // The first line is being sung at this moment. Pressing a button takes a little while.
  func startNow() {
    guard let first = lines.first(where: { !$0.words.isEmpty }) else { return }
    let heard = (player?.currentTime ?? head.time(CACurrentMediaTime())) - 0.2
    nudge = heard - first.t - (wait - nudge)
  }
  // Remembered for each song. Files from different people start a little early or late.
  var nudge: Double {
    get { track.flatMap { light.nudges?[$0.timing] } ?? learned ?? 0 }
    set {
      guard let id = track?.timing else { return }
      var all = light.nudges ?? [:]
      all[id] = abs(newValue) < 0.025 && learned == nil ? nil : newValue
      if all.count > 400, let old = all.keys.first(where: { $0 != id }) { all[old] = nil }
      light.nudges = all.isEmpty ? nil : all
    }
  }
}
// Lining the words up by ear, see Listen.swift. What was set by hand always wins over it.
extension Model {
  var listens: Bool {
    get { light.listen ?? false }
    set {
      light.listen = newValue ? true : nil
      persist()
      (earFor, quiet) = (nil, false)
      if !newValue { ear.stop() }
    }
  }
  // Other lyrics for the same video are off by something else.
  var earKey: String? {
    guard let track, track.source == "YouTube", let first = lines.first(where: { !$0.words.isEmpty }) else { return nil }
    return track.timing + "#\(lines.count)-\(Int((first.t * 100).rounded()))"
  }
  var learned: Double? { listens ? earKey.flatMap { light.ears?[$0] } : nil }
  func drift(_ now: Double) -> Double {
    guard let g = glide, now - g.at < 0.7 else { return 0 }
    return g.from * (1 - (now - g.at) / 0.7)
  }
  func learn(_ move: Double?) {
    guard let key = earKey, let id = track?.timing else { return }
    let before = nudge, now = CACurrentMediaTime()
    if let move, let old = learned, abs(old - move) < 0.08 { return }
    var all = light.ears ?? [:]
    all[key] = move
    if move == nil { light.nudges?[id] = nil }
    if all.count > 600, let old = all.keys.first(where: { $0 != key }) { all[old] = nil }
    light.ears = all.isEmpty ? nil : all
    // A small step slides, a large one is a jump anyway.
    glide = abs(before - nudge) < 1.5 ? (before - nudge, now) : nil
    persist()
  }
  // The button: whatever was found or set by hand is forgotten and Lyra listens anew.
  func listenAgain() {
    ear.stop()
    learn(nil)
    (earFor, quiet) = (nil, false)
  }
  func overhear() {
    let now = CACurrentMediaTime(), at = head.time(now)
    guard listens, rehearsing || !testing && mode != 0, Listener.able, !preview, player == nil, let track, track.playing, track.rate == 1, let pid = track.pid,
      let app = track.app, let key = earKey
    else {
      if ear.state == .listening { ear.stop() }
      if track?.playing != true { earFor = nil }
      return
    }
    // Browsers are up to half a second wrong about where they are, by another amount after every pause
    // and jump, and they notice late that a video was stuck. So then it takes another moment of
    // listening, with the last answer in use until there is a new one.
    let start = now - at
    if abs(start - earStart) > 0.4, ear.state != .listening, ear.state != .silent { earFor = nil }
    earStart = start
    if earFor != key {
      ear.stop()
      ear.current = { [weak self] in self?.nudge ?? 0 }
      ear.found = { [weak self] in self?.learn($0) }
      ear.changed = { [weak self] in
        guard let self else { return }
        if self.ear.state == .silent { (self.quiet, self.earAgain) = (true, CACurrentMediaTime() + 15) }
        if self.ear.state == .done { self.quiet = false }
        self.objectWillChange.send()
      }
      earFor = key
      guard light.nudges?[track.timing] == nil else { return }
      ear.start(pid, app, score.words.compactMap { Sung($0.time, $0.text) }, score.language, now)
    } else if ear.state == .silent, now > earAgain {
      earFor = nil  // perhaps it has been allowed by now
    } else if ear.state == .listening {
      if light.nudges?[track.timing] != nil { ear.stop() } else { ear.follow(at, now) }
    }
  }
  var earNote: String {
    guard let track, track.source == "YouTube", earKey != nil else { return "" }
    if light.nudges?[track.timing] != nil { return "This song keeps the timing you set by hand." }
    if learned != nil { return "Lined up by ear." }
    let tongue = Locale(identifier: "en").localizedString(forIdentifier: score.language) ?? "this language"
    switch ear.state {
    case _ where quiet:
      return "Lyra hears nothing yet. Allow it under System Audio Recording Only in System Settings."
    case .listening: return "Listening…"
    case .unsure: return "The words were not clear enough, so nothing was moved."
    case .language: return "macOS has no speech recognition for \(tongue) on this Mac, so nothing was moved."
    default: return ""
    }
  }
}
