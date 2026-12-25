import AVFoundation
import CoreAudio
import QuartzCore
import Speech

// Lyric files can be a second off for everybody, and a video can start anywhere. So Vega can listen
// to the song itself for a moment: it takes the browser's sound, Apple's speech recognition on this
// Mac says when which word is sung, and Align.swift finds out how far the lyrics are off.
// The sound is never saved and never leaves the Mac, and listening stops as soon as the answer is clear.
final class Listener {
  enum State: Equatable { case off, listening, done, unsure, silent, language(String) }
  private(set) var state = State.off
  private var tap: Tap?, ears: AnyObject?
  private var starts = [(at: Double, start: Double)]()  // when the song would have begun, over time
  private var heard = [Sung](), sung = [Sung](), began = 0.0, first: Double?
  // The last answer and when the first one came. It gets better as more is sung, in two steps.
  private var told: (move: Double, at: Double, rough: Bool)?
  var current: () -> Double = { 0 }  // how much later the words come at the moment
  var found: (Double) -> Void = { _ in }, changed: () -> Void = {}
  static var able: Bool { if #available(macOS 26, *) { return SpeechTranscriber.isAvailable } else { return false } }

  private func become(_ s: State) {
    guard s != state else { return }
    state = s
    changed()
  }
  func stop(_ s: State = .off) {
    tap?.stop()
    tap = nil
    if #available(macOS 26, *) { (ears as? Ears)?.stop() }
    ears = nil
    (heard, starts, first, told) = ([], [], nil, nil)
    become(s)
  }
  func start(_ pid: Int32, _ app: String, _ words: [Sung], _ language: String, _ now: Double) {
    stop()
    guard #available(macOS 26, *) else { return }
    (sung, began) = (words, now)
    become(.listening)
    let e = Ears()
    ears = e
    e.word = { [weak self, weak e] from, to, w in
      DispatchQueue.main.async { if let self, let e, self.ears === e { self.hear(from, to, w) } }
    }
    Task { @MainActor [weak self] in
      let ready = await e.prepare(language)
      guard let self, self.ears === e else { return }
      guard ready else { return self.stop(.language(language)) }
      let t = Tap(pid, app) { [weak e] in e?.take($0, $1) }
      guard t.start() else { return self.stop(.silent) }
      self.tap = t
    }
  }
  // The player's own idea of where it is, a few times a second.
  func follow(_ position: Double, _ now: Double) {
    guard state == .listening else { return }
    let s = now - position
    if let last = starts.last, abs(last.start - s) > 0.4 {
      // A jump: what was heard before it is somewhere else, and so is what recognition still hands over.
      (heard, told, first, began) = ([], nil, nil, now)
    }
    if starts.last.map({ abs($0.start - s) > 0.02 }) ?? true { starts.append((now, s)) }
    // Allowed or not, macOS hands over a tap. Without permission everything in it is silence.
    if let tap, tap.loud == false, now - began > 12 { return stop(.silent) }
    if let told {
      if now - told.at > 40 { stop(.done) }
    } else if now - (first ?? began + 90) > 75 {
      stop(.unsure)
    }
  }
  private func hear(_ from: Double, _ to: Double, _ word: String) {
    guard state == .listening, from > began, let s = starts.last(where: { $0.at <= to + 0.2 }) ?? starts.first,
      let w = Sung(from - s.start, to: to - s.start, word) else { return }
    if first == nil { first = to }
    heard.append(w)
    guard let f = fit(heard, sung), sure(f, now: current()) else { return }
    let now = CACurrentMediaTime()
    guard let last = told else {
      told = (f.move, now, !solid(f))
      return found(f.move)
    }
    let over = now - last.at > 25 || f.words > 45
    guard over || last.rough && solid(f) else { return }
    if abs(f.move - last.move) > 0.08 { found(f.move) }
    told = (f.move, last.at, false)
    if over { stop(.done) }
  }
}
// What one program plays, whatever else is playing.
final class Tap {
  private var tap = AudioObjectID(0), device = AudioObjectID(0), io: AudioDeviceIOProcID?
  private let pid: Int32, app: String, out: (AVAudioPCMBuffer, Double) -> Void
  private let queue = DispatchQueue(label: "lyra.listen", qos: .userInitiated)
  private(set) var loud = false
  init(_ pid: Int32, _ app: String, _ out: @escaping (AVAudioPCMBuffer, Double) -> Void) {
    (self.pid, self.app, self.out) = (pid, app, out)
  }
  private static func at(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
  }
  private static func text(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> String {
    var a = at(s), size = UInt32(MemoryLayout<CFString?>.size), v: Unmanaged<CFString>?
    return AudioObjectGetPropertyData(o, &a, 0, nil, &size, &v) == noErr ? v?.takeRetainedValue() as String? ?? "" : ""
  }
  // Safari plays through a helper that Now Playing names, Chrome through one that carries its name.
  static func sources(_ pid: Int32, _ app: String) -> [AudioObjectID] {
    var a = at(kAudioHardwarePropertyTranslatePIDToProcessObject), p = pid, own = AudioObjectID(0)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 4, &p, &size, &own)
    var b = at(kAudioHardwarePropertyProcessObjectList), bytes = UInt32(0)
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &b, 0, nil, &bytes)
    var all = [AudioObjectID](repeating: 0, count: Int(bytes) / 4)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &b, 0, nil, &bytes, &all)
    var use = own == 0 ? [] : [own]
    use += all.filter { $0 != 0 && $0 != own && text($0, kAudioProcessPropertyBundleID).hasPrefix(app) }
    return use
  }
  // Makes macOS ask for its permission now, while the reason is on the screen, not in the next song.
  private static var asking: Tap?
  static func ask() {
    let t = Tap(0, "") { _, _ in }
    guard t.start() else { return }
    asking = t
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { asking = nil }
  }
  func start() -> Bool {
    guard #available(macOS 14.4, *) else { return false }
    let from = Self.sources(pid, app)
    guard !from.isEmpty else { return false }
    let d = CATapDescription(monoMixdownOfProcesses: from)
    d.name = "Vega"
    d.isPrivate = true
    d.muteBehavior = .unmuted
    guard AudioHardwareCreateProcessTap(d, &tap) == noErr else { return false }
    var a = Self.at(kAudioTapPropertyFormat), f = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    let set: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Vega", kAudioAggregateDeviceUIDKey: "studio.lyra.vega.listen." + UUID().uuidString,
      kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true] as [String: Any]],
    ]
    guard AudioObjectGetPropertyData(tap, &a, 0, nil, &size, &f) == noErr, let format = AVAudioFormat(streamDescription: &f),
      AudioHardwareCreateAggregateDevice(set as CFDictionary, &device) == noErr,
      AudioDeviceCreateIOProcIDWithBlock(&io, device, queue, { [weak self] _, input, time, _, _ in
        guard let self, let b = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: input, deallocator: nil), b.frameLength > 0,
          let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: b.frameLength), let x = b.floatChannelData, let y = copy.floatChannelData
        else { return }
        copy.frameLength = b.frameLength
        let n = Int(b.frameLength) * b.stride
        y[0].update(from: x[0], count: n)
        if !self.loud { self.loud = (0..<n).contains { abs(x[0][$0]) > 0.0005 } }
        let host = AVAudioTime.seconds(forHostTime: time.pointee.mHostTime)  // the clock of CACurrentMediaTime
        self.out(copy, host)
      }) == noErr, AudioDeviceStart(device, io) == noErr
    else {
      stop()
      return false
    }
    return true
  }
  func stop() {
    if device != 0 {
      if let io {
        AudioDeviceStop(device, io)
        AudioDeviceDestroyIOProcID(device, io)
      }
      AudioHardwareDestroyAggregateDevice(device)
    }
    if tap != 0, #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tap) }
    (tap, device, io) = (0, 0, nil)
  }
  deinit { stop() }
}
@available(macOS 26, *)
final class Ears {
  var word: (Double, Double, String) -> Void = { _, _, _ in }
  private var analyzer: SpeechAnalyzer?, feed: AsyncStream<AnalyzerInput>.Continuation?
  private var format: AVAudioFormat?, converter: AVAudioConverter?, jobs = [Task<Void, Never>]()
  private let lock = NSLock()
  private var marks = [(sound: Double, clock: Double)](), fed = 0.0

  // Only languages macOS already has. False when this one is missing.
  func prepare(_ language: String) async -> Bool {
    guard let l = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) else { return false }
    let t = SpeechTranscriber(locale: l, transcriptionOptions: [], reportingOptions: [.fastResults], attributeOptions: [.audioTimeRange])
    if await !AssetInventory.reservedLocales.contains(l) {
      for old in await AssetInventory.reservedLocales { _ = await AssetInventory.release(reservedLocale: old) }
      _ = try? await AssetInventory.reserve(locale: l)
    }
    guard await AssetInventory.status(forModules: [t]) == .installed,
      let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
    else { return false }
    let a = SpeechAnalyzer(modules: [t])
    let (stream, c) = AsyncStream<AnalyzerInput>.makeStream()
    jobs.append(Task { [weak self] in
      do {
        for try await r in t.results {
          for run in r.text.runs {
            guard let x = run.audioTimeRange, let self else { continue }
            let from = self.clock(x.start.seconds)
            for w in String(r.text[run.range].characters).split(separator: " ") { self.word(from, from + x.duration.seconds, String(w)) }
          }
        }
      } catch {}
    })
    guard (try? await a.start(inputSequence: stream)) != nil else { return false }
    lock.withLock { (analyzer, format, feed) = (a, f, c) }
    return true
  }
  private func clock(_ sound: Double) -> Double {
    lock.withLock { marks.last { $0.sound <= sound + 0.001 }.map { $0.clock + sound - $0.sound } ?? sound }
  }
  func take(_ b: AVAudioPCMBuffer, _ clock: Double) {
    guard let format, let feed else { return }
    if converter == nil { converter = AVAudioConverter(from: b.format, to: format) }
    guard let converter, let out = AVAudioPCMBuffer(
      pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * format.sampleRate / b.format.sampleRate) + 32) else { return }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      given = true
      return b
    }
    guard out.frameLength > 0 else { return }
    lock.withLock {
      marks.append((fed, clock))
      if marks.count > 20000 { marks.removeFirst(5000) }
      fed += Double(out.frameLength) / format.sampleRate
    }
    feed.yield(AnalyzerInput(buffer: out))
  }
  func stop() {
    feed?.finish()
    let a = analyzer
    Task { await a?.cancelAndFinishNow() }
    jobs.forEach { $0.cancel() }
    jobs = []
  }
}
