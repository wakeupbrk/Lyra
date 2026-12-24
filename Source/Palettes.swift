import SwiftUI

extension Color {
  init(_ c: RGB) { self.init(.sRGB, red: c.x, green: c.y, blue: c.z) }
  init(_ c: SIMD3<Float>) { self.init(RGB(c)) }
}
// A small still of the stage: the backdrop's colours burning in around a dark centre.
struct Halo: View {
  let glow: Palette
  var body: some View {
    GeometryReader { g in
      ZStack {
        Color(glow[0])
        LinearGradient(
          colors: [Color(glow[1]), Color(glow[2]), Color(glow[3])], startPoint: .bottomLeading,
          endPoint: .topTrailing
        ).opacity(0.92)
        EllipticalGradient(
          colors: [.black.opacity(0.94), .black.opacity(0.86), .black.opacity(0)], center: .center,
          startRadiusFraction: 0.12, endRadiusFraction: 0.74)
      }.frame(width: g.size.width, height: g.size.height)
    }
  }
}
extension Model {
  // Puts on a theme, or the album's own colours when nil. Custom colours are let go.
  func wear(_ t: Theme?) {
    var l = look
    // The plain colours go along so that older versions of Lyra still show the right letters.
    (l.colors, l.theme, l.card, l.flip) = (t?.colors ?? Look().colors, t?.name, nil, nil)
    if t == nil && l.match == true { l.match = nil }
    look = l
  }
  func wearMix() {
    var l = look
    (l.colors, l.theme, l.card, l.flip) = (Look().colors, colorMix, nil, nil)
    look = l
  }
}
struct LyricColors: View {
  @ObservedObject var m = Model.shared
  private let face = "HelveticaNeue-Bold"
  private var album: Bool { m.theme == nil && !m.customInk && !m.mixing }

  // Editing starts from the colours on screen.
  private func edit(_ change: (inout Look) -> Void) {
    var l = m.look
    if !m.customInk {
      _ = m.tone
      let now = m.tint.plain
      func list(_ c: RGB) -> [Double] { [c.x, c.y, c.z] }
      if m.matched { l.match = true }
      (l.colors, l.card) = ([list(now.main), list(now.second)], list(now.card))
      (l.theme, l.flip) = (nil, nil)
    }
    change(&l)
    m.look = l
  }
  private func swap() {
    if m.customInk { m.look.colors.reverse() } else { m.look.flip = m.look.flip == true ? nil : true }
  }
  private func well(_ name: String, _ pick: KeyPath<Inks, RGB>, _ set: @escaping (inout Look, [Double]) -> Void)
    -> some View
  {
    _ = m.tone
    let now = m.tint.plain[keyPath: pick]
    let bind = Binding<Color>(
      get: { Color(now) },
      set: {
        guard let c = NSColor($0).usingColorSpace(.sRGB) else { return }
        let v = [c.redComponent, c.greenComponent, c.blueComponent].map { clamp(Double($0)) }
        // The system panel echoes the colour it was opened with; that is not an edit.
        if zip(v, [now.x, now.y, now.z]).allSatisfy({ abs($0 - $1) < 0.003 }) { return }
        edit { set(&$0, v) }
      })
    return VStack(spacing: 6) {
      ColorPicker(name + " color", selection: bind, supportsOpacity: false).labelsHidden()
      Text(name).font(Skin.ui(10.5)).foregroundStyle(Skin.mute).accessibilityHidden(true)
    }.frame(maxWidth: .infinity)
  }
  private func frame(_ on: Bool, _ radius: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(
      on ? Skin.paper : Skin.line, lineWidth: on ? 2 : 1)
  }
  private func tile(_ t: Theme) -> some View {
    let on = m.theme?.name == t.name
    let i = t.tone.inks
    return Button { m.wear(t) } label: {
      VStack(spacing: 6) {
        ZStack {
          Halo(glow: t.tone.glow)
          HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("A").foregroundStyle(Color(i.main))
            Text("a").foregroundStyle(Color(i.second))
          }.font(.custom(face, fixedSize: 21)).tracking(-0.8)
        }.frame(height: 42).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
          .overlay(frame(on, 11))
        Text(t.name).font(Skin.ui(10.5, on ? .semibold : .regular)).lineLimit(1).fixedSize()
          .foregroundStyle(on ? Skin.paper : Skin.mute)
      }.contentShape(Rectangle())
    }.buttonStyle(Press()).accessibilityLabel(t.name + " theme")
      .accessibilityAddTraits(on ? .isSelected : [])
  }
  private var cover: some View {
    let tone = m.tint.cover.tone(m.look.mood ?? 0)
    let i = tone.inks
    return Button { m.wear(nil) } label: {
      ZStack(alignment: .leading) {
        Halo(glow: tone.glow)
        HStack(spacing: 11) {
          if let art = m.coverImage {
            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).frame(width: 40, height: 40)
              .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
          }
          HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("Album").foregroundStyle(Color(i.main))
            Text("colors").foregroundStyle(Color(i.second))
          }.font(.custom(face, fixedSize: 21)).tracking(-0.7)
          Spacer(minLength: 0)
        }.padding(.leading, m.coverImage == nil ? 16 : 9)
      }.frame(height: 58).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(frame(album, 13)).contentShape(Rectangle())
    }.buttonStyle(Press()).accessibilityLabel("Album colors")
      .accessibilityHint("Takes the lyric colors from the cover").accessibilityAddTraits(album ? .isSelected : [])
  }
  // The whole wheel at a glance, in the order the mix travels it.
  private var mix: some View {
    Button { m.wearMix() } label: {
      ZStack(alignment: .leading) {
        LinearGradient(colors: wheel.map { Color($0.glow[2]) }, startPoint: .leading, endPoint: .trailing)
        LinearGradient(colors: [.black.opacity(0.82), .black.opacity(0.30)], startPoint: .leading, endPoint: .trailing)
        Text(colorMix).font(.custom(face, fixedSize: 21)).tracking(-0.7).foregroundStyle(Skin.paper)
          .padding(.leading, 16)
      }.frame(height: 48).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(frame(m.mixing, 13)).contentShape(Rectangle())
    }.buttonStyle(Press()).help("Starts in the album's colors and slowly moves through all the others while the song plays.")
      .accessibilityLabel(colorMix).accessibilityAddTraits(m.mixing ? .isSelected : [])
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("LYRIC COLORS").font(Skin.ui(10.5, .semibold)).tracking(1.1).foregroundStyle(Skin.mute)
        Spacer()
        if m.customInk { Text("Custom").font(Skin.ui(11, .semibold)).foregroundStyle(Skin.paper) }
      }
      cover
      mix
      if m.level != .basic && (album || m.mixing || !m.matched) {
        // Moods shape whatever still comes from the album, letters or glow.
        Segments(items: moods, picked: m.look.mood ?? 0, tall: 34, fill: true) {
          m.look.mood = $0 == 0 ? nil : $0
        }.accessibilityElement(children: .contain).accessibilityLabel("Album mood")
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 11) {
        ForEach(m.shownThemes, id: \.name) { tile($0) }
      }
      if !album && m.level != .basic {
        Toggle(isOn: Binding(get: { m.matched }, set: { m.look.match = $0 })) {
          Text("Match background").frame(maxWidth: .infinity, alignment: .leading)
        }.toggleStyle(.switch).controlSize(.small).font(Skin.ui(12.5)).foregroundStyle(Skin.paper)
          .help("On: the glow takes these colors. Off: it keeps the album's.")
      }
      if m.level == .pro {
        HStack(alignment: .top, spacing: 4) {
          well("Lead", \.main) { $0.colors[0] = $1 }
          Button(action: swap) {
            Image(systemName: "arrow.left.arrow.right").font(.system(size: 11, weight: .semibold))
              .foregroundStyle(Skin.paper).frame(width: 28, height: 28)
              .background(Circle().fill(Skin.raised)).contentShape(Circle())
          }.buttonStyle(Press()).help("Swap lead and support").accessibilityLabel("Swap lead and support")
          well("Support", \.second) { $0.colors[1] = $1 }
          well("Card", \.card) { $0.card = $1 }
        }.padding(.top, 2)
        Dial(name: "Support strength", value: $m.look.gain, range: 0...1)
      }
    }
  }
}
private struct Press: ButtonStyle {
  @State private var over = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.brightness(over ? 0.06 : 0).scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(duration: 0.22), value: configuration.isPressed).onHover { over = $0 }
  }
}
