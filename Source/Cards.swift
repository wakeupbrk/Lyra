import MetalKit
import SwiftUI

// The shelf at the bottom of the window. Every card is the real renderer: it holds a still, and
// plays while the pointer is on it.
enum Show: Hashable {
  case look(String), move(Int), stuff(Int), scene(Int), meet
  func dress(_ s: Stage) {
    (s.way, s.scene, s.stuff, s.verse, s.room) = (nil, nil, nil, nil, .zero)
    (s.settled, s.soak, s.paint) = (false, nil, nil)
    switch self {
    case .look(let id): (s.tile, s.way, s.paint) = (0, direction(id), Model.shared.wears(id))
    case .move(let i):
      s.tile = i
      // The moves made for solid letters are shown in them.
      if bodily.contains(i) { s.stuff = 9 }
    case .stuff(let f): (s.tile, s.stuff, s.verse) = (25, f, Self.word)
    case .scene(let i): (s.tile, s.scene) = (1, i)
    case .meet:
      (s.tile, s.way, s.verse) = (0, Self.welcome, Self.hello)
      s.room = [0, 0.025, 0, 0.475]  // the welcome page has its list down there
      s.cleared = s.room
      s.settled = true
      // It begins when the page opens, its background is liquid, and its name makes a splash.
      s.opened = s.opened ?? CACurrentMediaTime()
      s.soak = 0.95
    }
  }
  static let welcome: Direction = {
    var d = direction("Quicksilver")!
    (d.verse, d.hook) = ([35, 34], [35, 33])
    d.scenes = [37]
    return d
  }()
  // What the welcome page sings, over and over.
  static let hello = Score(
    parse("[00:00.20]<00:00.20>Meet <00:00.90>Vega\n[00:04.00]<00:04.00>Every <00:04.35>song\n[00:05.60]<00:05.60>gets <00:05.90>its <00:06.20>own <00:06.60>look\n[00:08.60]<00:08.60>fast <00:08.95>slow <00:10.30>slow <00:11.60>fast\n[00:13.00]<00:13.00>feel <00:13.35>the <00:13.70>vibe"),
    vibe: .hyped)
  // The picture on the card: a solid look needs one big word, a whole line is too small to see what it is.
  func still(_ s: Stage) {
    dress(s)
    if case .look(let id) = self, finish(direction(id)!.finish).body { s.verse = Self.big }
  }
  static let big = Score(parse("[00:00.00]low\n[00:16.00]low"))
  static let word = Score(parse("[00:00.00]Vega\n[00:16.00]Vega"))
  // The moment the still shows.
  var moment: Double {
    switch self {
    case .move(let s): s == 0 ? 0.9 : 7.08
    case .look: 1.45
    case .stuff: 1.2
    case .scene: 6.62
    case .meet: 2
    }
  }
}
final class Stills: ObservableObject {
  static let shared = Stills()
  @Published private(set) var images = [Show: NSImage]()
  @Published private(set) var round = 0
  private var made = [Show: Int](), queue = [Show](), stage: Stage?
  // Colours or the background changed: whatever is on the shelf asks again.
  func age() { round += 1 }
  // The window is closed: they are drawn again when it opens.
  func rest() { if queue.isEmpty { (images, made) = ([:], [:]) } }
  func want(_ s: Show) {
    guard made[s] != round, !queue.contains(s) else { return }
    queue.append(s)
    if queue.count == 1 { DispatchQueue.main.async { self.next() } }
  }
  private func next() {
    guard let s = queue.first else { return }
    let stage = self.stage ?? Stage(false, tile: 0)
    if self.stage == nil {
      stage.aim(336, 208)
      self.stage = stage
    }
    s.still(stage)
    let m = Model.shared
    let old = (m.reviewTime, m.reviewClock)
    m.reviewTime = s.moment
    m.reviewClock = CACurrentMediaTime()
    stage.draw(in: stage)
    (m.reviewTime, m.reviewClock) = old
    if let im = stage.picture() { images[s] = NSImage(cgImage: im, size: NSSize(width: 168, height: 104)) }
    made[s] = round
    queue.removeFirst()
    if queue.isEmpty { self.stage = nil } else { DispatchQueue.main.async { self.next() } }
  }
}
struct Playing: NSViewRepresentable {
  let show: Show
  func makeNSView(context: Context) -> Stage {
    let s = Stage(false, tile: 0)
    show.dress(s)
    return s
  }
  func updateNSView(_ view: Stage, context: Context) { show.dress(view) }
}
// One card. What is on it, its name, and whether it is the one in use.
struct Card<Face: View>: View {
  let name: String, note: String, on: Bool
  var wide = 132.0
  let pick: () -> Void
  @ViewBuilder let face: (Bool) -> Face
  @State private var over = false
  var body: some View {
    Button(action: pick) {
      VStack(alignment: .leading, spacing: 7) {
        ZStack {
          Color.black
          face(over)
        }.frame(width: wide, height: 82).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(
              on ? AnyShapeStyle(Skin.paper) : AnyShapeStyle(Color.white.opacity(0.12)), lineWidth: on ? 2 : 1))
          .shadow(color: .black.opacity(over ? 0.5 : 0), radius: 10, y: 5)
        Text(name).font(Skin.ui(12, on ? .semibold : .medium)).foregroundStyle(on ? Skin.paper : Skin.paper.opacity(0.66))
          .lineLimit(1).frame(width: wide, alignment: .leading).padding(.leading, 2)
      }.contentShape(Rectangle())
    }.buttonStyle(Sink()).onHover { over = $0 }
      .scaleEffect(over ? 1.035 : 1).animation(.spring(duration: 0.28, bounce: 0.3), value: over)
      .animation(.easeOut(duration: 0.18), value: on)
      .help(note).accessibilityElement(children: .combine).accessibilityLabel(name).accessibilityHint(note)
      .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
  }
}
struct Sink: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(duration: 0.22), value: configuration.isPressed)
  }
}
struct Live: View {
  @ObservedObject var stills = Stills.shared
  let show: Show
  let over: Bool
  var body: some View {
    ZStack {
      if let im = stills.images[show] { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) }
      if over { Playing(show: show).transition(.opacity) }
    }.animation(.easeOut(duration: 0.18), value: over)
      .task(id: stills.round) { stills.want(show) }
  }
}
// "Auto" cards: the song decides.
struct SongFace: View {
  var symbol = "sparkle"
  let line: String
  @ObservedObject var m = Model.shared
  var body: some View {
    ZStack {
      LinearGradient(
        colors: m.target.dropFirst().map { Color($0) }, startPoint: .bottomLeading, endPoint: .topTrailing)
      Color.black.opacity(0.34)
      VStack(spacing: 6) {
        Image(systemName: symbol).font(.system(size: 17, weight: .bold))
        Text(line).font(Skin.ui(11, .semibold)).multilineTextAlignment(.center)
      }.foregroundStyle(.white).padding(6)
    }
  }
}
enum Aisle: Int, CaseIterable {
  case looks, moves, speeds, fonts, stuffs, colors, scenes, quiet
  var name: String { ["Looks", "Motion", "Velocity", "Fonts", "Materials", "Colors", "Backgrounds", "Visualizers"][rawValue] }
  static func open(_ l: Level) -> [Aisle] { l == .basic ? [.looks, .colors, .scenes, .quiet] : allCases }
}
struct Strip: View {
  @ObservedObject var m = Model.shared
  let aisle: Aisle
  var loved = false
  private func heart(_ i: Int, _ over: Bool) -> some View {
    let on = m.light.favorites.contains(i)
    return Group {
      if over || on {
        Button {
          if !m.light.favorites.insert(i).inserted { m.light.favorites.remove(i) }
          m.persist()
        } label: {
          Image(systemName: on ? "heart.fill" : "heart").font(.system(size: 10, weight: .bold))
            .foregroundStyle(on ? Skin.coral : .white).frame(width: 24, height: 24)
            .background(Circle().fill(.black.opacity(0.55)))
        }.buttonStyle(.plain).padding(6).accessibilityLabel(on ? "Remove favorite" : "Favorite")
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
  }
  private var chosen: AnyHashable? {
    switch aisle {
    case .looks: m.directed && m.look.direction != nil ? AnyHashable(m.look.direction!) : nil
    case .moves: AnyHashable(m.look.style)
    case .speeds: m.look.velocity.map { AnyHashable($0) }
    case .fonts: AnyHashable(m.look.font)
    case .stuffs: m.look.finish.map { AnyHashable($0) }
    case .colors: m.look.theme.map { AnyHashable($0) }
    case .scenes: m.rotating ? nil : AnyHashable(m.light.scene)
    case .quiet: m.visual.map { AnyHashable($0) }
    }
  }
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 12) { cards }.padding(.horizontal, 16).padding(.vertical, 6)
      }.frame(height: 116)
        .mask(
          HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 16)
          })
        .onAppear { if let c = chosen { proxy.scrollTo(c, anchor: .center) } }
        .onChange(of: chosen) { if let c = chosen { withAnimation(.spring(duration: 0.45)) { proxy.scrollTo(c, anchor: .center) } } }
    }
  }
  @ViewBuilder private var cards: some View {
    switch aisle {
    case .looks:
      Card(name: "Auto", note: "Every song gets a look that suits it", on: m.directed && m.look.direction == nil, pick: { m.pick(nil) }) { _ in
        SongFace(line: m.track == nil ? "Follows the song" : m.direction.id)
      }
      ForEach(directions, id: \.id) { d in
        Card(name: d.id, note: d.note, on: m.directed && m.look.direction == d.id, pick: { m.pick(d.id) }) { over in
          Live(show: .look(d.id), over: over)
        }.id(AnyHashable(d.id))
      }
    case .moves:
      ForEach(m.shownStyles.filter { !loved || m.light.favorites.contains($0) }, id: \.self) { i in
        Card(name: i == 0 ? "Auto" : styles[i], note: styleNotes[i], on: m.look.style == i, pick: { m.look.style = i }) { over in
          Live(show: .move(i), over: over)
          heart(i, over)
        }.id(AnyHashable(i))
      }
    case .speeds:
      Card(name: "Auto", note: "The vibe of the song decides", on: m.look.velocity == nil, pick: { m.pick(velocity: nil) }) { over in
        SpeedFace(curve: m.look.velocity == nil ? m.graph : Velocity.auto(m.vibe, m.score.feel.drive), over: over)
      }
      ForEach(Velocity.all, id: \.name) { v in
        Card(name: v.name, note: v.note, on: m.look.velocity == v.name, pick: { m.pick(velocity: v.name) }) { over in
          SpeedFace(curve: v.curve, over: over)
        }.id(AnyHashable(v.name))
      }
      if m.level == .pro || m.look.velocity == Velocity.own {
        Card(name: Velocity.own, note: "Draw your own graph", on: m.look.velocity == Velocity.own, pick: { m.pick(velocity: Velocity.own) }) { over in
          SpeedFace(curve: Curve(m.look.curve) ?? m.graph, over: over)
        }.id(AnyHashable(Velocity.own))
      }
    case .fonts:
      ForEach(faces, id: \.0) { f in
        Card(name: f.1, note: f.2, on: m.look.font == f.0, wide: 118, pick: { m.look.font = f.0 }) { _ in
          if f.0 == directorsCut { SongFace(symbol: "textformat", line: "Follows the look") } else { Letters(font: f.0) }
        }.id(AnyHashable(f.0))
      }
    case .stuffs:
      Card(name: "Auto", note: "Whatever the look asks for", on: m.look.finish == nil, pick: { m.look.finish = nil }) { _ in
        SongFace(symbol: "circle.hexagongrid", line: "Follows the look")
      }
      ForEach(finishes.indices, id: \.self) { i in
        Card(name: finishes[i].name, note: finishes[i].note, on: m.look.finish == i, pick: { m.look.finish = i }) { over in
          Live(show: .stuff(i), over: over)
        }.id(AnyHashable(i))
      }
    case .colors: LyricColors(part: .strip)
    case .scenes:
      Card(name: "Auto", note: "Follows the look and the song", on: m.rotating, pick: { m.rotate(true) }) { _ in
        SongFace(symbol: "photo.on.rectangle", line: "New every song")
      }
      ForEach(m.shownScenes, id: \.self) { i in
        Card(name: scenes[i].name, note: scenes[i].note, on: !m.rotating && m.light.scene == i, pick: { m.choose(i) }) { over in
          Live(show: .scene(i), over: over)
        }.id(AnyHashable(i))
      }
    case .quiet:
      Card(name: "Auto", note: "A new one for every song without words", on: m.visual == nil, pick: { m.visual = nil }) { _ in
        SongFace(symbol: "waveform", line: "New every song")
      }
      Card(name: "Off", note: "Only the background", on: m.visual == 0, pick: { m.visual = 0 }) { _ in
        Image(systemName: "circle.slash").font(.system(size: 18, weight: .semibold)).foregroundStyle(Skin.mute)
      }
      if m.level != .basic {
        ForEach(visuals, id: \.id) { v in
          Card(name: v.name, note: v.note, on: m.visual == v.id, pick: { m.choose(visual: v.id) }) { _ in
            if let im = VisualSwatch.stills[v.id] { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) }
          }.id(AnyHashable(v.id))
        }
      }
    }
  }
  // Id, name and note of every face on offer.
  private var faces: [(String, String, String)] {
    [
      (directorsCut, "Auto", "Whatever the look asks for"), (wildMix, wildMix, "Ten faces, a new one for every line"),
      (boldMix, boldMix, "Seven heavy ones"), ("", m.fontLabel(""), "The house face"),
    ] + displayFamilies.map { ($0, m.fontLabel($0), cuts[$0]?.flex == nil ? "" : "Stretches with the music") }
  }
}
// A face, showing itself.
struct Letters: View {
  @ObservedObject var m = Model.shared
  let font: String
  var body: some View {
    let i = m.tone.inks
    ZStack {
      LinearGradient(colors: [Color(m.target[0]), Color(m.target[1]).opacity(0.55)], startPoint: .top, endPoint: .bottom)
      Color.black.opacity(0.25)
      if font == wildMix || font == boldMix {
        let some = Array((font == wildMix ? wildFaces : boldFaces).prefix(4))
        HStack(alignment: .firstTextBaseline, spacing: 1) {
          ForEach(some.indices, id: \.self) { k in
            Text(Array(["V", "e", "g", "a"])[k]).font(Font(displayFace(some[k], 34) as CTFont)).foregroundStyle(Color(k % 2 == 0 ? i.main : i.second))
          }
        }
      } else {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
          Text("V").foregroundStyle(Color(i.main))
          Text("ega").foregroundStyle(Color(i.second))
        }.font(Font(displayFace(font, 36) as CTFont)).lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 8)
      }
    }
  }
}
