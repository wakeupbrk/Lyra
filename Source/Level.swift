import SwiftUI

// How much of Lyra is on show. A level only hides controls: whatever was set at a higher one keeps
// applying, so moving between them never changes how the lyrics look.
enum Level: Int, CaseIterable {
  case basic, medium, pro
  var name: String { ["Basic", "Medium", "Pro"][rawValue] }
  var note: String {
    [
      "The essentials, hand-picked.", "Every style, color and background.",
      "Every control there is.",
    ][rawValue]
  }
}
extension Model {
  var level: Level {
    get { Level(rawValue: light.level ?? 0) ?? .basic }
    set {
      light.level = newValue.rawValue
      persist()
    }
  }
  // What the pickers offer. A choice made at a higher level is always among them.
  var shownStyles: [Int] {
    level == .basic
      ? moves.filter { [0, 1, 3, 5, 12, 13, 14, 17].contains($0) || $0 == look.style }
      : moves
  }
  var shownScenes: [Int] {
    level == .basic
      ? scenes.indices.filter { scenes[$0].basic || $0 == light.scene && !rotating }
      : Array(scenes.indices)
  }
  var shownThemes: [Theme] {
    let few = ["Ember", "Sunset", "Gold", "Evergreen", "Lagoon", "Cobalt", "Violet", "Bone"]
    return level == .basic ? themes.filter { few.contains($0.name) || $0.name == look.theme } : themes
  }
}
struct LevelPicker: View {
  @ObservedObject var m = Model.shared
  var tall: CGFloat = 36
  var fill = true
  var body: some View {
    Segments(items: Level.allCases.map(\.name), picked: m.level.rawValue, tall: tall, fill: fill) {
      m.level = Level(rawValue: $0) ?? .basic
    }.accessibilityElement(children: .contain).accessibilityLabel("Settings level").help(m.level.note)
  }
}
