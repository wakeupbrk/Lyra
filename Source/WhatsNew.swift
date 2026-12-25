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
  var note: String?  // one line beside the version
  var groups: [Group]

  static let current: News? = Bundle.main.url(forResource: "News", withExtension: "json")
    .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(News.self, from: $0) }
    .flatMap { $0.version == running ? $0 : nil }
  private static let key = "seenVersion"
  // Shown once for every version, the very first one included: that page says what Vega is.
  static func due(_ seen: String?, _ now: String) -> Bool { seen != now }
  private(set) static var waiting = false
  static func arrive() {
    waiting = current != nil && due(UserDefaults.standard.string(forKey: key), running)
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
  static let size = CGSize(width: 780, height: 770)
  private func row(_ i: News.Item) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: i.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Skin.paper)
        .frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.10))).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(i.name).font(Skin.ui(13.5, .semibold)).foregroundStyle(Skin.paper)
        Text(i.text).font(Skin.ui(12)).foregroundStyle(Skin.paper.opacity(0.68)).lineSpacing(1.5)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }.accessibilityElement(children: .combine)
  }
  var body: some View {
    ZStack(alignment: .bottom) {
      // The title sings itself.
      Playing(show: .meet).accessibilityElement().accessibilityLabel(news.title).accessibilityAddTraits(.isHeader)
      VStack(alignment: .leading, spacing: 18) {
        ForEach(news.groups, id: \.name) { g in
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 26, alignment: .top), GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: 15) {
            ForEach(g.items, id: \.name) { row($0) }
          }
        }
        HStack {
          Text(["Vega \(news.version)", news.note].compactMap { $0 }.joined(separator: "  ·  ")).font(Skin.ui(12, .medium)).foregroundStyle(Skin.paper.opacity(0.55))
          Spacer()
          Button("Continue", action: close).buttonStyle(Pill(hot: true)).keyboardShortcut(.defaultAction)
        }
      }.padding(22).glass(26, 0.45).padding(14)
    }.frame(width: Self.size.width, height: Self.size.height).environment(\.colorScheme, .dark)
  }
}
