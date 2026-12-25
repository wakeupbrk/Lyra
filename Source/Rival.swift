import AppKit
import SwiftUI

// Vega grew out of Lyra and lives beside it. With both open, both put lyrics on the desktop. Which one stays is
// for the person to say, so Vega only mentions it and offers to close the other.
final class Rival: ObservableObject {
  static let shared = Rival()
  var id = family
  @Published private(set) var open = false
  @Published var fine = false  // "leave both open", until Vega starts again
  private var seen = [NSObjectProtocol]()
  private init() {
    // Checks don't depend on what else is running; --rival draws them with the note.
    if CommandLine.arguments.contains("--check") {
      open = CommandLine.arguments.contains("--rival")
      return
    }
    watch()
  }
  func watch() {
    look()
    for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
      seen.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        self?.look()
        // Its helper goes a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.look() }
      })
    }
  }
  var running: [NSRunningApplication] {
    // Lyra asks the players through a helper of its own, which goes when Lyra goes. The first to start is the app.
    // Vega has the same name inside macOS, so it is told apart by its program.
    let all = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { !$0.isTerminated && $0.executableURL?.lastPathComponent != "Vega" }
    return all.min { ($0.launchDate ?? .distantFuture, $0.processIdentifier) < ($1.launchDate ?? .distantFuture, $1.processIdentifier) }.map { [$0] } ?? []
  }
  private func look() {
    let now = !running.isEmpty
    if now != open { withAnimation(.spring(duration: 0.4)) { open = now } }
  }
  // Only ever on a click. It closes the ordinary way, so nothing of Lyra's is lost.
  func quit() { running.forEach { $0.terminate() } }
}
struct RivalNote: View {
  var small = false
  @ObservedObject private var rival = Rival.shared
  var body: some View {
    if rival.open && !rival.fine {
      HStack(spacing: 11) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Lyra is open too").font(Skin.ui(13, .semibold)).foregroundStyle(Skin.paper)
          Text(small ? "Both may show lyrics." : "Both may show lyrics on your desktop.").font(Skin.ui(11.5)).foregroundStyle(Skin.paper.opacity(0.62))
        }.fixedSize()
        if small { Spacer(minLength: 0) }
        Button("Quit Lyra") { rival.quit() }.buttonStyle(Pill()).help("You can open it again at any time.")
        Button { withAnimation(.spring(duration: 0.4)) { rival.fine = true } } label: {
          Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Skin.paper.opacity(0.62)).frame(width: 26, height: 34)
            .contentShape(Rectangle())
        }.buttonStyle(Sink()).help("Leave both open").accessibilityLabel("Leave both open")
      }.padding(.leading, small ? 14 : 16).padding(.trailing, 9).frame(height: 54)
        .modifier(NoteBack(small: small)).transition(.move(edge: .bottom).combined(with: .opacity))
    }
  }
}
private struct NoteBack: ViewModifier {
  let small: Bool
  func body(content: Content) -> some View {
    if small { content.background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07))) } else { content.glass(18) }
  }
}
