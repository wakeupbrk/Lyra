import QuartzCore

// Before any music plays the Studio shows what it can do: one short video after the other, each with a
// look, colours and a background of its own. Whoever picks something by hand gets the sample verse with that.
struct Showreel {
  let look: String, theme: String?, scene: Int, score: Score
  init(_ look: String, _ theme: String?, _ scene: Int, _ words: String) {
    (self.look, self.theme, self.scene) = (look, theme, scene)
    let at = [0.95, 3.05, 5.25]
    score = Score(parse(words.split(separator: "|").enumerated().map { String(format: "[00:%05.2f]%@", at[$0.offset], String($0.element)) }.joined(separator: "\n")))
  }
  static let length = 7.4
  static let all = [
    Showreel("Balloon", nil, 36, "Music you can touch|Blown up with every word|Let it fly"),
    Showreel("Quicksilver", "Glacier", 18, "Pour it like mercury|Liquid in the light|Let it fall"),
    Showreel("Nightdrive", "Violet", 14, "Drive until the morning|Neon on the rain|Burn out slow"),
    Showreel("Ice", "Lagoon", 3, "Hold your breath|Frozen in the chorus|Watch it break"),
    Showreel("Throne", "Gold", 39, "Heavy is the gold|Kings don't say goodbye|Down it goes"),
    Showreel("Jelly", "Citrus", 35, "Shake it like summer|Sweet and see through|Jump for it"),
    Showreel("Poster", "Taxi", 12, "Say it out loud|Bigger than the wall|Cut it up"),
    Showreel("Magma", "Ember", 13, "Too hot to hold|Glowing from inside|Up in smoke"),
    Showreel("Pearl", "Candy", 19, "Every color in it|Oil on the water|Watch it shine"),
  ]
}
extension Showreel {
  // Without a song there is no cover to take colours from, so every look wears the ones that suit it.
  static let colors = [
    "Quicksilver": "Glacier", "Jelly": "Citrus", "Ice": "Lagoon", "Throne": "Gold", "Mercury": "Cobalt", "Poster": "Taxi",
    "Velvet": "Cherry", "Glasshouse": "Evergreen", "Nightdrive": "Violet", "Magazine": "Signal", "Pearl": "Candy",
    "Cathedral": "Bone", "Dream": "Midnight", "Sketch": "Sunset", "Pigment": "Cobalt", "Meltdown": "Copper",
  ]
}
extension Model {
  // The colours of a look while nothing plays. Colours chosen by hand, a vibe and a song's cover come first.
  func wears(_ look: String) -> Tone? {
    guard showreel, track == nil, vibe == nil, theme == nil, !customInk else { return nil }
    return Showreel.colors[look].flatMap { n in themes.first { $0.name == n } }?.tone
  }
  var reeling: Bool { showreel && track == nil && look.direction == nil && vibe == nil && directed }
  // Which act is on. A wallpaper without music doesn't change by itself, and neither does a picture that is
  // drawn on a clock of its own.
  var act: Int { mode == 0 && reviewClock == nil ? max(0, Int((CACurrentMediaTime() - origin) / Showreel.length)) % Showreel.all.count : onstage }
  var actTime: Double { (CACurrentMediaTime() - origin).truncatingRemainder(dividingBy: Showreel.length) }
  // Looks and colours follow the clock by themselves; the background and the controls are told.
  func reel() {
    guard reeling, reviewClock == nil, Clipper.shared.progress == nil, onstage != act else { return }  // a clip being saved keeps its look
    onstage = act
    if rotating, let k = scenes.firstIndex(where: { $0.id == Showreel.all[onstage].scene }) {
      scenery.gentle = true
      light.scene = k
    }
  }
}
