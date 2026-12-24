import AVFoundation
import SwiftUI

let modes = ["Studio", "Overlay", "Cinema", "Wallpaper"]
enum Skin {
  static let paper = Color(red: 0.961, green: 0.957, blue: 0.937)
  static let mute = Color(red: 0.62, green: 0.61, blue: 0.59)
  static let red = Color(red: 0.831, green: 0.184, blue: 0.133)
  static let coral = Color(red: 0.937, green: 0.373, blue: 0.361)
  static let panel = Color(white: 0.055)
  static let raised = Color(white: 0.11)
  static let line = Color.white.opacity(0.09)
  private static func has(_ family: String) -> Bool {
    !(NSFontManager.shared.availableMembers(ofFontFamily: family) ?? []).isEmpty
  }
  private static let text = ["Inter", "Inter Variable"].first(where: has)
  private static let display = ["TASA Orbiter", "TASA Orbiter Variable"].first(where: has)
  static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    text.map { .custom($0, fixedSize: size).weight(weight) } ?? .system(size: size, weight: weight)
  }
  static func head(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
    display.map { .custom($0, fixedSize: size).weight(weight) }
      ?? .system(size: size, weight: weight)
  }
}
struct Headline: View {
  let plain: String, hot: String, size: CGFloat
  var body: some View {
    Text("\(Text(plain))\(Text(hot).foregroundStyle(Skin.coral))\(Text("."))")
      .font(Skin.head(size)).tracking(-size * 0.042).foregroundStyle(Skin.paper)
  }
}
struct Pill: ButtonStyle {
  var hot = false
  @State private var over = false
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(Skin.ui(12, .semibold)).lineLimit(1).fixedSize()
      .padding(.horizontal, 15).frame(height: 34)
      .foregroundStyle(hot ? .white : Skin.paper)
      .background(
        Capsule().fill(hot ? Skin.red.opacity(over ? 0.86 : 1) : Color.white.opacity(over ? 0.14 : 0.08)))
      .opacity(enabled ? 1 : 0.4)
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(duration: 0.22), value: configuration.isPressed)
      .animation(.easeOut(duration: 0.15), value: over)
      .onHover { over = $0 }
  }
}
// One capsule that slides between choices.
struct Segments: View {
  let items: [String]
  let picked: Int
  var tall: CGFloat = 38
  var fill = false
  let choose: (Int) -> Void
  @Namespace private var space
  var body: some View {
    HStack(spacing: 0) {
      ForEach(items.indices, id: \.self) { i in
        Button {
          choose(i)
        } label: {
          Text(items[i]).font(Skin.ui(12.5, i == picked ? .semibold : .regular))
            .lineLimit(1).fixedSize()
            .foregroundStyle(i == picked ? Skin.paper : Skin.mute)
            .padding(.horizontal, fill ? 4 : 17).frame(maxWidth: fill ? .infinity : nil)
            .frame(height: tall - 8)
            .background {
              if i == picked {
                Capsule().fill(Color.white.opacity(0.16)).matchedGeometryEffect(
                  id: "pick", in: space)
              }
            }.contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(i == picked ? .isSelected : [])
      }
    }.padding(4).background(Capsule().fill(Skin.raised))
      .animation(.spring(duration: 0.34, bounce: 0.18), value: picked)
  }
}
struct Dial: View {
  let name: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  var show: (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }
  @State private var over = false
  var body: some View {
    let part = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    VStack(spacing: 7) {
      HStack(alignment: .firstTextBaseline) {
        Text(name).font(Skin.ui(12)).foregroundStyle(Skin.mute)
        Spacer()
        Text(show(value)).font(Skin.ui(13, .medium)).monospacedDigit().foregroundStyle(Skin.paper)
      }
      GeometryReader { g in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.white.opacity(0.13)).frame(height: 4)
          Capsule().fill(Skin.paper).frame(width: max(4, g.size.width * part), height: 4)
          Circle().fill(Skin.paper).frame(width: 14, height: 14).scaleEffect(over ? 1.15 : 1)
            .offset(x: (g.size.width - 14) * part)
        }.frame(height: 18).contentShape(Rectangle()).gesture(
          DragGesture(minimumDistance: 0).onChanged { e in
            value =
              range.lowerBound + clamp((e.location.x - 7) / max(1, g.size.width - 14))
              * (range.upperBound - range.lowerBound)
          })
      }.frame(height: 18).onHover { over = $0 }.animation(.easeOut(duration: 0.12), value: over)
    }.accessibilityElement().accessibilityLabel(name).accessibilityValue(show(value))
      .accessibilityAdjustableAction { d in
        let step = (range.upperBound - range.lowerBound) / 50
        value = min(range.upperBound, max(range.lowerBound, value + (d == .increment ? step : -step)))
      }
  }
}
// Every tile is the real renderer. It holds a still and plays when hovered or chosen.
final class Shelf: ObservableObject {
  static let shared = Shelf()
  @Published var stills = [Int: NSImage]()
  private var running = false
  private var again = false
  func refresh() {
    if running {
      again = true
      return
    }
    running = true
    next(0, Stage(false, tile: 0))
  }
  private func next(_ i: Int, _ stage: Stage) {
    guard moves.indices.contains(i) else {
      running = false
      if again {
        again = false
        refresh()
      }
      return
    }
    if stage.offline == nil { stage.aim(352, 212) }
    let s = moves[i]
    stage.tile = s
    let m = Model.shared
    let old = (m.reviewTime, m.reviewClock)
    m.reviewTime = s == 13 || s == 18 ? 7.45 : s == 0 ? 0.9 : 6.62
    m.reviewClock = CACurrentMediaTime()
    stage.draw(in: stage)
    (m.reviewTime, m.reviewClock) = old
    if let im = stage.picture() {
      stills[s] = NSImage(cgImage: im, size: NSSize(width: 176, height: 106))
    }
    DispatchQueue.main.async { self.next(i + 1, stage) }
  }
}
struct Tile: View {
  @ObservedObject var m = Model.shared
  @ObservedObject var shelf = Shelf.shared
  let i: Int
  @State private var over = false
  var body: some View {
    let on = m.look.style == i
    let loved = m.light.favorites.contains(i)
    VStack(alignment: .leading, spacing: 8) {
      ZStack {
        Color.black
        if let im = shelf.stills[i] { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) }
        if over { TileView(style: i).transition(.opacity) }
      }.frame(width: 164, height: 98).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(
            on ? Skin.coral : Skin.line, lineWidth: on ? 2 : 1))
        .overlay(alignment: .topTrailing) {
          if m.level != .basic, over || loved {
            Button {
              if !m.light.favorites.insert(i).inserted { m.light.favorites.remove(i) }
              m.persist()
            } label: {
              Image(systemName: loved ? "heart.fill" : "heart").font(.system(size: 11, weight: .bold))
                .foregroundStyle(loved ? Skin.coral : .white).frame(width: 26, height: 26)
                .background(Circle().fill(.black.opacity(0.55)))
            }.buttonStyle(.plain).padding(6).accessibilityLabel(loved ? "Remove favorite" : "Favorite")
          }
        }
      Text(styles[i]).font(Skin.ui(12.5, on ? .semibold : .medium)).foregroundStyle(
        on ? Skin.paper : Skin.mute
      ).padding(.leading, 3)
    }.scaleEffect(over ? 1.03 : 1).animation(.spring(duration: 0.3, bounce: 0.3), value: over)
      .animation(.easeOut(duration: 0.18), value: on)
      .contentShape(Rectangle()).onHover { over = $0 }.onTapGesture { m.look.style = i }
      .help(styleNotes[i]).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
      .accessibilityAction { m.look.style = i }
  }
}
struct Studio: View {
  @ObservedObject var m = Model.shared
  @ObservedObject var pack = FontPack.shared
  @State var panel = 0
  @State var starred = false
  @State var advanced = false
  func eyebrow(_ s: String) -> some View {
    Text(s.uppercased()).font(Skin.ui(10.5, .semibold)).tracking(1.1).foregroundStyle(Skin.mute)
  }
  func rule() -> some View { Rectangle().fill(Skin.line).frame(height: 1) }

  var top: some View {
    HStack(spacing: 14) {
      RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Skin.paper).frame(
        width: 30, height: 30
      ).overlay(
        Image(systemName: "quote.closing").font(.system(size: 13, weight: .black)).foregroundStyle(
          Skin.red))
      Text("Lyra").font(Skin.ui(17, .semibold)).tracking(-0.5).foregroundStyle(Skin.paper)
      LevelPicker(tall: 34, fill: false).padding(.leading, 8)
      Spacer()
      if m.mode != 0 {
        Button("Stop   ⌃⌥⌘L") { m.show(0) }.buttonStyle(Pill(hot: true)).transition(
          .move(edge: .trailing).combined(with: .opacity))
      }
      Segments(items: modes, picked: m.mode) { m.toggleOutput($0) }
    }.padding(.leading, 84).padding(.trailing, 20).frame(height: 62)
      .animation(.spring(duration: 0.35), value: m.mode)
  }
  var playing: some View {
    HStack(spacing: 13) {
      Group {
        if let art = m.coverImage {
          Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
        } else {
          ZStack {
            Skin.raised
            Image(systemName: "music.note").foregroundStyle(Skin.mute)
          }
        }
      }.frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      VStack(alignment: .leading, spacing: 3) {
        Text(m.track?.name ?? "Play something").font(Skin.ui(14, .semibold)).tracking(-0.2)
          .foregroundStyle(Skin.paper).lineLimit(1)
        Text([m.track?.artist, m.status].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
          .font(Skin.ui(12)).foregroundStyle(Skin.mute).lineLimit(1)
      }
      Spacer(minLength: 12)
      if m.track != nil {
        if m.lines.isEmpty && (!m.online || !m.track!.known) {
          Button("Find lyrics") { m.load(asked: true) }.buttonStyle(Pill(hot: true)).help(
            "Sends this track's title, artist, album and length to LRCLIB")
        }
        if m.level == .pro || m.preview {
          Button(m.preview ? "Back to song" : "Sample verse") {
            m.preview.toggle()
            m.reconcile()
          }.buttonStyle(Pill())
        }
        if m.level != .basic {
          if m.lines.isEmpty {
            Button(m.untimed == nil ? "Add words…" : "Time the words…") { Shell.shared.openTapper() }
              .buttonStyle(Pill(hot: m.untimed != nil)).help("Tap along once and Lyra remembers when each line is sung.")
          }
          Button("Add lyrics…") { m.open(1) }.buttonStyle(Pill()).help("Choose a timed .lrc file.")
        }
      }
      if m.level != .basic { Button("Open audio…") { m.open(0) }.buttonStyle(Pill()) }
    }
  }
  @ViewBuilder var transport: some View {
    if let p = m.player {
      TimelineView(.periodic(from: .now, by: 0.25)) { _ in
        HStack(spacing: 12) {
          Button(p.isPlaying ? "Pause" : "Play") {
            if p.isPlaying { p.pause() } else { p.play() }
            m.poll()
          }.buttonStyle(Pill())
          Slider(
            value: Binding(get: { p.currentTime }, set: { p.currentTime = $0 }),
            in: 0...max(1, p.duration)
          ).controlSize(.small)
          Button("Disconnect") {
            p.stop()
            m.player = nil
            m.receive(nil)
            m.analysis = []
            m.bpm = 0
            m.poll()
          }.buttonStyle(Pill())
        }
      }
    }
  }
  // The favorites filter has no button in Basic, so it does not apply there.
  private var loved: Bool { starred && m.level != .basic }
  var gallery: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack(alignment: .center, spacing: 8) {
        Headline(plain: "Lyric ", hot: "styles", size: 23)
        Text(styleNotes[m.look.style]).font(Skin.ui(12.5)).foregroundStyle(Skin.mute).padding(
          .leading, 8
        ).padding(.top, 5).contentTransition(.opacity).animation(.easeOut, value: m.look.style)
        Spacer()
        if m.level != .basic {
          Button {
            starred.toggle()
          } label: {
            Label("Favorites", systemImage: starred ? "heart.fill" : "heart")
          }.buttonStyle(Pill())
        }
        Button {
          let pool = m.shownStyles.filter {
            $0 != m.look.style && (!loved || m.light.favorites.contains($0))
          }
          if let n = pool.randomElement() { m.look.style = n }
        } label: {
          Label("Shuffle", systemImage: "shuffle")
        }.buttonStyle(Pill())
      }
      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(spacing: 13) {
            if loved && m.light.favorites.isSubset(of: retired) {
              Text("Hover a style and press its heart to keep it here.").font(Skin.ui(13))
                .foregroundStyle(Skin.mute)
            }
            ForEach(m.shownStyles, id: \.self) { i in
              if !loved || m.light.favorites.contains(i) { Tile(i: i).id(i) }
            }
          }.padding(.horizontal, 4).padding(.vertical, 5)
        }.frame(height: 136).padding(.horizontal, -4)
          .onChange(of: m.look.style) {
            withAnimation(.spring(duration: 0.45)) { proxy.scrollTo(m.look.style, anchor: .center) }
          }
      }
    }
  }
  var look: some View {
    VStack(alignment: .leading, spacing: 18) {
      LyricColors()
      rule()
      eyebrow("Type")
      Field(name: "Font", value: m.fontName) { m.fontItems(all: m.level == .pro) }
      Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
      Toggle("Smart size", isOn: Binding(get: { m.look.fluid != false }, set: { m.look.fluid = $0 ? nil : false }))
        .toggleStyle(.switch).controlSize(.small).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
        .help("Quiet lines sit back, the chorus fills the screen, and held notes grow. Size sets the largest.")
      FontRow()
      rule()
      eyebrow("Motion")
      Toggle("Move with the song", isOn: $m.follows).toggleStyle(.switch).controlSize(.small)
        .font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
        .help("Ballads glide, rap snaps and the chorus hits harder.")
      Text("Ballads glide, rap snaps, the chorus hits harder.").font(Skin.ui(12)).foregroundStyle(Skin.mute)
        .fixedSize(horizontal: false, vertical: true)
      if m.level == .pro {
        Dial(
          name: "Weight",
          value: Binding(get: { m.look.weight ?? 0 }, set: { m.look.weight = $0 }),
          range: -0.03...0.03, show: { String(format: "%+d", Int(($0 * 1000).rounded())) })
        rule()
        DisclosureGroup(isExpanded: $advanced) {
          VStack(alignment: .leading, spacing: 14) {
            HStack {
              Field(name: "Frame", value: "Frame \(m.selected + 1)") {
                [m.look.keys.indices.map { i in Item(name: "Frame \(i + 1)", on: m.selected == i) { m.selected = i } }]
              }
              Button("+") {
                m.look.keys.append(Key(time: 0.5))
                m.selected = m.look.keys.count - 1
              }.buttonStyle(Pill())
              Button("−") {
                let n = m.selected
                m.selected = 0
                m.look.keys.remove(at: n)
              }.buttonStyle(Pill()).disabled(m.look.keys.count < 2)
            }
            if m.look.keys.indices.contains(m.selected) {
              let key = $m.look.keys[m.selected]
              let two: (Double) -> String = { String(format: "%.2f", $0) }
              Dial(name: "Time", value: key.time, range: 0...1)
              Dial(name: "X", value: key.x, range: -0.5...0.5, show: two)
              Dial(name: "Y", value: key.y, range: -0.44...0.44, show: two)
              Dial(name: "Scale", value: key.scale, range: 0.25...2)
            }
            let curves = ["Linear", "Smooth", "Ease out"]
            HStack {
              Text("Curve").font(Skin.ui(12)).foregroundStyle(Skin.mute)
              Field(name: "Curve", value: curves[min(2, max(0, m.look.ease))]) {
                [curves.indices.map { i in Item(name: curves[i], on: m.look.ease == i) { m.look.ease = i } }]
              }
            }
          }.padding(.top, 14)
        } label: {
          Text("Camera keyframes").font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.paper)
        }
      }
      HStack(spacing: 8) {
        if m.level == .pro {
          Button("Import…") { m.open(2) }.buttonStyle(Pill())
          Button("Export…") { m.save() }.buttonStyle(Pill())
        }
        Button("Reset") {
          m.selected = 0
          m.look = Look()
        }.buttonStyle(Pill())
      }
    }
  }
  var glow: some View {
    VStack(alignment: .leading, spacing: 18) {
      if m.level == .pro {
        eyebrow("Album cover")
        HStack(spacing: 12) {
          if let art = m.coverImage {
            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).frame(width: 54, height: 54)
              .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          }
          VStack(alignment: .leading, spacing: 8) {
            Text(m.artworkLabel).font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.paper)
            HStack(spacing: 0) {
              ForEach(0..<4, id: \.self) { i in
                let c = m.target[i]
                Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
              }
            }.frame(height: 14).clipShape(Capsule())
          }
        }
        HStack(spacing: 8) {
          Button("Choose cover…") { m.open(3) }.buttonStyle(Pill())
          Button("Use album") { m.artwork(m.player?.url) }.buttonStyle(Pill())
        }
        rule()
      }
      eyebrow("Background")
      BackdropPicker()
      rule()
      BackdropDials()
      rule()
      eyebrow("Songs without words")
      VisualPicker()
    }
  }
  @ViewBuilder var display: some View {
      eyebrow("Display")
      let screens = NSScreen.screens.map(\.localizedName)
      Field(name: "Display", value: screens.indices.contains(m.screen) ? screens[m.screen] : screens.first ?? "") {
        [screens.indices.map { i in Item(name: screens[i], on: m.screen == i) { m.screen = i } }]
      }.onChange(of: m.screen) { m.show(m.mode) }
  }
  var output: some View {
    VStack(alignment: .leading, spacing: 18) {
      display
      rule()
      eyebrow("Floating lyrics")
      Dial(name: "Opacity", value: $m.light.opacity, range: 0.1...1)
      Dial(name: "Scale", value: $m.light.scale, range: 0.35...1.6)
      Dial(name: "Across", value: $m.light.x, range: -0.5...0.5)
      Dial(name: "Down", value: $m.light.y, range: -0.4...0.4)
      rule()
      eyebrow("Power")
      Segments(items: Power.allCases.map(\.name), picked: m.powerMode.rawValue, tall: 36, fill: true) {
        m.powerMode = Power(rawValue: $0)!
      }
      Text(m.powerMode.note).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(
        horizontal: false, vertical: true)
    }
  }
  var music: some View {
    VStack(alignment: .leading, spacing: 18) {
      eyebrow("Sources")
      Text("Spotify, Apple Music and songs on YouTube are followed automatically while they play.").font(Skin.ui(12.5))
        .foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      Toggle("Follow YouTube", isOn: $m.youtube).toggleStyle(.switch).controlSize(.small)
      Text(
        "In Safari, Chrome, Edge, Brave, Arc, Vivaldi and Opera. macOS asks once if Lyra may control the browser. Lyra only looks for YouTube tabs. If you said no, allow it in System Settings, Privacy & Security, Automation."
      ).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      if m.level == .pro {
        Toggle("Follow the active Chrome tab", isOn: $m.chrome).toggleStyle(.switch).controlSize(
          .small)
      }
      rule()
      eyebrow("Lyrics")
      Toggle("Get lyrics automatically", isOn: $m.online).toggleStyle(.switch).controlSize(.small)
      Text(
        "For Spotify, Apple Music and music on YouTube. Sends the song's title, artist, album and length to LRCLIB, a free lyrics library. If that has no word timing, Lyra looks in AMLL, a public collection on GitHub. For videos, SponsorBlock says where the song starts. When only whole lines are timed, Lyra estimates each word. Raï and Algerian rap are matched by sound, so 3achk, Achk and عشق are one word."
      ).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      if !m.lines.isEmpty {
        let tongue = Locale(identifier: "en").localizedString(forIdentifier: m.score.language) ?? "This song"
        Text(tongue + (m.score.estimated ? " · word timing estimated" : " · real word timing"))
          .font(Skin.ui(12, .medium)).foregroundStyle(Skin.paper)
      }
      if m.track != nil {
        rule()
        eyebrow("Timing")
        Dial(
          name: "This song", value: Binding(get: { m.nudge }, set: { m.nudge = ($0 * 20).rounded() / 20 }),
          range: m.track?.source == "YouTube" ? min(-10, m.nudge)...max(10, m.nudge) : -2...2,
          show: { abs($0) < 0.025 ? "As is" : String(format: "%.2f s %@", abs($0), $0 > 0 ? "later" : "earlier") })
        if m.track?.source == "YouTube", !m.lines.isEmpty {
          Button("First line starts now") { m.startNow() }.buttonStyle(Pill()).help(
            "Press it when you hear the first line. Everything after it moves along.")
        }
        Text("If the words come too early or too late. Remembered for each song.").font(Skin.ui(12))
          .foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      }
      if Listener.able { SyncRow() }
      if m.level == .pro {
        Toggle(
          "Wait for wireless headphones",
          isOn: Binding(get: { m.light.wireless ?? true }, set: { m.light.wireless = $0 ? nil : false })
        ).toggleStyle(.switch).controlSize(.small).help("Bluetooth and AirPlay sound arrives a little late.")
      }
      if m.bpm > 0 {
        Text("\(Int(m.bpm)) BPM").font(Skin.head(22)).foregroundStyle(Skin.paper)
      }
    }.font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
  }
  // Basic: one short page, nothing to look for.
  var basic: some View {
    VStack(alignment: .leading, spacing: 18) {
      LyricColors()
      rule()
      eyebrow("Background")
      BackdropPicker()
      rule()
      HStack {
        Text("Font").font(Skin.ui(12)).foregroundStyle(Skin.mute)
        Spacer()
        Field(name: "Font", value: m.fontName) { m.fontItems() }
      }
      Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
      if Listener.able {
        rule()
        SyncRow()
      }
      rule()
      eyebrow("Songs without words")
      VisualPicker()
      if NSScreen.screens.count > 1 {
        rule()
        display
      }
    }
  }
  var inspector: some View {
    VStack(spacing: 0) {
      if m.level != .basic {
        Segments(items: ["Look", "Background", "Output", "Music"], picked: panel, tall: 36, fill: true) {
          panel = $0
        }.padding(14)
      }
      ScrollView(showsIndicators: false) {
        Group {
          switch m.level == .basic ? -1 : panel {
          case -1: basic
          case 0: look
          case 1: glow
          case 2: output
          default: music
          }
        }.padding(.horizontal, 18).padding(.top, m.level == .basic ? 20 : 8).padding(.bottom, 22)
          .frame(maxWidth: .infinity, alignment: .leading)
          .id(m.level == .basic ? -1 : panel).transition(
            .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .identity))
      }.animation(.spring(duration: 0.32), value: panel)
        .animation(.spring(duration: 0.32), value: m.level)
    }.frame(width: 286).background(
      RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Skin.panel)
    ).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Skin.line))
  }
  var body: some View {
    VStack(spacing: 0) {
      top
      HStack(alignment: .top, spacing: 18) {
        VStack(alignment: .leading, spacing: 16) {
          CanvasView().frame(minHeight: 260).clipShape(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
          ).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Skin.line))
          playing
          transport
          gallery
        }.frame(minWidth: 640)
        inspector
      }.padding(.horizontal, 20).padding(.bottom, 18)
    }.frame(minWidth: 1040, minHeight: 706).background(Color.black).ignoresSafeArea()
      .tint(Skin.coral).preferredColorScheme(.dark)
      .overlay {
        if pack.asking {
          FontOffer().ignoresSafeArea().transition(.opacity)
        } else if m.syncAsking {
          SyncOffer().ignoresSafeArea().transition(.opacity)
        }
      }
      .animation(.easeOut(duration: 0.2), value: m.syncAsking)
      .animation(.easeOut(duration: 0.2), value: pack.asking)
      .onAppear {
        Shelf.shared.refresh()
        pack.greet()
        m.offerSync()
      }
      .onChange(of: m.tone) { Shelf.shared.refresh() }
      .onChange(of: m.light.scene) { Shelf.shared.refresh() }
      .onChange(of: m.look.font) { Shelf.shared.refresh() }
  }
}
@main struct Entry {
  @MainActor static func main() {
    if !CommandLine.arguments.contains("--probe") {
      for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
      if !CommandLine.arguments.contains("--check") { FontPack.shared.load() }
    }
    #if !RELEASE
    if CommandLine.arguments.contains("--check") {
      NSApplication.shared.setActivationPolicy(.prohibited)
      Model.shared.testing = true
      do { try Model.shared.check() } catch {
        print(error)
        exit(1)
      }
      return
    }
    #endif
    if CommandLine.arguments.contains("--probe") {
      let parent = getppid()
      while getppid() == parent && parent != 1 {
        autoreleasepool {
          let pace = CommandLine.arguments.last.flatMap(Double.init) ?? 0.3
          let tube = CommandLine.arguments.contains("tube") ? YouTube.shared.track(pace) : nil
          let value = detect(CommandLine.arguments.contains("yes"), tube: tube)
          if let data = try? JSONEncoder().encode(value) {
            FileHandle.standardOutput.write(data + Data([10]))
          }
        }
        Thread.sleep(forTimeInterval: CommandLine.arguments.last.flatMap(Double.init) ?? 0.3)
      }
    } else {
      let app = NSApplication.shared
      app.delegate = Shell.shared
      app.run()
    }
  }
}
