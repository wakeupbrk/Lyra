import AVFoundation
import Accelerate

// What a visualizer needs to know about the music, worked out from sound as it arrives. It only ever
// looks back, never ahead, so a recording and a live song give the same picture.
struct Hit {
  var at: Double, strength: Double, a: Double, b: Double
  var soft = false  // not from the music: a slow push of the calm picture
  var id = 0
}
struct Rhythm {
  var bands = [Float](repeating: 0, count: 48), peaks = [Float](repeating: 0, count: 48)  // low to high
  var bass = 0.0, mid = 0.0, treble = 0.0, level = 0.0
  var kick = 0.0, snare = 0.0, hat = 0.0
  var clock = 0.0  // runs faster when the song does, nearly stands still in silence
  var kicks = [Hit](), snares = [Hit](), kickCount = 0, snareCount = 0  // newest first
}
// An impulse that swells instead of flashing: up within three frames, down over a third of a second.
struct Swell {
  let rise: Double, fall: Double, peak: Double
  private var up = 0.0, down = 0.0
  init(_ rise: Double, _ fall: Double) {
    (self.rise, self.fall) = (rise, fall)
    peak = pow(rise / fall, rise / (fall - rise)) - pow(rise / fall, fall / (fall - rise))
  }
  func at(_ age: Double) -> Double { age <= 0 ? 0 : (exp(-age / fall) - exp(-age / rise)) / peak }
  mutating func hit(_ s: Double) { up += s; down += s }
  mutating func step(_ dt: Double) -> Double {
    up *= exp(-dt / rise)
    down *= exp(-dt / fall)
    return Self.soft(max(0, down - up) / peak)
  }
  static func soft(_ x: Double) -> Double { 1 - exp(-x * 1.15) }
}
// How the sound was at one moment.
struct Glance {
  var at = 0.0, bands = [Float](repeating: 0, count: 48)
  var hat = 0.0  // how much the highest notes just rose
  var loud = false  // false for silence as a paused player makes it, not for a quiet part of a song
}
// Finds the beat. It looks 250 times a second, through a window that leans on the newest sound, and says
// "kick" about 20 ms after one begins. The numbers in Ear were chosen by trying them on real songs.
final class Beat {
  static let size = 2048
  // Whether a part of the spectrum just jumped, compared with how it usually does in this song.
  private struct Ear {
    let floor: Double, sigma: Double, gap: Double, share: Double
    private var past = [Double](repeating: 0, count: 450), n = 0, sum = 0.0, squares = 0.0, usual = 0.2, last = -9.0, armed = true
    init(_ floor: Double, _ sigma: Double, _ gap: Double, _ share: Double) { (self.floor, self.sigma, self.gap, self.share) = (floor, sigma, gap, share) }
    // new: something was hit. more: the last hit turns out to be stronger.
    mutating func hear(_ rise: Double, _ t: Double, _ dt: Double) -> (new: Bool, more: Bool) {
      let k = Double(max(1, min(n, past.count))), mean = sum / k, spread = max(0, squares / k - mean * mean).squareRoot()
      usual *= exp(-dt / 5)
      let need = max(floor, mean + sigma * spread, usual * share)
      if rise < need * 0.6 { armed = true }
      let new = armed && n > 60 && rise > need && t - last > gap
      if new { (last, armed) = (t, false) }
      let fresh = t - last < 0.05
      if fresh { usual = max(usual, rise) }
      let old = past[n % past.count]
      past[n % past.count] = rise
      n += 1
      sum += rise - old
      squares += rise * rise - old * old
      return (new, fresh && !new)
    }
  }
  let rate: Double
  private let hop: Int, dt: Double, dft: vDSP.FFT<DSPSplitComplex>, window: [Float], edges: [Double]
  private var ring = [Float](repeating: 0, count: Beat.size), rest = [Float](), loudest = -30.0, time = 0.0
  private var lows = [Double](repeating: 0, count: 16), highs = [Double](repeating: 0, count: 16), airs = 0.0, n = 0
  private var kick = Ear(0.15, 0.50, 0.12, 0.38), snare = Ear(0.09, 1.9, 0.20, 0.25)
  private var kickRise = 0.0, snareRise = 0.0, id = 0, seed: UInt64 = 88172645463325252, noisy = 0

  // What came of the sound since this was last emptied.
  var looks = [Glance](), kicks = [Hit](), snares = [Hit]()

  init(_ rate: Double) {
    self.rate = rate
    hop = Int(rate / 250)
    dt = Double(hop) / rate
    dft = vDSP.FFT(log2n: 11, radix: .radix2, ofType: DSPSplitComplex.self)!
    window = (0..<Beat.size).map { Float(0.5 - 0.5 * cos(Double.pi * Double($0) / Double(Beat.size / 2))) }
    edges = (0...48).map { 36 * pow(14000 / 36, Double($0) / 48) }
  }
  private func dice() -> Double {
    seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
    return Double(seed % 100000) / 100000
  }
  // The newest sound, any amount of it. end: when the last of it was played.
  func hear(_ x: [Float], _ end: Double) {
    rest += x
    var from = 0
    while rest.count - from >= hop {
      let piece = rest[from..<from + hop]
      from += hop
      ring.removeFirst(hop)
      ring += piece
      look(end - Double(rest.count - from) / rate, piece.contains { abs($0) > 0.00002 })
    }
    rest.removeFirst(from)
  }
  private func look(_ at: Double, _ loud: Bool) {
    let n = Beat.size
    time += dt
    noisy = loud ? 0 : noisy + 1
    // After a silence as long as the window there is nothing to work out.
    var power = [Float](repeating: 0, count: n / 2)
    if noisy < 512 {
      let shaped = vDSP.multiply(ring, window)
      var re = power, im = power
      re.withUnsafeMutableBufferPointer { r in
        im.withUnsafeMutableBufferPointer { i in
          var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
          shaped.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(n / 2)) }
          dft.forward(input: split, output: &split)
          vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(n / 2))
        }
      }
    }
    power[0] = 0
    let bin = rate / Double(n), scale = 1 / Double(n * n) * 4
    // Bands, tilted so hats count as much as the bass does.
    var level = [Double](repeating: 0, count: 48), top = -90.0
    for b in 0..<48 {
      let lo = edges[b] / bin, hi = edges[b + 1] / bin
      var sum = 0.0
      if hi - lo < 1 {  // narrower than the analysis: read between the bins
        let c = (lo + hi) / 2, k = Int(c), f = c - Double(k)
        sum = Double(power[k]) * (1 - f) + Double(power[min(k + 1, n / 2 - 1)]) * f
      } else {
        for k in Int(lo.rounded())..<max(Int(lo.rounded()) + 1, min(n / 2, Int(hi.rounded()))) { sum += Double(power[k]) }
      }
      level[b] = 10 * log10(sum * scale + 1e-9) + 2.6 * max(0, log2(edges[b] / 60))
      top = max(top, level[b])
    }
    // Quiet songs move as much as loud ones, but a quiet part of a song stays quieter. A pause changes nothing.
    if noisy < 25 { loudest = max(-52, top > loudest ? loudest + (top - loudest) * (1 - exp(-dt / 0.12)) : loudest - 1.1 * dt) }
    let raw = level.map { min(1, max(0, ($0 - loudest + 38) / 38)) }, strong = raw.map { pow($0, 1.6) }
    func mean(_ r: Range<Int>) -> Double { r.reduce(0) { $0 + strong[$1] } / Double(r.count) }
    let low = (mean(0..<13) + 0.75 * mean(0..<7) + 0.3 * mean(7..<16) + 0.05 * mean(26..<42)) / 2.1, high = mean(26..<42), air = mean(38..<48)
    let k = self.n
    let lowRise = k > 10 ? max(0, low - lows[(k - 10) & 15]) : 0, highRise = k > 9 ? max(0, high - highs[(k - 9) & 15]) : 0
    (lows[k & 15], highs[k & 15]) = (low, high)
    self.n += 1
    let a = kick.hear(lowRise, time, dt), b = snare.hear(highRise, time, dt)
    if a.new {
      id += 1
      kickRise = 0
      kicks.append(Hit(at: at, strength: 0, a: dice(), b: dice(), id: id))
    }
    if b.new {
      id += 1
      snareRise = 0
      snares.append(Hit(at: at, strength: 0, a: dice(), b: dice(), id: id))
    }
    // The first look at a hit sees only its beginning, so for a moment it may still grow.
    if a.new || a.more, let i = kicks.indices.last {
      kickRise = max(kickRise, lowRise)
      kicks[i].strength = min(1, 0.35 + kickRise * 1.9)
    }
    if b.new || b.more, let i = snares.indices.last {
      snareRise = max(snareRise, highRise)
      snares[i].strength = min(1, 0.3 + snareRise * 1.8)
    }
    if kicks.count > 32 { kicks.removeFirst(16) }
    if snares.count > 32 { snares.removeFirst(16) }
    var l = Glance(at: at, hat: max(0, air - airs) * 1.6, loud: loud)
    airs = air
    for b in 0..<48 { l.bands[b] = Float(pow((raw[max(0, b - 1)] + 2 * raw[b] + raw[min(47, b + 1)]) / 4, 1.7)) }
    looks.append(l)
  }
}
// A song from a file, read along while it plays.
final class Reel {
  private let file: AVAudioFile, buffer: AVAudioPCMBuffer
  let rate: Double
  init?(_ url: URL) {
    guard let f = try? AVAudioFile(forReading: url), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 8192)
    else { return nil }
    (file, buffer, rate) = (f, b, f.processingFormat.sampleRate)
  }
  func read(_ end: Double, _ n: Int) -> [Float] {
    var out = [Float](repeating: 0, count: n)
    let want = Int(end * rate) - n
    guard want >= 0, want + n <= file.length, n <= buffer.frameCapacity else { return out }
    if abs(Int(file.framePosition) - want) > Int(rate * 0.03) { file.framePosition = AVAudioFramePosition(want) }
    buffer.frameLength = 0
    guard (try? file.read(into: buffer, frameCount: AVAudioFrameCount(n))) != nil, let d = buffer.floatChannelData else { return out }
    let channels = Int(buffer.format.channelCount)
    for c in 0..<channels { for i in 0..<Int(buffer.frameLength) { out[i] += d[c][i] / Float(channels) } }
    return out
  }
}
