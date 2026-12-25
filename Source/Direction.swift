import Foundation

// A direction is a whole music video in one word: typefaces, a material, moves and backgrounds that
// were chosen for each other. Every song gets the one that suits it, and the chorus is staged with
// its louder half. The id is what settings keep, for life.
struct Direction: Equatable {
  let id: String, note: String
  var faces: [String]  // the first carries the verses, the last the chorus
  var pair: (String, String)  // the large and the small face of Duet
  var finish: Int, loud: Int  // material of the verses and of the chorus
  var scenes: [Int]  // backdrop ids
  var verse: [Int], hook: [Int]  // moves
  var heat: ClosedRange<Double>  // songs it suits: 0 a lullaby, 1 a drop
  static func == (a: Direction, b: Direction) -> Bool { a.id == b.id }
}
let directorsCut = "Director"  // as a font: whatever the direction asks for
let directions = [
  Direction(id: "Balloon", note: "Shiny foil letters, blown up as they are sung.", faces: ["Bagel", "Flex", "Bagel"], pair: ("Shrikhand", "Bagel"),
    finish: 8, loud: 8, scenes: [36, 35, 19, 1, 39], verse: [33, 34, 9, 28, 32], hook: [33, 35, 25, 31], heat: 0.35...1),
  Direction(id: "Quicksilver", note: "A liquid mirror that pours from word to word.", faces: ["Flex"], pair: ("Editorial Italic", "Flex"),
    finish: 9, loud: 9, scenes: [18, 39, 19, 36, 1, 34, 33], verse: [34, 26, 33, 27, 14], hook: [35, 25, 34, 31], heat: 0.25...0.9),
  Direction(id: "Jelly", note: "Soft, see-through sweets that wobble.", faces: ["Bagel", "Flex", "Bagel"], pair: ("Shrikhand", "Bagel"),
    finish: 10, loud: 10, scenes: [35, 34, 1, 21, 36], verse: [33, 32, 34, 9, 28], hook: [33, 25, 35, 26], heat: 0.2...0.75),
  Direction(id: "Ice", note: "Blocks of clear ice, with the light broken inside.", faces: ["Flex", "Gasoek"], pair: ("Fraunces Italic", "Flex"),
    finish: 11, loud: 11, scenes: [3, 14, 35, 20, 13], verse: [35, 33, 34, 27, 25], hook: [35, 25, 33, 31], heat: 0.1...0.7),
  Direction(id: "Throne", note: "Blackletter in solid metal, turning in the light.", faces: ["Gotisch"], pair: ("Gotisch", "Bricolage"),
    finish: 9, loud: 9, scenes: [39, 6, 18, 13], verse: [35, 28, 33, 34, 14], hook: [35, 5, 33, 13], heat: 0.45...1),
  Direction(id: "Mercury", note: "Liquid chrome. Words melt into each other.", faces: ["Flex"], pair: ("Editorial Italic", "Flex"),
    finish: 2, loud: 2, scenes: [18, 39, 1, 36, 19, 34, 33], verse: [26, 25, 27, 32, 14], hook: [31, 25, 26, 5], heat: 0.25...0.85),
  Direction(id: "Poster", note: "Huge flat type that fills the wall.", faces: ["Flex", "Gasoek", "Flex"], pair: ("Fraunces Italic", "Flex"),
    finish: 1, loud: 0, scenes: [36, 12, 7, 10], verse: [25, 13, 12, 28, 32], hook: [31, 25, 5, 24], heat: 0.5...1),
  Direction(id: "Velvet", note: "Heavy satin and a slanted serif.", faces: ["Editorial Italic", "Editorial"], pair: ("Editorial Italic", "Instrument Italic"),
    finish: 1, loud: 5, scenes: [1, 34, 39, 12, 33], verse: [28, 30, 14, 27], hook: [28, 13, 27, 29], heat: 0...0.45),
  Direction(id: "Glasshouse", note: "Clear, thick letters bending the light.", faces: ["Swell", "Flex"], pair: ("Fraunces Italic", "Swell"),
    finish: 3, loud: 3, scenes: [35, 3, 14, 13, 20], verse: [27, 32, 25, 28, 11], hook: [25, 31, 26, 29], heat: 0.2...0.7),
  Direction(id: "Nightdrive", note: "Glowing words lighting up a wet road.", faces: ["Flex Italic", "Flex"], pair: ("Snell", "Flex Italic"),
    finish: 4, loud: 4, scenes: [14, 37, 33, 20, 18, 39], verse: [29, 32, 7, 28, 27], hook: [31, 25, 5, 29], heat: 0.35...0.9),
  Direction(id: "Magma", note: "Letters hot from the furnace.", faces: ["Flex", "Gasoek", "Flex"], pair: ("Shrikhand", "Flex"),
    finish: 7, loud: 7, scenes: [13, 37, 6, 36], verse: [25, 32, 3, 13, 12], hook: [31, 5, 25, 24], heat: 0.6...1),
  Direction(id: "Magazine", note: "Two typefaces on a page, beautifully set.", faces: ["Playfair Italic", "Editorial", "Flex"], pair: ("Playfair Italic", "Flex"),
    finish: 1, loud: 5, scenes: [34, 12, 10, 7, 1], verse: [28, 12, 30, 13], hook: [28, 25, 13, 29], heat: 0.15...0.6),
  Direction(id: "Pearl", note: "Inflated letters with every color in them.", faces: ["Bagel", "Shrikhand", "Flex"], pair: ("Shrikhand", "Swell"),
    finish: 6, loud: 6, scenes: [36, 35, 19, 1, 21], verse: [9, 32, 28, 1, 26], hook: [31, 25, 26, 10], heat: 0.25...0.75),
  Direction(id: "Cathedral", note: "Blackletter cast in metal.", faces: ["Gotisch"], pair: ("Gotisch", "Bricolage"),
    finish: 2, loud: 2, scenes: [39, 6, 15, 18, 13], verse: [13, 28, 3, 12, 14], hook: [5, 13, 24, 11], heat: 0.5...1),
  Direction(id: "Dream", note: "Soft light, far away and weightless.", faces: ["Fraunces Italic", "Editorial Italic"], pair: ("Fraunces Italic", "Instrument Italic"),
    finish: 4, loud: 6, scenes: [34, 15, 33, 35, 21, 14], verse: [27, 30, 14, 28], hook: [27, 29, 28, 16], heat: 0...0.4),
  Direction(id: "Sketch", note: "Written by hand, straight on the wall.", faces: ["Sedgwick", "Bricolage"], pair: ("Sedgwick", "Bricolage"),
    finish: 0, loud: 5, scenes: [6, 10, 7, 12, 33], verse: [28, 18, 12, 30], hook: [13, 9, 28, 24], heat: 0.3...0.85),
  Direction(id: "Pigment", note: "Colors running through every letter.", faces: ["Syne", "Fraunces", "Flex"], pair: ("Fraunces Italic", "Syne"),
    finish: 5, loud: 5, scenes: [6, 36, 20, 21, 19], verse: [29, 28, 13, 32, 14], hook: [25, 31, 13, 29], heat: 0.2...0.75),
  Direction(id: "Meltdown", note: "Letters that lose their shape.", faces: ["Climate", "Flex"], pair: ("Climate", "Flex"),
    finish: 5, loud: 2, scenes: [19, 37, 36, 13, 6], verse: [26, 13, 28, 9], hook: [26, 25, 5, 31], heat: 0.4...0.9),
]
func direction(_ id: String?) -> Direction? { directions.first { $0.id == id } }

// Hands every song its direction: one that suits it, and none of the last ones again.
final class Director {
  private var dealt = [String: String](), recent = [String]()
  func deal(_ song: String, _ drive: Double?, _ vibe: Vibe? = nil) -> Direction {
    // Until the words are here nobody knows what the song is like, so nothing is settled yet.
    let key = song + (drive == nil ? "?" : "") + (vibe?.name ?? "")
    if let old = dealt[key], let d = direction(old) { return d }
    let seed = song.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) }
    func cost(_ d: Direction) -> Double {
      let n = directions.firstIndex(of: d)!
      let off = drive.map { max(d.heat.lowerBound - $0, $0 - d.heat.upperBound, 0) } ?? 0
      let seen = recent.suffix(5).lastIndex(of: d.id).map { Double($0 - recent.suffix(5).startIndex + 1) * 0.6 } ?? 0
      let suits = vibe.map { $0.directions.contains(d.id) ? 0 : 2.5 } ?? 0
      // The solid ones come up a little more often, and the first song of all gets one.
      let star = finish(d.finish).body ? (recent.isEmpty ? 1.0 : 0.3) : 0
      return off * (vibe == nil ? 4 : 1) + suits + seen + dice(Int(seed % 9973), n + 5) - star
    }
    let pick = directions.min { cost($0) < cost($1) }!
    dealt[key] = pick.id
    if drive != nil { recent.append(pick.id) }
    return pick
  }
}
extension Model {
  // What this song is staged as: the direction somebody chose, or the one it was dealt.
  var direction: Direction {
    if let pinned = Vega.direction(look.direction) { return pinned }
    if reeling, let d = Vega.direction(Showreel.all[act].look) { return d }
    guard let track, !preview else { return vibe.flatMap { v in Vega.direction(v.directions[0]) } ?? directions[0] }
    return director.deal(track.id, score.words.isEmpty ? nil : score.feel.drive, vibe)
  }
  // The backgrounds a look can have, as places in the list: those that also feel like the vibe.
  func suited(_ d: Direction) -> [Int] {
    let fit = vibe.map { v in d.scenes.filter(v.scenes.contains) } ?? d.scenes
    return (fit.isEmpty ? d.scenes : fit).compactMap { id in scenes.firstIndex { $0.id == id } }
  }
  // The words have arrived, or it is clear that there are none: now the background can follow.
  func staged() {
    guard rotating, let track, track.music != false else { return }
    let d = direction
    let seed = track.id.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
    let pool = suited(d)
    guard !pool.isEmpty, !pool.contains(light.scene) || stagedFor != track.id + d.id else { return }
    stagedFor = track.id + d.id
    let next = pool[seed % pool.count]
    if next != light.scene {
      scenery.gentle = true
      light.scene = next
    }
  }
  // Choosing one by hand hands everything over to it.
  func pick(_ id: String?) {
    look.direction = id
    look.style = 0
    look.font = directorsCut
    look.finish = nil
    light.rotate = true
    if track == nil || score.words.isEmpty, let k = suited(direction).first { light.scene = k }
    stagedFor = ""
    staged()
    persist()
  }
  // Whether everything is in the director's hands.
  var directed: Bool { look.style == 0 && look.font == directorsCut && look.finish == nil && rotating }
}
