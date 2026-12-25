import Foundation
extension Model {
  // The vibe that is on: chosen by hand, or read from the song.
  var vibe: Vibe? { wished ?? (track == nil || preview ? nil : heardVibe) }
  // By hand for every song, or for just this one.
  var wished: Vibe? { look.vibe.flatMap(Vibe.init) ?? kept }
  var kept: Vibe? { preview ? nil : track.flatMap { light.vibes?[$0.timing] }.flatMap(Vibe.init) }
  // The vibe chosen now belongs to this song from here on, and the others go back to Auto.
  func keepVibe() {
    guard let v = look.vibe, let id = track?.timing, !preview else { return }
    light.vibes = (light.vibes ?? [:]).merging([id: v]) { $1 }
    set(nil)
  }
  func set(_ v: Vibe?) {
    // Auto once more gives up what was kept for this song.
    if v == nil, look.vibe == nil, let id = track?.timing { light.vibes?[id] = nil }
    look.vibe = v?.rawValue
    demoScore = Score(demo, vibe: v, curve: look.graph)
    if !lines.isEmpty { lines = Array(lines) }
    stagedFor = ""
    staged()
    if rotating, track == nil || score.words.isEmpty, let k = suited(direction).first { light.scene = k }
    persist()
  }
}
extension Tone {
  // The album's colours, leaning towards the vibe.
  func leaning(_ v: Vibe?) -> Tone {
    guard let v else { return self }
    let l = v.lean
    func bend(_ c: RGB, _ much: Double) -> RGB {
      var k = LCH(c)
      let far = turnBetween(k.h, l.hue)
      k.h += far * l.pull * min(1, 60 / max(20, abs(far)) + 0.3) * much
      k.c *= 1 + (l.chroma - 1) * much
      k.l = clamp(k.l + l.light * much, 0, 0.97)
      return k.rgb
    }
    // Yellow on its way to blue gets stuck in khaki, which no word looks good in. It turns pale instead, like moonlight.
    func clean(_ c: RGB) -> RGB {
      var k = LCH(c)
      func fade(_ x: Double, _ a: Double, _ b: Double) -> Double { clamp((x - a) / (b - a)) }
      let mud = fade(abs(turnBetween(k.h, 112)), 42, 24) * fade(k.c, 0.155, 0.12) * fade(k.l, 0.88, 0.80) * fade(k.c, 0.02, 0.045)
      k.l += (0.91 - k.l) * mud
      k.c += (0.04 - k.c) * mud
      return k.rgb
    }
    var t = self
    t.inks = Inks(main: clean(bend(inks.main, 1)), second: clean(bend(inks.second, 1)), card: bend(inks.card, 0.5), paper: inks.paper)
    t.glow = glow.map { SIMD3<Float>(bend(RGB($0), 1)) }
    return t
  }
}
