import SwiftUI

// Vega Sync: lining up the words of a YouTube song by ear, see Listen.swift. It needs a macOS
// permission that sounds alarming, so the reason for it always comes before the question.
extension Model {
  // Once, when the window is open and a song from YouTube is on. Later it is only a switch.
  func offerSync() {
    guard !testing, Listener.able, !listens, youtube, light.offered != true, track?.source == "YouTube" else { return }
    syncAsking = true
  }
  func answerSync(_ yes: Bool) {
    light.offered = true
    persist()
    syncAsking = false
    guard yes else { return }
    listens = true
    if !testing { Tap.ask() }
  }
}
struct SyncOffer: View {
  @ObservedObject var m = Model.shared
  private func row(_ icon: String, _ name: String, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 13) {
      Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Skin.coral)
        .frame(width: 34, height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.07)))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(name).font(Skin.ui(13.5, .semibold)).foregroundStyle(Skin.paper)
        Text(text).font(Skin.ui(12.5)).foregroundStyle(Skin.mute).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
      }
    }.accessibilityElement(children: .combine)
  }
  var body: some View {
    ZStack {
      Color.black.opacity(0.62)
      VStack(alignment: .leading, spacing: 16) {
        Headline(plain: "Vega is best with ", hot: "Vega Sync", size: 26)
        Text("Lyrics for YouTube songs are often a little early or late. Vega Sync listens to the song for a moment and moves the words to where they are sung.")
          .font(Skin.ui(13)).foregroundStyle(Skin.mute).lineSpacing(2.5).fixedSize(horizontal: false, vertical: true)
        row("hand.raised.fill", "macOS will ask for permission", "Turning it on requests access to record system audio. Choose Allow, or Vega can't hear the song.")
        row("lock.fill", "It stays on this Mac", "Vega only listens to the browser that plays the song, and stops once the words fit. Nothing is saved or sent.")
        HStack(spacing: 8) {
          Button("Turn on Vega Sync") { m.answerSync(true) }.buttonStyle(Pill(hot: true)).keyboardShortcut(.defaultAction)
          Button("Not now") { m.answerSync(false) }.buttonStyle(Pill()).keyboardShortcut(.cancelAction)
        }.padding(.top, 2)
        Text("You can change this at any time in Vega's settings.").font(Skin.ui(11.5)).foregroundStyle(Skin.mute)
      }.padding(28).frame(width: 470)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Skin.panel))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Skin.line))
    }.accessibilityAddTraits(.isModal)
  }
}
// The switch. Turning it on goes through the panel above.
struct SyncRow: View {
  @ObservedObject var m = Model.shared
  static let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(isOn: Binding(get: { m.listens }, set: { if $0 { m.syncAsking = true } else { m.listens = false } })) {
        Text("Vega Sync").frame(maxWidth: .infinity, alignment: .leading)
      }
        .toggleStyle(.switch).controlSize(.small)
      Text(
        m.listens
          ? "Listens to a YouTube song for a moment when it starts, and after a pause or jump, and moves the words to where they are sung. Only when it is sure, and never over your own setting."
          : "Moves the words of YouTube songs to where they are sung. Turning it on requests permission to record system audio."
      ).font(Skin.ui(12)).foregroundStyle(Skin.mute).fixedSize(horizontal: false, vertical: true)
      if m.listens, !m.earNote.isEmpty {
        Text(m.earNote).font(Skin.ui(12, .medium)).foregroundStyle(Skin.paper).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
          if m.quiet { Button("Open System Settings") { NSWorkspace.shared.open(Self.settings) }.buttonStyle(Pill()) }
          if m.ear.state != .listening { Button("Listen again") { m.listenAgain() }.buttonStyle(Pill()) }
        }
      }
    }
  }
}
