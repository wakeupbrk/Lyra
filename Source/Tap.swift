import QuartzCore
import SwiftUI

// Where the words of a song are pasted, fixed and tapped along to. The timing itself is in Spelling.swift.
struct Tapper: View {
  @ObservedObject var m = Model.shared
  let song: Track
  @State var text: String
  @State var taps: Tapping?
  @State var lineup: Lineup?
  var close: () -> Void = {}
  @FocusState private var ready: Bool

  private var here: Bool { m.track?.id == song.id }
  private func search() {
    var c = URLComponents(string: "https://duckduckgo.com/")!
    c.queryItems = [URLQueryItem(name: "q", value: "\(song.artist) \(song.name) paroles lyrics كلمات")]
    if let u = c.url { NSWorkspace.shared.open(u) }
  }
  private func youtube() {
    var c = URLComponents(string: "https://www.youtube.com/results")!
    c.queryItems = [URLQueryItem(name: "search_query", value: "\(song.artist) \(song.name)")]
    if let u = c.url { NSWorkspace.shared.open(u) }
  }
  private var long: String { song.length.map { String(format: " (%d:%02d)", Int($0) / 60, Int($0) % 60) } ?? "" }
  private func keep(_ file: String) {
    do {
      try file.write(to: m.file(song), atomically: true, encoding: .utf8)
      if here {
        m.nudge = 0
        m.load()
      }
      close()
    } catch { m.status = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(song.name + " · " + song.artist).font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.mute).lineLimit(1)
      Headline(plain: lineup != nil ? "Line it " : taps != nil ? "Tap " : "The ", hot: lineup != nil ? "up" : taps != nil ? "along" : "words", size: 32).padding(.top, 5)
      if let l = lineup { match(l) } else if let t = taps { stage(t) } else { page }
    }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 22).frame(width: 560, height: 560, alignment: .top)
      .background(Skin.panel).environment(\.colorScheme, .dark)
  }
  private var page: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Paste the words here, one line for each line that is sung. Or on YouTube, pick a video about as long as the song\(long), open Show transcript, and copy it all with its times. Those are a computer's guess, so fix what it misheard.")
        .font(Skin.ui(12.5)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      TextEditor(text: $text).font(Skin.ui(14)).foregroundStyle(Skin.paper).scrollContentBackground(.hidden)
        .multilineTextAlignment(rightToLeft(text) ? .trailing : .leading).padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityLabel("The words of the song")
      HStack {
        Button("Search the web", action: search).buttonStyle(Pill()).help("Opens your browser with the singer and the title.")
        Button("YouTube", action: youtube).buttonStyle(Pill()).help("Finds the video. Its transcript is under Show transcript in the description.")
        Spacer()
        Button("Next") {
          lineup = Lineup(text)
          if lineup == nil { taps = Tapping(text) }
        }.buttonStyle(Pill(hot: true)).disabled(Tapping(text).rows.count < 2)
      }
    }.padding(.top, 10)
  }
  // Pasted times. The words follow the song, and one press moves all of them into place.
  private func match(_ l: Lineup) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(
        here
          ? "Play the song and watch. If the lines come too early or too late, press Space the moment one begins and the rest follow."
          : "Another song is playing. Go back to this one to continue."
      ).font(Skin.ui(12.5)).foregroundStyle(here ? Skin.mute : Skin.coral).fixedSize(horizontal: false, vertical: true)
      TimelineView(.periodic(from: .now, by: 0.05)) { _ in
        let k = l.now(here ? m.heard : 0)
        VStack(spacing: 16) {
          Text(k > 0 ? l.rows[k - 1] : " ").font(Skin.ui(15)).foregroundStyle(Skin.mute).lineLimit(1)
          Text(k < 0 ? "…" : l.rows[k]).font(Skin.head(30)).foregroundStyle(Skin.paper)
            .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.5).frame(height: 116)
          Text(k + 1 < l.rows.count ? l.rows[k + 1] : " ").font(Skin.ui(15)).foregroundStyle(Skin.mute).lineLimit(1)
        }.padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
      }.background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
      HStack(spacing: 8) {
        Button("−½ s") { lineup?.shift -= 0.5 }.buttonStyle(Pill()).help("Earlier")
        Button("+½ s") { lineup?.shift += 0.5 }.buttonStyle(Pill()).help("Later")
        Text(abs(l.shift) < 0.05 ? "As pasted" : String(format: "%.1f s %@", abs(l.shift), l.shift > 0 ? "later" : "earlier"))
          .monospacedDigit().font(Skin.ui(12.5)).foregroundStyle(Skin.mute)
        Spacer()
        Button("Edit words") { lineup = nil }.buttonStyle(Pill())
        Button("Save") { keep(l.file) }.buttonStyle(Pill(hot: true))
      }
    }.padding(.top, 10).focusable().focusEffectDisabled().focused($ready).onAppear { ready = true }
      .onKeyPress(.space, phases: .down) { _ in
        if here, m.track?.playing == true { lineup?.here(m.heard) }
        return .handled
      }
  }
  private func stage(_ t: Tapping) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(
        here
          ? "Play the song from the start. Press Space the moment each line begins, and Delete to undo."
          : "Another song is playing. Go back to this one to continue."
      ).font(Skin.ui(12.5)).foregroundStyle(here ? Skin.mute : Skin.coral).fixedSize(horizontal: false, vertical: true)
      VStack(spacing: 16) {
        Text(t.next > 0 ? t.rows[t.next - 1] : " ").font(Skin.ui(15)).foregroundStyle(Skin.mute).lineLimit(1)
        Text(t.done ? "That's all of them" : t.rows[t.next]).font(Skin.head(30)).foregroundStyle(Skin.paper)
          .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.5).frame(height: 116)
        Text(t.next + 1 < t.rows.count ? t.rows[t.next + 1] : " ").font(Skin.ui(15)).foregroundStyle(Skin.mute).lineLimit(1)
      }.padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .contentShape(Rectangle()).onTapGesture { tap() }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
      HStack(spacing: 8) {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
          let s = here ? Int(m.heard) : 0
          Text(String(format: "%d:%02d", s / 60, s % 60) + "  ·  \(t.next) of \(t.rows.count)").monospacedDigit()
            .font(Skin.ui(12.5)).foregroundStyle(Skin.mute)
        }
        Spacer()
        Button("Edit words") { taps = nil }.buttonStyle(Pill())
        Button("Start over") { taps?.again() }.buttonStyle(Pill()).disabled(t.next == 0)
        Button("Save") { keep(t.file) }.buttonStyle(Pill(hot: true)).disabled(t.next < 2)
      }
    }.padding(.top, 10).focusable().focusEffectDisabled().focused($ready).onAppear { ready = true }
      .onKeyPress(.space, phases: .down) { _ in
        tap()
        return .handled
      }
      .onKeyPress(.delete, phases: .down) { _ in
        taps?.back()
        return .handled
      }
  }
  private func tap() { if here, m.track?.playing == true { taps?.tap(m.heard) } }
}
extension Model {
  // Where the sound is right now, without the correction made by hand for this song.
  var heard: Double { max(0, (player?.currentTime ?? head.time(CACurrentMediaTime())) - wait + nudge) }
}
