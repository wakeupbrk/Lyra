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
  var hot = false, wide = false
  @State private var over = false
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(Skin.ui(12, .semibold)).lineLimit(1).fixedSize()
      .padding(.horizontal, 15).frame(maxWidth: wide ? .infinity : nil).frame(height: 34)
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
  var clear = false  // on glass, which brings its own ground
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
    }.padding(4).background(Capsule().fill(clear ? .clear : Skin.raised))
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
@main struct Entry {
  @MainActor static func main() {
    if !CommandLine.arguments.contains("--probe") {
      for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
      if !CommandLine.arguments.contains("--check") {
        Arrival.rename()
        #if !RELEASE
        // --moved file: after an update, says where it runs now and stops there.
        if let k = CommandLine.arguments.firstIndex(of: "--moved") {
          try? (Bundle.main.bundlePath + " " + CommandLine.arguments.dropFirst(k + 1).joined(separator: " ")).write(toFile: CommandLine.arguments[k + 1], atomically: true, encoding: .utf8)
          return
        }
        #endif
        Arrival.signUp()
        Arrival.settle()
        FontPack.shared.load()
      }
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
      var post = Postman()
      while getppid() == parent && parent != 1 {
        autoreleasepool {
          let pace = CommandLine.arguments.last.flatMap(Double.init) ?? 0.3
          let tube = CommandLine.arguments.contains("tube") ? YouTube.shared.track(pace) : nil
          let value = detect(CommandLine.arguments.contains("yes"), tube: tube)
          if let data = try? JSONEncoder().encode(post.pack(value)) {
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
