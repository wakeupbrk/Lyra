import AVFoundation
import SwiftUI

// The window: the picture of the song fills all of it, and the controls float on top like glass.
// Leave the mouse alone for a moment and they go away.

// Real liquid glass where macOS has it, a blurred pane before that.
struct Glass: ViewModifier {
  var round = 20.0, dim = 0.30
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: round, style: .continuous)
    if #available(macOS 26.0, *) {
      content.glassEffect(.regular.tint(.black.opacity(dim)), in: shape)
    } else {
      content.background {
        shape.fill(.ultraThinMaterial)
        shape.fill(.black.opacity(dim))
      }.overlay(shape.strokeBorder(Color.white.opacity(0.13)))
    }
  }
}
// Each pane of glass keeps adapting to the picture that moves behind it, and took half the processor time of the window.
// Together in one container they do it once.
struct Panes<C: View>: View {
  @ViewBuilder let inside: C
  var body: some View {
    if #available(macOS 26.0, *) { GlassEffectContainer(spacing: 0) { inside } } else { inside }
  }
}
extension View {
  func glass(_ round: Double = 20, _ dim: Double = 0.30) -> some View { modifier(Glass(round: round, dim: dim)) }
}
struct Round: View {
  let symbol: String, name: String, on: Bool
  let act: () -> Void
  @State private var over = false
  var body: some View {
    Button(action: act) {
      Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
        .foregroundStyle(on ? .black : Skin.paper).frame(width: 38, height: 38)
        .background(Circle().fill(on ? AnyShapeStyle(Skin.paper) : AnyShapeStyle(Color.white.opacity(over ? 0.14 : 0))))
        .contentShape(Circle())
    }.buttonStyle(Sink()).onHover { over = $0 }.help(name).accessibilityLabel(name)
      .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
  }
}
// Sad, calm, happy, hyped or dark. Auto shows what it hears in the song.
struct Vibes: View {
  @ObservedObject var m = Model.shared
  var small = false
  @Namespace private var space
  private func chip(_ v: Vibe?) -> some View {
    let on = m.look.vibe == v?.rawValue
    let heard = v == nil && on ? m.vibe : nil
    return Button { m.set(v) } label: {
      HStack(spacing: 6) {
        // The menu is too narrow for symbols. There the vibe that was heard is coloured instead.
        if !small { Image(systemName: v?.symbol ?? (heard != nil && m.kept != nil ? "pin.fill" : heard?.symbol) ?? "sparkle").font(.system(size: 11.5, weight: .semibold)) }
        Text(v?.name ?? (small ? "Auto" : heard.map { "Auto · " + $0.name } ?? "Auto")).font(Skin.ui(12.5, on ? .semibold : .medium))
      }.lineLimit(1).fixedSize()
        .foregroundStyle(on ? AnyShapeStyle(.black) : small && m.look.vibe == nil && m.vibe == v ? AnyShapeStyle(Skin.coral) : AnyShapeStyle(Skin.paper.opacity(0.85)))
        .padding(.horizontal, small ? 0 : 13).frame(maxWidth: small ? .infinity : nil).frame(height: small ? 28 : 34)
        .background { if on { Capsule().fill(Skin.paper).matchedGeometryEffect(id: "vibe", in: space) } }
        .contentShape(Capsule())
    }.buttonStyle(Sink())
      .help(v?.note ?? (heard != nil && m.kept != nil ? "You chose this vibe for this song. Click to let Vega decide again." : "Vega reads the words and the pace of every song and picks its vibe."))
      .accessibilityLabel(v?.name ?? "Automatic vibe").accessibilityAddTraits(on ? .isSelected : [])
  }
  var body: some View {
    HStack(spacing: small ? 0 : 2) {
      chip(nil)
      ForEach(Vibe.allCases, id: \.self) { chip($0) }
      if m.look.vibe != nil, m.track != nil, !m.preview {
        Button { m.keepVibe() } label: {
          Image(systemName: "pin").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Skin.paper.opacity(0.85))
            .frame(width: small ? 26 : 34, height: small ? 28 : 34).contentShape(Capsule())
        }.buttonStyle(Sink()).help("Only for this song. The others go back to Auto.").accessibilityLabel("Only for this song").transition(.opacity)
      }
    }.animation(.spring(duration: 0.38, bounce: 0.2), value: m.look.vibe)
      .accessibilityElement(children: .contain).accessibilityLabel("Vibes")
  }
}
struct Studio: View {
  enum Side { case adjust, clip, settings }
  @ObservedObject var m = Model.shared
  @ObservedObject var pack = FontPack.shared
  @State var aisle = Aisle.looks
  @State private var filled = 400.0  // how tall what is on the side panel is
  @State var side: Side?
  @State var loved = false
  @State var advanced = false
  @State private var awake = true
  private final class Stir { var at = Date() }
  @State private var stirred = Stir()  // not a value: the window would be laid out anew with every movement of the mouse
  var watching = true  // checks draw the window with its controls

  func eyebrow(_ s: String) -> some View {
    Text(s).font(Skin.ui(13, .semibold)).foregroundStyle(Skin.paper)
  }
  func rule() -> some View { Rectangle().fill(Skin.line).frame(height: 1) }
  func note(_ s: String) -> some View {
    Text(s).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
  }
  func toggle(_ name: String, _ on: Binding<Bool>) -> some View {
    Toggle(isOn: on) { Text(name).frame(maxWidth: .infinity, alignment: .leading) }
      .toggleStyle(.switch).controlSize(.small).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
  }

  private var top: some View {
    HStack(spacing: 10) {
      HStack(spacing: 8) {
        Image(systemName: "sparkle").font(.system(size: 13, weight: .bold))
        Text("Vega").font(Skin.ui(15, .bold)).tracking(-0.3)
      }.foregroundStyle(Skin.paper).padding(.leading, 74).frame(height: 38)
      Spacer(minLength: 8)
      if m.mode != 0 {
        Button { m.show(0) } label: { Text("Stop  \(EscapeKey.label)") }.buttonStyle(Pill(hot: true))
          .transition(.scale(scale: 0.8).combined(with: .opacity))
      }
      Segments(items: ["Studio", "Floating", "Full screen", "Wallpaper"], picked: m.mode, tall: 38, clear: true) { m.toggleOutput($0) }.glass(19)
      Segments(items: Level.allCases.map(\.name), picked: m.level.rawValue, tall: 38, clear: true) { m.level = Level(rawValue: $0) ?? .basic }
        .glass(19).help(m.level.note).accessibilityElement(children: .contain).accessibilityLabel("Settings level")
      HStack(spacing: 0) {
        if m.level != .basic { Round(symbol: "slider.horizontal.3", name: "Adjust", on: side == .adjust) { side = side == .adjust ? nil : .adjust } }
        Round(symbol: "film", name: "Save a clip", on: side == .clip) { side = side == .clip ? nil : .clip }
        Round(symbol: "gearshape", name: "Settings", on: side == .settings) { side = side == .settings ? nil : .settings }
      }.glass(19)
    }.padding(.horizontal, 14).padding(.top, 10)
      .animation(.spring(duration: 0.35), value: m.mode)
  }
  // Floating words over other apps would be in the way while nothing plays.
  private var waits: Bool { m.mode == 1 && m.track?.playing != true && !m.preview }
  private var playing: some View {
    HStack(spacing: 11) {
      Group {
        if let art = m.coverImage {
          Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
        } else {
          ZStack {
            Color.white.opacity(0.08)
            Image(systemName: "music.note").foregroundStyle(Skin.mute)
          }
        }
      }.frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      VStack(alignment: .leading, spacing: 2) {
        Text(m.track?.name ?? "Play a song").font(Skin.ui(13.5, .semibold)).foregroundStyle(Skin.paper).lineLimit(1)
        Text([m.track?.artist, waits ? "Floats when music plays" : m.status].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
          .font(Skin.ui(11.5)).foregroundStyle(Skin.paper.opacity(0.62)).lineLimit(1)
      }.frame(maxWidth: 270, alignment: .leading).fixedSize(horizontal: false, vertical: true)
      if m.track != nil, m.lines.isEmpty, !m.status.hasPrefix("Finding") {
        if !m.online || !m.track!.known {
          Button("Find lyrics") { m.load(asked: true) }.buttonStyle(Pill(hot: true)).help(
            "Sends this track's title, artist, album and length to LRCLIB")
        } else if m.level != .basic {
          Button(m.untimed == nil ? "Add words…" : "Time the words…") { Shell.shared.openTapper() }
            .buttonStyle(Pill(hot: m.untimed != nil)).help("Tap along once and Vega remembers when each line is sung.")
        }
      }
    }.padding(.leading, 9).padding(.trailing, 16).frame(height: 58).glass(18)
  }
  @ViewBuilder private var transport: some View {
    if let p = m.player {
      TimelineView(.periodic(from: .now, by: 0.25)) { _ in
        HStack(spacing: 12) {
          Button(p.isPlaying ? "Pause" : "Play") {
            if p.isPlaying { p.pause() } else { p.play() }
            m.poll()
          }.buttonStyle(Pill())
          Slider(value: Binding(get: { p.currentTime }, set: { p.currentTime = $0 }), in: 0...max(1, p.duration)).controlSize(.small)
          Button("Disconnect") {
            p.stop()
            m.player = nil
            m.receive(nil)
            m.analysis = []
            m.bpm = 0
            m.poll()
          }.buttonStyle(Pill())
        }.padding(.horizontal, 12).frame(height: 50).glass(18)
      }
    }
  }
  private var tabs: some View {
    HStack(spacing: 2) {
      ForEach(Aisle.open(m.level), id: \.self) { a in
        Button { aisle = a } label: {
          Text(a.name).font(Skin.ui(13, a == aisle ? .semibold : .medium)).lineLimit(1).fixedSize()
            .foregroundStyle(a == aisle ? Skin.paper : Skin.paper.opacity(0.55)).padding(.horizontal, 11).frame(height: 30)
            .background { if a == aisle { Capsule().fill(Color.white.opacity(0.14)) } }.contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(a == aisle ? .isSelected : [])
      }
      // In a small window the names of the tabs matter more.
      ViewThatFits(in: .horizontal) {
        Text(says).font(Skin.ui(12)).foregroundStyle(Skin.paper.opacity(0.6)).lineLimit(1).fixedSize().contentTransition(.identity)
        Color.clear.frame(width: 0, height: 0)
      }.frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 12)
      if aisle == .moves {
        Round(symbol: loved ? "heart.fill" : "heart", name: "Favorites", on: false) { loved.toggle() }.scaleEffect(0.85)
      }
      Round(symbol: "shuffle", name: "Shuffle", on: false) { shuffle() }.scaleEffect(0.85)
    }.padding(.leading, 10).padding(.trailing, 8)
  }
  // The chosen card, in a few words.
  private var says: String {
    switch aisle {
    case .looks: m.directed ? m.direction.note : "Your own mix"
    case .moves: styleNotes[m.look.style]
    case .speeds: m.look.velocity == nil ? "Follows the vibe" : m.look.velocity == Velocity.own ? "Your own graph" : Velocity.all.first { $0.name == m.look.velocity }?.note ?? ""
    case .fonts: m.fontName
    case .stuffs: m.look.finish.map { finish($0).note } ?? "Whatever the look asks for"
    case .colors: m.customInk ? "Your own colors" : m.look.theme ?? "From the album cover"
    case .scenes: scenes[m.light.scene].note
    case .quiet: "For songs without words"
    }
  }
  private func shuffle() {
    switch aisle {
    case .looks: m.pick(directions.map(\.id).filter { $0 != m.look.direction }.randomElement())
    case .moves:
      let pool = m.shownStyles.filter { $0 != m.look.style && (!loved || m.light.favorites.contains($0)) }
      if let n = pool.randomElement() { m.look.style = n }
    case .speeds: m.pick(velocity: Velocity.all.map(\.name).filter { $0 != m.look.velocity }.randomElement())
    case .fonts: if let f = displayFamilies.filter({ $0 != m.look.font }).randomElement() { m.look.font = f }
    case .stuffs: m.look.finish = finishes.indices.filter { $0 != m.look.finish }.randomElement()
    case .colors: if let t = m.shownThemes.filter({ $0.name != m.look.theme }).randomElement() { m.wear(t) }
    case .scenes: if let s = m.shownScenes.filter({ $0 != m.light.scene }).randomElement() { m.choose(s) }
    case .quiet: if m.level != .basic, let v = visuals.filter({ $0.id != m.visual }).randomElement() { m.choose(visual: v.id) }
    }
  }
  private var shelf: some View {
    VStack(spacing: 6) {
      tabs
      Strip(aisle: aisle, loved: loved && aisle == .moves).id(aisle).transition(.opacity)
    }.padding(.top, 9).padding(.bottom, 4).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).glass(24, 0.38)
      .animation(.easeOut(duration: 0.16), value: aisle)
  }

  // ---- The panel on the right: what can be adjusted about the open tab, or the settings ----
  @ViewBuilder private var adjust: some View {
    switch aisle {
    case .looks:
      eyebrow("Size and pace")
      Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
      toggle("Smart size", Binding(get: { m.look.fluid != false }, set: { m.look.fluid = $0 ? nil : false }))
      note("Quiet lines sit back, the chorus fills the screen, and held notes grow.")
      toggle("Move with the song", $m.follows)
      note("Ballads glide, rap snaps, the chorus hits harder.")
      if m.level == .pro {
        rule()
        HStack(spacing: 8) {
          Button("Import…") { m.open(2) }.buttonStyle(Pill())
          Button("Export…") { m.save() }.buttonStyle(Pill())
        }
      }
      Button("Reset everything") {
        m.selected = 0
        m.look = Look()
        m.retime()
      }.buttonStyle(Pill())
    case .moves:
      eyebrow("Motion")
      toggle("Move with the song", $m.follows)
      note("Ballads glide, rap snaps, the chorus hits harder.")
      Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
      if m.level == .pro {
        rule()
        camera
      }
    case .fonts:
      eyebrow("Type")
      Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
      if m.level == .pro {
        Dial(
          name: "Weight", value: Binding(get: { m.look.weight ?? 0 }, set: { m.look.weight = $0 }),
          range: -0.03...0.03, show: { String(format: "%+d", Int(($0 * 1000).rounded())) })
        Field(name: "Font", value: m.fontName) { m.fontItems(all: true) }
      }
      rule()
      FontRow()
    case .stuffs:
      eyebrow("Material")
      note("What the letters are made of. Chrome and Glass show the background, Light shines on it.")
    case .colors: LyricColors(part: .dials)
    case .scenes:
      eyebrow("Background")
      BackdropDials()
      if m.level == .pro {
        rule()
        eyebrow("Album cover")
        HStack(spacing: 0) {
          ForEach(0..<4, id: \.self) { i in Color(m.target[i]) }
        }.frame(height: 14).clipShape(Capsule())
        HStack(spacing: 8) {
          Button("Choose cover…") { m.open(3) }.buttonStyle(Pill())
          Button("Use album") { m.artwork(m.player?.url) }.buttonStyle(Pill())
        }
      }
    case .speeds:
      eyebrow("Speed graph")
      SpeedGraph(editable: m.level == .pro)
      Text(m.level == .pro ? "Pull the two handles. Steep is fast, flat is slow." : "Steep is fast, flat is slow. Pro lets you pull the graph into shape.")
        .font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      if m.level == .pro {
        Dial(
          name: "Hang", value: Binding(get: { m.graph.hang }, set: { var c = m.graph; c.hang = $0; m.bend(c) }), range: 0...0.2,
          show: { $0 < 0.005 ? "Stands still" : String(format: "%.0f%%", $0 * 100) })
      }
    case .quiet: VisualDials()
    }
  }
  @ViewBuilder private var camera: some View {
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
  @ViewBuilder private var timing: some View {
    if m.track != nil {
      eyebrow("Timing")
      Dial(
        name: "This song", value: Binding(get: { m.nudge }, set: { m.nudge = ($0 * 20).rounded() / 20 }),
        range: m.track?.source == "YouTube" ? min(-10, m.nudge)...max(10, m.nudge) : -2...2,
        show: { abs($0) < 0.025 ? "As is" : String(format: "%.2f s %@", abs($0), $0 > 0 ? "later" : "earlier") })
      if m.track?.source == "YouTube", !m.lines.isEmpty {
        Button("First line starts now") { m.startNow() }.buttonStyle(Pill()).help(
          "Press it when you hear the first line. Everything after it moves along.")
      }
      note("If the words come too early or too late. Remembered for each song.")
      rule()
    }
  }
  @ViewBuilder private var settings: some View {
    timing
    eyebrow("Lyrics")
    toggle("Get lyrics automatically", $m.online)
    if m.level != .basic {
      note("Sends the song's title, artist, album and length to LRCLIB, a free lyrics library. If that has no word timing, Vega looks in AMLL, a public collection on GitHub. For videos, SponsorBlock says where the song starts.")
    }
    if !m.lines.isEmpty {
      let tongue = Locale(identifier: "en").localizedString(forIdentifier: m.score.language) ?? "This song"
      Text(tongue + (m.score.estimated ? " · word timing estimated" : " · real word timing"))
        .font(Skin.ui(12, .medium)).foregroundStyle(Skin.paper)
    }
    if m.level != .basic {
      HStack(spacing: 8) {
        if m.track != nil { Button("Add lyrics…") { m.open(1) }.buttonStyle(Pill()).help("Choose a timed .lrc file.") }
        Button("Open audio…") { m.open(0) }.buttonStyle(Pill())
      }
    }
    if m.level == .pro {
      Button(m.preview ? "Back to the song" : "Show the sample verse") {
        m.preview.toggle()
        m.reconcile()
      }.buttonStyle(Pill())
    }
    if Listener.able { SyncRow() }
    rule()
    eyebrow("Where it listens")
    toggle("Follow YouTube", $m.youtube)
    note("In Safari, Chrome, Edge, Brave, Arc, Vivaldi and Opera. Spotify and Apple Music are always followed. macOS asks once if Vega may control the browser; Vega only looks for YouTube tabs.")
    if m.level == .pro {
      toggle("Follow the active Chrome tab", $m.chrome)
      toggle("Wait for wireless headphones", Binding(get: { m.light.wireless ?? true }, set: { m.light.wireless = $0 ? nil : false }))
        .help("Bluetooth and AirPlay sound arrives a little late.")
    }
    if NSScreen.screens.count > 1 {
      rule()
      eyebrow("Display")
      let screens = NSScreen.screens.map(\.localizedName)
      Field(name: "Display", value: screens.indices.contains(m.screen) ? screens[m.screen] : screens.first ?? "") {
        [screens.indices.map { i in Item(name: screens[i], on: m.screen == i) { m.screen = i } }]
      }.onChange(of: m.screen) { m.show(m.mode) }
    }
    if m.level != .basic {
      rule()
      eyebrow("Floating lyrics")
      Dial(name: "Scale", value: $m.light.scale, range: 0.35...1.6)
      Dial(name: "Opacity", value: $m.light.opacity, range: 0.1...1)
      Dial(name: "Across", value: $m.light.x, range: -0.5...0.5)
      Dial(name: "Down", value: $m.light.y, range: -0.4...0.4)
      rule()
      eyebrow("Power")
      Segments(items: Power.allCases.map(\.name), picked: m.powerMode.rawValue, tall: 36, fill: true) {
        m.powerMode = Power(rawValue: $0)!
      }
      note(m.powerMode.note)
    }
    rule()
    toggle("Hide the controls while watching", Binding(get: { m.light.shy ?? true }, set: { m.light.shy = $0 ? nil : false }))
  }
  @ViewBuilder private var panel: some View {
    if let side {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 16) {
          switch side {
          case .adjust: adjust
          case .clip: ClipPanel()
          case .settings: settings
          }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
          .onGeometryChange(for: Double.self) { $0.size.height } action: { filled = $0 }
      }.scrollBounceBehavior(.basedOnSize).frame(width: 292).frame(maxHeight: filled).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).glass(24, 0.45)
        .id(side == .adjust ? aisle.rawValue : side == .clip ? -2 : -1)
        .transition(.asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
    }
  }

  // ---- Coming and going ----
  private var up: Bool { awake || !watching || m.light.shy == false || m.track?.playing != true || pack.asking || m.syncAsking || NSWorkspace.shared.isVoiceOverEnabled }
  private func stir() {
    stirred.at = Date()
    if !awake { withAnimation(.spring(duration: 0.4)) { awake = true } }
  }
  private func doze() {
    guard awake, -stirred.at.timeIntervalSinceNow > 4.5, NSEvent.pressedMouseButtons == 0 else { return }
    withAnimation(.easeInOut(duration: 0.7)) { awake = false }
    if NSApp.isActive { NSCursor.setHiddenUntilMouseMoves(true) }
  }
  // The room the controls leave for the words, as parts of the window: left, top, right, bottom.
  private func room(_ size: CGSize) -> SIMD4<Double> {
    guard up else { return .zero }
    return [0, 52 / size.height, side == nil ? 0 : 306 / size.width, (m.player == nil ? 238 : 296) / size.height]
  }
  var body: some View {
    GeometryReader { g in
      ZStack {
        CanvasView(room: room(g.size))
        if up {
          // Just enough shade for the glass to stand on.
          VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .bottom).frame(height: 110)
            Spacer()
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom).frame(height: 300)
          }.allowsHitTesting(false).transition(.opacity)
          Panes { VStack(spacing: 10) {
            top
            HStack(alignment: .bottom, spacing: 12) {
              VStack(alignment: .leading, spacing: 10) {
                Spacer(minLength: 0)
                RivalNote()
                HStack(spacing: 10) {
                  playing
                  Spacer(minLength: 0)
                  Vibes().padding(5).glass(22)
                }
                transport
                shelf
              }
              panel.frame(maxHeight: .infinity, alignment: .top)
            }.padding(.horizontal, 14).padding(.bottom, 14)
          } }.transition(.opacity)
        }
      }
    }.frame(minWidth: 1040, minHeight: 706).background(Color.black).ignoresSafeArea()
      .tint(Skin.coral).preferredColorScheme(.dark)
      .onContinuousHover { _ in stir() }
      .task {
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(0.5))
          doze()
        }
      }
      .animation(.spring(duration: 0.38), value: side)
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
        pack.greet()
        m.offerSync()
      }
      .onChange(of: m.track?.source) { m.offerSync() }
      .onChange(of: m.level) {
        if !Aisle.open(m.level).contains(aisle) { aisle = .looks }
        if m.level == .basic, side == .adjust { side = nil }
      }
      .onChange(of: m.tone) { if !m.reeling { Stills.shared.age() } }  // drawing them all again would be seen in the showreel
      .onChange(of: m.reeling) { Stills.shared.age() }
      .onChange(of: m.look.font) { Stills.shared.age() }
      .onChange(of: m.look.vibe) { Stills.shared.age() }
  }
}
