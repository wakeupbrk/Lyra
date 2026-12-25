import CryptoKit
import SwiftUI

// macOS has a heavy face for most scripts, but which one depends on the Mac. This optional set of
// open fonts, offered once, makes every language look the same everywhere. The files come from
// Google's font collection at one fixed revision, and only the exact files listed here are accepted.
struct PackFont {
  let id: String, file: String, size: Int, weight: Int, sha: String
  init(_ id: String, _ file: String, _ size: Int, _ weight: Int, _ sha: String) {
    (self.id, self.file, self.size, self.weight, self.sha) = (id, file, size, weight, sha)
  }
}
final class FontPack: ObservableObject {
  static let shared = FontPack()
  static let fonts = [
    PackFont("notosansjp", "NotoSansJP[wght].ttf", 9589900, 900, "c2f3b4d463500a2ddcd3849cded1fceeb9fd6d1c32e6cbecd568453ba50fc68f"),
    PackFont("mplusrounded1c", "MPLUSRounded1c-Black.ttf", 3635260, 0, "eedef669badebcf3b736253ea3d563e2a0ed97b82d39f0bded428d31f40dbf94"),
    PackFont("delagothicone", "DelaGothicOne-Regular.ttf", 2508848, 0, "4ff87a0965f1b0505e5a2c58424bc6ad3cff27e56a82f21c2fc9d6b0e3857ee2"),
    PackFont("notosanssc", "NotoSansSC[wght].ttf", 17772300, 900, "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da"),
    PackFont("zcoolkuaile", "ZCOOLKuaiLe-Regular.ttf", 1514968, 0, "812a6fc1fe54b6d73a419245c32dfeba8aa33104d5be90d1cf6af082007cb71d"),
    PackFont("notosanstc", "NotoSansTC[wght].ttf", 11941968, 900, "864727d210d54f2537bbe23b3a839436c3992af72de9322af5270897246bd44f"),
    PackFont("notosanskr", "NotoSansKR[wght].ttf", 10414588, 900, "194018e6b2b293a7964f037b25c0249ce1418bc9ab3c971060a03aa57861e252"),
    PackFont("jua", "Jua-Regular.ttf", 2119352, 0, "769677aef240bfc3b9965f2b50748075bff885e6c6992fc591a3fb268279f898"),
    PackFont("blackhansans", "BlackHanSans-Regular.ttf", 998424, 0, "31960809284026681774a8e52dc19ebcad26cf69b0ad9d560f288296fbb52739"),
    PackFont("cairo", "Cairo[slnt,wght].ttf", 599548, 900, "667c987182391c91f4e57a2f455b1794fb5e3ee6ca4ef3383e86bb690fa9c964"),
    PackFont("lalezar", "Lalezar-Regular.ttf", 290016, 0, "7b80807bc831f141de0f7dcf6816412bf0c548968d548c5156ca388733390ea9"),
    PackFont("rubik", "Rubik[wght].ttf", 359804, 900, "1b3a7437ba2af80e465e773ed60c5036d1ba6ace492d89046dbcf18fb31e4e88"),
    PackFont("heebo", "Heebo[wght].ttf", 122012, 900, "18f930b583fa8fe6b40b2f8263b7ac6afbac07adc91a12467874e7467d3ace30"),
    PackFont("kanit", "Kanit-Black.ttf", 176856, 0, "5d290c2cc9926764bd782aa6abc47a8f55bd64641d0afb56e115ee522698ee7e"),
    PackFont("prompt", "Prompt-Black.ttf", 176388, 0, "4fbb63f90ce9ea4214461942b521b13f6d2f7194a67de848363d829c3fdf3e66"),
    PackFont("poppins", "Poppins-Black.ttf", 153440, 0, "d82aaaf98a9283f9a8edd24e51173337d8eaf09e25cd3d98831f8ec8461748a1"),
    PackFont("baloo2", "Baloo2[wght].ttf", 683200, 800, "d47a6852548059b1db49a1319d06d499d546c3fa2237cf9eee9c43c8abb025c2"),
    PackFont("notosansbengali", "NotoSansBengali[wdth,wght].ttf", 463668, 900, "dcd42978094e584a849c84a51450eeac40c8826057d566ea6d4b9627a403a05a"),
    PackFont("notosanstamil", "NotoSansTamil[wdth,wght].ttf", 340668, 900, "aa3a9b321f4b0bb2c40203ffbde9af89713227866e0e13f76e5b9eeea727cf88"),
    PackFont("notosanstelugu", "NotoSansTelugu[wdth,wght].ttf", 888808, 900, "e618af7bf999df192ed4f388eba2e563f2b5015034e9cbb317b5bd793bd7334d"),
    PackFont("notosansgurmukhi", "NotoSansGurmukhi[wdth,wght].ttf", 268608, 900, "1e6f728fa620e566f842d81e220265813faa12771214765d289c98e035adc5f2"),
  ]
  static let total = fonts.reduce(0) { $0 + $1.size }
  static var home = root.appendingPathComponent("Fonts")
  static var base = "https://raw.githubusercontent.com/google/fonts/ba5b6e57f9ba58c967fbe54dafb5eaa12fcc77c9/ofl/"
  static private(set) var faces = [String: CTFontDescriptor]()
  static private(set) var version = 0  // counts changes, so shaped words are made again

  @Published var asking = false  // the card is open
  @Published private(set) var loading = false
  @Published private(set) var progress = 0.0
  @Published private(set) var problem: String?
  @Published private(set) var ready = false
  private var job: Task<Void, Never>?
  private static func missing() -> [PackFont] {
    fonts.filter {
      let at = home.appendingPathComponent($0.file).path
      return (try? FileManager.default.attributesOfItem(atPath: at)[.size] as? Int) != $0.size
    }
  }
  // Makes the files that are there available to the letters. They are never installed on the Mac.
  func load() {
    let gone = Set(Self.missing().map(\.id))
    var all = [String: CTFontDescriptor]()
    for f in Self.fonts where !gone.contains(f.id) {
      let url = Self.home.appendingPathComponent(f.file) as CFURL
      guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor])?.first else { continue }
      all[f.id] = f.weight == 0
        ? d
        : CTFontDescriptorCreateCopyWithAttributes(
          d, [kCTFontVariationAttribute: [0x7767_6874: f.weight]] as CFDictionary)
    }
    Self.faces = all
    Self.version += 1
    Faces.forget()
    ready = all.count == Self.fonts.count
  }
  static func face(_ id: String, _ size: CGFloat) -> NSFont? {
    faces[id].map { CTFontCreateWithFontDescriptor($0, size, nil) as NSFont }
  }
  // Once per Mac. A download that was cut short carries on at the next start.
  func greet() {
    let m = Model.shared
    guard !m.testing, !ready, !loading else { return }
    if m.light.fonts == nil { asking = true } else if m.light.fonts == 2 { start() }
  }
  func answer(_ yes: Bool) {
    if !Model.shared.testing {
      Model.shared.light.fonts = yes ? 2 : 1
      Model.shared.persist()
    }
    if yes { start() } else { asking = false }
  }
  func start() {
    guard !loading else { return }
    (loading, problem, progress) = (true, nil, 0)
    job = Task { @MainActor in
      do {
        try await fetch()
        load()
        if ready { asking = false } else { problem = "Some fonts could not be opened." }
      } catch {
        load()
        if !Task.isCancelled {
          problem = error is Refused
            ? "A file did not match and was not kept." : "The download stopped. Check your connection."
        }
      }
      loading = false
    }
  }
  func stop() {
    job?.cancel()
    if !Model.shared.testing {
      Model.shared.light.fonts = 1
      Model.shared.persist()
    }
    asking = false
  }
  func remove() {
    for f in Self.fonts { try? FileManager.default.removeItem(at: Self.home.appendingPathComponent(f.file)) }
    if !Model.shared.testing {
      Model.shared.light.fonts = 1
      Model.shared.persist()
    }
    load()
  }
  struct Refused: Error {}
  @MainActor private func fetch() async throws {
    try FileManager.default.createDirectory(at: Self.home, withIntermediateDirectories: true)
    let wanted = Self.missing()
    let before = Self.total - wanted.reduce(0) { $0 + $1.size }
    let setup = URLSessionConfiguration.ephemeral
    setup.httpAdditionalHeaders = ["User-Agent": "Vega"]
    setup.httpMaximumConnectionsPerHost = 3
    setup.timeoutIntervalForRequest = 30
    let session = URLSession(configuration: setup)
    defer { session.invalidateAndCancel() }
    let meter = Task { @MainActor in
      while !Task.isCancelled {
        let now = await session.allTasks.reduce(Int64(0)) { $0 + $1.countOfBytesReceived }
        progress = max(progress, min(0.99, Double(before + done + Int(now)) / Double(Self.total)))
        try? await Task.sleep(for: .milliseconds(150))
      }
    }
    done = 0
    defer { meter.cancel() }
    try await withThrowingTaskGroup(of: Int.self) { group in
      for f in wanted {
        group.addTask {
          let name = f.file.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(["-", "."]))!
          let (temp, reply) = try await session.download(from: URL(string: Self.base + f.id + "/" + name)!)
          defer { try? FileManager.default.removeItem(at: temp) }
          guard (reply as? HTTPURLResponse).map({ $0.statusCode == 200 }) ?? reply.url!.isFileURL else {
            throw URLError(.badServerResponse)
          }
          let data = try Data(contentsOf: temp)
          guard data.count == f.size,
            SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == f.sha
          else { throw Refused() }
          try data.write(to: Self.home.appendingPathComponent(f.file), options: .atomic)
          return f.size
        }
      }
      for try await n in group { done += n }
    }
  }
  private var done = 0
}
extension FontPack {
  static var megabytes: String { "\(Int((Double(total) / 1e6).rounded())) MB" }
}
private struct Meter: View {
  @ObservedObject var pack = FontPack.shared
  var body: some View {
    HStack(spacing: 12) {
      ProgressView(value: pack.progress).tint(Skin.coral)
      Text("\(Int(pack.progress * 100))%").font(Skin.ui(12, .medium)).monospacedDigit().foregroundStyle(Skin.paper)
        .frame(width: 38, alignment: .trailing)
    }
  }
}
// The one-time offer, over the Studio.
struct FontOffer: View {
  @ObservedObject var pack = FontPack.shared
  var body: some View {
    ZStack {
      Color.black.opacity(0.62)
      VStack(alignment: .leading, spacing: 16) {
        Text("あ 한 文 ش ש ก अ").font(.system(size: 30, weight: .black)).foregroundStyle(Skin.coral)
          .environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
        Headline(plain: "Lyrics in every ", hot: "language", size: 24)
        Text(
          "Get matching bold fonts for Japanese, Chinese, Korean, Arabic, Hebrew, Thai and Indian languages. It's one \(FontPack.megabytes) download of free fonts from Google's collection on GitHub. Only Vega uses them."
        ).font(Skin.ui(13)).foregroundStyle(Skin.mute).lineSpacing(2.5).fixedSize(horizontal: false, vertical: true)
        if pack.loading { Meter() }
        if let p = pack.problem { Text(p).font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.coral) }
        HStack(spacing: 8) {
          if pack.loading {
            Button("Keep going in the background") { pack.asking = false }.buttonStyle(Pill())
            Button("Cancel") { pack.stop() }.buttonStyle(Pill())
          } else {
            Button(pack.problem == nil ? "Download fonts" : "Try again") { pack.answer(true) }
              .buttonStyle(Pill(hot: true)).keyboardShortcut(.defaultAction)
            Button("Not now") { pack.answer(false) }.buttonStyle(Pill()).keyboardShortcut(.cancelAction)
          }
        }.padding(.top, 2)
        Text("Without them, Vega uses the fonts that come with your Mac. You can change this in the Look tab, in Medium or Pro.")
          .font(Skin.ui(11.5)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      }.padding(28).frame(width: 452)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Skin.panel))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Skin.line))
    }.accessibilityAddTraits(.isModal)
  }
}
// The same choice in the Look tab.
struct FontRow: View {
  @ObservedObject var pack = FontPack.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Language fonts").font(Skin.ui(12)).foregroundStyle(Skin.mute)
        Spacer()
        if pack.loading {
          Button("Cancel") { pack.stop() }.buttonStyle(Pill())
        } else if pack.ready {
          Button("Remove") { pack.remove() }.buttonStyle(Pill())
        } else {
          Button("Download, \(FontPack.megabytes)") { pack.answer(true) }.buttonStyle(Pill())
        }
      }
      if pack.loading { Meter() }
      if let p = pack.problem, !pack.loading { Text(p).font(Skin.ui(12)).foregroundStyle(Skin.coral) }
    }.help("Matching bold fonts for Japanese, Chinese, Korean, Arabic, Hebrew, Thai and Indian languages.")
  }
}
