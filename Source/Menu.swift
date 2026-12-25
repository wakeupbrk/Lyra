import AppKit
import ServiceManagement
import SwiftUI

// Vega lives in the menu bar. The Studio is a window that can come and go; closing it leaves
// the lyrics running, and only Quit ends the app.
final class Shell: NSObject, ObservableObject, NSApplicationDelegate, NSWindowDelegate,
  NSPopoverDelegate
{
  static let shared = Shell()
  @Published var studioOpen = false
  private var item: NSStatusItem!
  private var studio: NSWindow?
  private var news: NSWindow?, tapper: NSWindow?
  private var popover = NSPopover()
  private var outside: Any?
  var watching: Bool { studioOpen || popover.isShown || tapper?.isVisible == true }

  func applicationDidFinishLaunching(_ note: Notification) {
    let event = NSAppleEventManager.shared().currentAppleEvent
    let atLogin =
      event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    News.arrive()
    let model = Model.shared
    NSApp.appearance = NSAppearance(named: .darkAqua)
    NSApp.mainMenu = menu()
    Engine.shared.start()
    model.start()
    _ = EscapeKey.shared.arm()
    Updates.shared.start()

    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.autosaveName = "Vega"
    let mark = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Vega")
    item.button?.image = mark?.withSymbolConfiguration(.init(pointSize: 14, weight: .bold))
    item.button?.toolTip = "Vega"
    item.button?.target = self
    item.button?.action = #selector(togglePanel)

    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard e.keyCode == 53 else { return e }
      if self?.popover.isShown == true {
        self?.closePanel()
        return nil
      }
      if model.mode != 0 {
        model.show(0)
        return nil
      }
      return e
    }
    // At login it goes straight to the menu bar, without a window in the way.
    // --quiet does the same: open -g -a Vega --args --quiet
    if !atLogin, !CommandLine.arguments.contains("--quiet") { openStudio() }
  }
  func applicationDidResignActive(_ note: Notification) {
    if Model.shared.mode == 2 { Model.shared.show(0) }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }
  // Opening Vega again from Finder, Spotlight or the Dock.
  func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openStudio()
    return false
  }
  func applicationWillTerminate(_ note: Notification) {
    let model = Model.shared
    if model.probe?.isRunning == true { model.probe?.terminate() }
    model.show(0)
    EscapeKey.shared.release()
    model.persist()
  }

  @objc func openStudio() {
    closePanel()
    if Model.shared.mode == 2 { Model.shared.show(0) }
    if studio == nil {
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1280, height: 810),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered, defer: false)
      w.title = "Vega"
      w.titleVisibility = .hidden
      w.titlebarAppearsTransparent = true
      w.isReleasedWhenClosed = false
      w.backgroundColor = .black
      w.tabbingMode = .disallowed
      w.delegate = self
      w.contentView = NSHostingView(rootView: Studio())
      w.center()
      w.setFrameAutosaveName("Studio")
      studio = w
    }
    // A Dock icon and app menus only while there is a window to go with them.
    NSApp.setActivationPolicy(.regular)
    if studio?.isMiniaturized == true { studio?.deminiaturize(nil) }
    studio?.makeKeyAndOrderFront(nil)
    NSApp.activate()
    studioOpen = true
    Model.shared.hurry()
    // The page about this version stays in front of the window, also when the Dock icon is clicked.
    if News.waiting { openNews() } else if news?.isVisible == true { news?.makeKeyAndOrderFront(nil) }
  }
  @objc func openNews() {
    guard let current = News.current else { return }
    closePanel()
    if Model.shared.mode == 2 { Model.shared.show(0) }
    News.read()
    if news == nil {
      let w = NSWindow(
        contentRect: NSRect(origin: .zero, size: WhatsNew.size), styleMask: [.titled, .closable, .fullSizeContentView],
        backing: .buffered, defer: false)
      w.title = "What's New"
      w.titleVisibility = .hidden
      w.titlebarAppearsTransparent = true
      w.isMovableByWindowBackground = true
      w.isReleasedWhenClosed = false
      w.backgroundColor = .black
      w.tabbingMode = .disallowed
      let view = NSHostingView(rootView: WhatsNew(news: current) { [weak self] in
        self?.news?.close()
        if Model.shared.track == nil { Model.shared.origin = CACurrentMediaTime() }  // the showreel begins now
      }.ignoresSafeArea())
      view.sizingOptions = []
      w.contentView = view
      w.setContentSize(WhatsNew.size)
      w.center()
      w.delegate = self
      news = w
    }
    news?.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }
  // Writing down when each line of the current song is sung.
  func openTapper() {
    let m = Model.shared
    guard let song = m.track else { return }
    m.preview = false
    tapper?.close()
    let w = NSWindow(
      contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    w.title = "Time the Words"
    w.titleVisibility = .hidden
    w.titlebarAppearsTransparent = true
    w.isMovableByWindowBackground = true
    w.isReleasedWhenClosed = false
    w.backgroundColor = .black
    w.tabbingMode = .disallowed
    let view = NSHostingView(rootView: Tapper(song: song, text: m.untimed ?? "") { [weak self] in self?.tapper?.close() }.ignoresSafeArea())
    w.contentView = view
    w.setContentSize(view.fittingSize)
    w.center()
    w.delegate = self
    tapper = w
    w.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }
  @objc func closeStudio() { studio?.close() }
  func windowWillClose(_ note: Notification) {
    guard let w = note.object as? NSWindow else { return }
    if w === news || w === tapper {
      // Closed for good: the page has a moving picture in it, which would stay in memory.
      if w === news { news = nil } else { tapper = nil }
      DispatchQueue.main.async { w.contentView = nil }
    }
    guard w === studio else { return }
    Model.shared.persist()
    studio = nil
    studioOpen = false
    // Let AppKit finish closing before the previews are torn down.
    DispatchQueue.main.async {
      w.contentView = nil
      if self.studio == nil { NSApp.setActivationPolicy(.accessory) }
    }
  }

  func showPanel() { if !popover.isShown { openPanel() } }
  @objc func togglePanel() {
    if popover.isShown { closePanel() } else { openPanel() }
  }
  private func openPanel() {
    guard let button = item.button else { return }
    Model.shared.hurry()
    // A new one every time: a closed one keeps its window and the picture of it.
    popover = NSPopover()
    popover.behavior = .transient
    popover.hasFullSizeContent = true
    popover.delegate = self
    let host = NSHostingController(rootView: MenuPanel())
    host.sizingOptions = .preferredContentSize
    popover.contentViewController = host
    popover.animates = true
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    // Later size changes, such as another level, land at once instead of sliding past the content.
    popover.animates = false
    host.view.window?.makeKey()
    // A menu bar app is often not the active one, so clicks elsewhere have to be watched for.
    outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in self?.closePanel()
    }
  }
  func closePanel() { if popover.isShown { popover.performClose(nil) } }
  func popoverDidClose(_ note: Notification) {
    if let outside { NSEvent.removeMonitor(outside) }
    outside = nil
    popover.contentViewController = nil
    popover = NSPopover()
    Model.shared.persist()
  }

  @objc func checkUpdates() { Updates.shared.check() }
  private func menu() -> NSMenu {
    let bar = NSMenu()
    func add(_ title: String, _ rows: [(String, Selector?, String)]) {
      let m = NSMenu(title: title)
      for (name, act, key) in rows {
        m.addItem(name == "-" ? .separator() : NSMenuItem(title: name, action: act, keyEquivalent: key))
      }
      let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      top.submenu = m
      bar.addItem(top)
      if title == "Window" { NSApp.windowsMenu = m }
    }
    add(
      "Vega",
      [
        ("About Vega", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
        ("What's New", #selector(openNews), ""), ("Check for Updates…", #selector(checkUpdates), ""), ("-", nil, ""),
        ("Hide Vega", #selector(NSApplication.hide(_:)), "h"), ("-", nil, ""),
        ("Quit Vega", #selector(NSApplication.terminate(_:)), "q"),
      ])
    add("File", [("Close Window", #selector(NSWindow.performClose(_:)), "w")])
    add(
      "Edit",
      [
        ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("-", nil, ""),
        ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
        ("Paste", #selector(NSText.paste(_:)), "v"),
        ("Select All", #selector(NSText.selectAll(_:)), "a"),
      ])
    add(
      "Window",
      [
        ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ("Zoom", #selector(NSWindow.performZoom(_:)), ""),
      ])
    return bar
  }
}

struct PanelCanvas: NSViewRepresentable {
  func makeNSView(context: Context) -> Stage { Stage(false) }
  func updateNSView(_ view: Stage, context: Context) {}
}
struct MenuPanel: View {
  @ObservedObject var m = Model.shared
  @ObservedObject var shell = Shell.shared
  @State private var tab: Int
  init(tab: Int = 0) { _tab = State(initialValue: tab) }
  @State private var login = SMAppService.mainApp.status == .enabled
  @State private var loginNote: String?
  @State private var updates = Updates.ready ? Updates.shared.mode : 1
  @ObservedObject var engine = Engine.shared
  private var output: Int { m.light.output ?? 3 }

  private func rule() -> some View { Rectangle().fill(Skin.line).frame(height: 1) }
  private var state: (String, Color) {
    if m.mode == 0 { return ("Off", Skin.mute) }
    if m.window == nil { return ("Waiting for music", Skin.mute) }
    return (m.mode == 1 ? "On screen" : "On \(modes[m.mode].lowercased())", Skin.coral)
  }
  private var header: some View {
    HStack(spacing: 8) {
      Image(systemName: "sparkle").font(.system(size: 13, weight: .bold)).foregroundStyle(Skin.paper)
      Text("Vega").font(Skin.ui(16, .bold)).tracking(-0.4).foregroundStyle(Skin.paper)
      Spacer()
      Circle().fill(state.1).frame(width: 6, height: 6)
      Text(state.0).font(Skin.ui(11.5)).foregroundStyle(Skin.mute).lineLimit(1)
      Toggle(
        "Show lyrics",
        isOn: Binding(
          get: { m.mode != 0 },
          set: { on in
            if on && output == 2 { shell.closePanel() }
            m.ask(on ? output : 0)
          })
      ).labelsHidden().toggleStyle(.switch).help("Show lyrics on your screen, \(EscapeKey.label)")
    }
  }
  // The picture, with the song that is on in its corner.
  private var stage: some View {
    PanelCanvas().frame(height: m.level == .basic ? 176 : 148)
      .overlay(alignment: .bottom) {
        ZStack(alignment: .bottomLeading) {
          LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).frame(height: 84)
          HStack(spacing: 9) {
            if let art = m.coverImage {
              Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 1) {
              Text(m.track?.name ?? "Play a song").font(Skin.ui(12.5, .semibold)).foregroundStyle(Skin.paper)
              Text([m.track?.artist, m.status].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(Skin.ui(11)).foregroundStyle(Skin.paper.opacity(0.65))
            }.lineLimit(1)
          }.padding(10)
        }.allowsHitTesting(false)
      }
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Skin.line))
  }
  private var tabs: some View {
    VStack(spacing: 0) {
      HStack(spacing: 20) {
        ForEach(0..<2, id: \.self) { i in
          Button {
            tab = i
          } label: {
            Text(["Lyrics", "Preferences"][i]).font(Skin.ui(13, .semibold))
              .foregroundStyle(tab == i ? Skin.coral : Skin.mute).padding(.bottom, 9)
              .overlay(alignment: .bottom) {
                Capsule().fill(tab == i ? Skin.coral : .clear).frame(height: 2)
              }.contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(tab == i ? .isSelected : [])
        }
        Spacer()
      }
      rule()
    }
  }
  // One tidy row: the whole width opens the menu, and every value ends on the same line.
  private func choice(_ name: String, _ value: String, _ items: @escaping () -> [[Item]]) -> some View {
    Drop(name: name, value: value, items: items) {
      HStack(spacing: 7) {
        Text(name).foregroundStyle(Skin.mute)
        Spacer(minLength: 12)
        Text(value).fontWeight(.medium).foregroundStyle(Skin.paper).lineLimit(1)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
          .foregroundStyle(Skin.mute)
      }.font(Skin.ui(12.5)).padding(.horizontal, 12).frame(height: m.level == .basic ? 32 : 30)
    }
  }
  private var hair: some View { rule().padding(.leading, 12) }
  private var choices: some View {
    VStack(spacing: 0) {
      choice("Look", m.lookName) { m.lookItems }
      if m.level != .basic {
        hair
        choice("Motion", m.look.style == 0 ? "Auto" : styles[m.look.style]) { m.styleItems }
        hair
        choice("Velocity", m.velocityName) { m.velocityItems }
        hair
        choice("Font", m.fontName) { m.fontItems() }
        hair
        choice("Material", m.look.finish.map { finish($0).name } ?? "Auto") { m.stuffItems }
      }
      hair
      choice("Colors", m.customInk ? "Custom" : m.look.theme ?? "Album") { m.colorItems }
      hair
      // Floating lyrics have nothing behind them.
      choice("Background", output == 1 ? "None while floating" : m.rotating ? "Auto" : scenes[m.light.scene].name) { m.sceneItems }
        .disabled(output == 1)
      hair
      choice("Visualizer", output == 1 ? "None while floating" : m.visualName) { m.visualItems }.disabled(output == 1)
    }.background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.055)))
  }
  @ViewBuilder private var dials: some View {
    let pro = m.level == .pro
    LazyVGrid(
      columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 2), spacing: 12
    ) {
      if output == 1 {
        Dial(name: "Size", value: $m.light.scale, range: 0.35...1.6)
        Dial(
          name: "Height", value: $m.light.y, range: -0.4...0.4,
          show: { abs($0) < 0.02 ? "Middle" : $0 < 0 ? "Higher" : "Lower" })
        if pro {
          Dial(
            name: "Across", value: $m.light.x, range: -0.5...0.5,
            show: { abs($0) < 0.02 ? "Center" : $0 < 0 ? "Left" : "Right" })
          Dial(name: "Opacity", value: $m.light.opacity, range: 0.1...1)
        } else {
          // The same room as the other modes need, or the panel would change its height under the pointer.
          ForEach(0..<2, id: \.self) { _ in
            Dial(name: "", value: .constant(1), range: 0...1).hidden().accessibilityHidden(true)
          }
        }
      } else {
        Dial(name: "Size", value: $m.look.size, range: 0.3...1.7)
        Dial(name: "Brightness", value: $m.light.brightness, range: 0.05...1.6)
        Dial(name: "Grain", value: $m.look.dust, range: 0...1)
        Dial(
          name: "Speed", value: $m.light.speed, range: 0...2,
          show: { String(format: "%.1f×", $0) })
      }
    }
  }
  private var lyrics: some View {
    VStack(alignment: .leading, spacing: 12) {
      Segments(items: ["Floating", "Full screen", "Wallpaper"], picked: output - 1, tall: 34, fill: true) { i in
        if i == 1 { shell.closePanel() }
        m.ask(i + 1)
      }
      choices
      if m.level != .basic { dials }
    }
  }
  private func row<V: View>(_ icon: String, _ name: String, @ViewBuilder _ end: () -> V) -> some View {
    HStack(spacing: 10) {
      Image(systemName: icon).font(.system(size: 12, weight: .medium)).foregroundStyle(Skin.mute)
        .frame(width: 18)
      Text(name).font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.paper)
      Spacer()
      end()
    }.frame(height: 24)
  }
  private func value(_ name: String, _ text: String, _ items: @escaping () -> [[Item]]) -> some View {
    Drop(name: name, value: text, items: items) {
      HStack(spacing: 7) {
        Text(text).fontWeight(.medium).foregroundStyle(Skin.paper)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
          .foregroundStyle(Skin.mute)
      }.font(Skin.ui(12.5)).frame(height: 24)
    }.fixedSize()
  }
  private func setLogin(_ on: Bool) {
    let app = SMAppService.mainApp
    loginNote = nil
    do { if on { try app.register() } else { try app.unregister() } } catch {
      loginNote = error.localizedDescription
    }
    if app.status == .requiresApproval {
      loginNote = "Allow Vega in System Settings › General › Login Items."
    }
    login = app.status == .enabled
  }
  private var preferences: some View {
    VStack(alignment: .leading, spacing: 10) {
      LevelPicker()
      Text(m.level.note).font(Skin.ui(11.5)).foregroundStyle(Skin.mute).padding(.bottom, 4)
      row("power", "Launch at login") {
        Toggle("Launch at login", isOn: Binding(get: { login }, set: setLogin))
      }
      if let loginNote {
        Text(loginNote).font(Skin.ui(11)).foregroundStyle(Skin.mute).fixedSize(
          horizontal: false, vertical: true)
      }
      row("text.quote", "Get lyrics automatically") {
        Toggle("Get lyrics automatically", isOn: $m.online)
      }
      row("bolt", "Power") {
        value("Power", m.powerMode == .auto ? "Auto · \(engine.auto.name)" : m.powerMode.name) {
          m.powerItems
        }
      }
      if m.level != .basic {
        Text(m.powerMode.note).font(Skin.ui(11.5)).foregroundStyle(Skin.mute).padding(.leading, 28)
      }
      row("keyboard", "On/off shortcut") {
        Text(EscapeKey.label).font(.system(size: 12, weight: .semibold)).foregroundStyle(Skin.paper)
          .padding(.horizontal, 9).frame(height: 22).background(
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.09)))
      }
      row("sparkle", version.isEmpty ? "Vega" : "Vega \(version)") {
        HStack(spacing: 14) {
          if News.current != nil { Button("What's new") { shell.openNews() } }
          Button("Check for updates") { Updates.shared.check() }
        }.buttonStyle(.plain).font(Skin.ui(12.5, .medium)).foregroundStyle(Skin.coral)
      }
      if m.level != .basic {
        row("clock", "Update checks") {
          value("Update checks", updateModes[updates]) {
            [
              (0..<3).map { i in
                Item(name: updateModes[i], on: updates == i) {
                  updates = i
                  Updates.shared.mode = i
                }
              }
            ]
          }
        }
      }
    }.labelsHidden().toggleStyle(.switch).controlSize(.small)
  }
  private var footer: some View {
    HStack(spacing: 8) {
      Button(shell.studioOpen ? "Close window" : "Open Vega") {
        if shell.studioOpen { shell.closeStudio() } else { shell.openStudio() }
      }.buttonStyle(Pill())
      Spacer()
      Button("Quit  ⌘Q") { NSApp.terminate(nil) }.buttonStyle(Pill()).keyboardShortcut("q")
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      header
      RivalNote(small: true)
      stage
      Vibes(small: true)
      tabs
      // Both pages are laid out, so the panel is as tall as the taller one and never jumps.
      ZStack(alignment: .top) {
        lyrics.opacity(tab == 0 ? 1 : 0).disabled(tab != 0).accessibilityHidden(tab != 0)
        preferences.opacity(tab == 1 ? 1 : 0).disabled(tab != 1).accessibilityHidden(tab != 1)
      }
      rule()
      footer
    }.padding(16).frame(width: 356)
      .background(Skin.panel.ignoresSafeArea())
      .tint(Skin.coral).environment(\.colorScheme, .dark)
      .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
        _ in login = SMAppService.mainApp.status == .enabled
      }
  }
}
