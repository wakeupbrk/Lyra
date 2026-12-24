import SwiftUI

// What changed in this version. Release/News.json is the only place it is written down: the panel
// here, the update window and the release page all come from it.
private let running = version
struct News: Decodable {
  struct Item: Decodable { var icon, name, text: String }
  struct Group: Decodable {
    var name: String
    var items: [Item]
  }
  var version, title: String
  var groups: [Group]

  static let current: News? = Bundle.main.url(forResource: "News", withExtension: "json")
    .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(News.self, from: $0) }
    .flatMap { $0.version == running ? $0 : nil }
  private static let key = "seenVersion"
  // Shown once after an update. Somebody opening Lyra for the first time has nothing to catch up on.
  static func due(_ seen: String?, _ used: Bool, _ now: String) -> Bool { seen.map { $0 != now } ?? used }
  private(set) static var waiting = false
  static func arrive() {
    let used = FileManager.default.fileExists(atPath: root.appendingPathComponent("Look.json").path)
    waiting = current != nil && due(UserDefaults.standard.string(forKey: key), used, running)
    if !waiting { read() }
  }
  static func read() {
    waiting = false
    UserDefaults.standard.set(running, forKey: key)
  }
}
struct WhatsNew: View {
  let news: News
  var close: () -> Void = {}
  private func row(_ i: News.Item) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Image(systemName: i.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Skin.coral)
        .frame(width: 34, height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.07)))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(i.name).font(Skin.ui(13.5, .semibold)).foregroundStyle(Skin.paper)
        Text(i.text).font(Skin.ui(12.5)).foregroundStyle(Skin.mute).lineSpacing(1.5)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }.accessibilityElement(children: .combine)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("What's new in Lyra \(news.version)").font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.mute)
      Headline(plain: news.title.split(separator: " ").dropLast().joined(separator: " ") + " ",
        hot: String(news.title.split(separator: " ").last ?? ""), size: 32).padding(.top, 5)
      ForEach(news.groups, id: \.name) { g in
        Text(g.name).font(Skin.ui(12.5, .semibold)).foregroundStyle(Skin.paper).padding(.top, 20)
          .padding(.bottom, 11).accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: 12) { ForEach(g.items, id: \.name) { row($0) } }
      }
      HStack {
        Link("All versions", destination: URL(string: "https://github.com/wakeupbrk/Lyra/releases")!)
          .font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.mute)
        Spacer()
        Button("Continue", action: close).buttonStyle(Pill(hot: true)).keyboardShortcut(.defaultAction)
      }.padding(.top, 20)
    }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 22).frame(width: 500)
      .background(Skin.panel).environment(\.colorScheme, .dark)
  }
}
