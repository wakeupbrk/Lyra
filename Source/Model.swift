import AVFoundation
import SwiftUI

struct Key: Codable, Identifiable { var id = UUID(), time = 0.0, x = 0.0, y = 0.0, scale = 1.0 }
struct Look: Codable {
  var style = 0, font = directorsCut, size = 1.0, gain = 0.8, dust = 0.0, ease = 1,
    keys = [Key(), Key(time: 1, scale: 1.035)]
  var weight: Double?
  var fluid: Bool?  // sizes follow the song; on unless turned off
  var finish: Int?  // what the letters are made of, see Finish.swift; nil what the direction asks for
  var direction: String?  // see Direction.swift; nil a new one for every song
  var velocity: String?, curve: [Double]?  // see Velocity.swift; nil whatever suits the song
  var vibe: Int?  // see Vibe.swift; nil whatever the song feels like
  // Untouched colors mean the album's own. A theme name wins over them.
  var colors = [[0.99, 0.96, 0.88], [0.98, 0.46, 0.27]]
  var theme: String?, match: Bool?, mood: Int?, flip: Bool?, card: [Double]?
  func pose(_ time: Double) -> Key {
    let sorted = keys.sorted { $0.time < $1.time }
    let a = sorted.last { $0.time <= time } ?? sorted.first ?? Key()
    let b = sorted.first { $0.time > time } ?? a
    var t = max(0, min(1, (time - a.time) / max(0.001, b.time - a.time)))
    if ease == 1 { t = t * t * (3 - 2 * t) } else if ease == 2 { t = 1 - pow(1 - t, 3) }
    return Key(
      x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, scale: a.scale + (b.scale - a.scale) * t)
  }
}
extension Look {
  // Nil when the file decodes but describes something the renderer cannot draw.
  static func read(_ u: URL) throws -> Look? {
    var l = try JSONDecoder().decode(Look.self, from: Data(contentsOf: u))
    // Colour extras from another version fall back quietly instead of losing the whole look.
    if l.velocity != nil, l.graph == nil { l.velocity = nil }
    if l.card?.count != 3 { l.card = nil }
    if let m = l.mood, !moods.indices.contains(m) { l.mood = nil }
    if let t = l.theme, t != colorMix, !themes.contains(where: { $0.name == t }) { l.theme = nil }
    if l.font == "Font mix" { l.font = wildMix }  // its name up to 2.4
    if retired.contains(l.style) { l.style = 0 }
    return styles.indices.contains(l.style) && l.colors.count == 2
      && l.colors.allSatisfy { $0.count == 3 } && !l.keys.isEmpty ? l : nil
  }
}
let demoLength = 16.0
let demo = parse(
  """
  [00:00.00]Turn the city down low
  [00:02.00]Let the streetlights hum
  [00:03.90]I can hear tomorrow
  [00:05.80]Knocking like a drum
  [00:07.80]Say it slow, say it loud
  [00:09.90]Every window is a stage
  [00:12.00]We were never background noise
  [00:14.00]Turn the page
  """)
var demoScore = Score(demo)  // set again when a vibe is chosen by hand
class Model: ObservableObject {
  let session = CACurrentMediaTime()
  static let shared = Model()
  var presenting = false
  @Published var light =
    (try? JSONDecoder().decode(
      Lighting.self, from: Data(contentsOf: root.appendingPathComponent("Studio.json"))))
    ?? Lighting()
  @Published var artworkLabel = "Default palette"
  @Published var coverImage: NSImage?
  let tint = Tint(), scenery = Scenery(), finishes = Finishes(), director = Director(), air = Air()
  var heardVibe: Vibe? { follows ? score.heard : nil }
  var stagedFor = ""
  var coverTask: Task<Void, Never>?
  var presentation: NSApplication.PresentationOptions?
  func persist() {
    if testing { return }
    try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try? JSONEncoder().encode(light).write(
      to: root.appendingPathComponent("Studio.json"), options: .atomic)
    try? JSONEncoder().encode(look).write(
      to: root.appendingPathComponent("Look.json"), options: .atomic)
  }
  @Published var look = (try? Look.read(root.appendingPathComponent("Look.json"))) ?? Look()
  @Published var track: Track?
  @Published var lines = [Line]() {
    didSet {
      score = Score(lines, follow: follows, vibe: wished, curve: look.graph, title: track?.name ?? "", artist: track?.artist ?? "")
      // A song with a long enough intro opens with its title. Cutting the card short because the
      // lyrics had just arrived looked like a fault.
      let first = score.words.first?.start ?? 0
      curtain = first > 2.4 ? min(8.6, first - 0.3) : 0
      if !score.words.isEmpty {
        quiet(nil)
        staged()
      }
    }
  }
  // Whether motion and light follow what kind of song it is.
  var follows: Bool {
    get { light.follow ?? true }
    set {
      light.follow = newValue ? nil : false
      persist()
      lines = Array(lines)
    }
  }
  var curtain = 0.0  // until when the title card is up
  @Published var hush: Hush?  // why this song has no words; nil while it has some, or nobody knows yet
  var hushAt = 0.0  // how long the song had been on when that was known
  @Published var deaf = false  // visualizers may listen but hear nothing
  let deck = Deck()
  var trial: (id: Int, until: Double)?  // just picked in the settings: shown in the Studio for a moment
  var score = Score([]), titleScore = Score([])
  @Published var chrome = false
  var youtube: Bool {
    get { light.youtube ?? true }
    set {
      light.youtube = newValue ? nil : false
      persist()
    }
  }
  // Remembered between launches. Covers Spotify, Apple Music and music on YouTube.
  var online: Bool {
    get { light.online ?? true }
    set {
      light.online = newValue
      persist()
      load()
    }
  }
  var lookup: Task<Void, Never>?, remembered = [String: ([Line], String)]()
  @Published var untimed: String?  // the words of this song, found without times
  @Published var status = "Listening for Spotify, Music and YouTube"
  @Published var preview = false
  @Published var screen = 0
  @Published var mode = 0
  var insisted = false  // full screen was asked for by hand, so it doesn't wait for music
  @Published var selected = 0
  @Published var bpm = 0.0
  var head = Playhead(), player: AVAudioPlayer?, analysis = [Pulse](), timer: Timer?,
    window: NSWindow?
  var origin = CACurrentMediaTime()
  @Published var onstage = 0  // see Showreel.swift
  var showreel = !CommandLine.arguments.contains("--check")
  var reviewClock: Double?, reviewTime: Double?
  var time: Double {
    if let reviewTime { return reviewTime }
    if preview || track == nil {
      return (CACurrentMediaTime() - origin).truncatingRemainder(dividingBy: demoLength)
    }
    return max(0, (player?.currentTime ?? head.time(CACurrentMediaTime())) - wait)
  }
  var active: Bool { preview || track == nil || track?.playing == true }
  let ear = Listener()
  var rehearsing = false  // a check listens without a window, see ReviewSync.swift
  @Published var syncAsking = false  // the Vega Sync panel is up
  var earFor: String?, earStart = 0.0, earAgain = 0.0, quiet = false
  var glide: (from: Double, at: Double)?  // a correction on its way in
  var probe: Process?, lastReply = 0.0, probeFor = [String](), generation = 0
  #if RELEASE
    let testing = false
  #else
    var testing = false
  #endif
  func start() {
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.dismiss()
      self?.studio?.isPaused = true
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.reconcile() }
    Curtain.start()
    let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.poll() }
    t.tolerance = 0.03
    timer = t
    RunLoop.main.add(t, forMode: .common)
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      self.screen = min(self.screen, max(0, NSScreen.screens.count - 1))
      // The menu bar or Dock hiding also lands here. Only a real change of display matters.
      if let w = self.window, NSScreen.screens.indices.contains(self.screen),
        w.frame == NSScreen.screens[self.screen].frame
      {
        return
      }
      self.show(self.mode)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
    ) { [weak self] _ in if let self { self.show(self.mode) } }
  }
  func receive(_ answer: Track?) {
    let now = CACurrentMediaTime()
    // A song that was paused before Vega had ever heard it, last night's say, doesn't take the stage. The showreel
    // goes on until somebody presses play.
    let heard = showreel && track == nil && answer?.playing == false ? nil : answer
    // The position belongs to the moment it was read, not to when it got here.
    head.hear(heard, heard?.at.map { clamp($0, now - 2, now) } ?? now)
    var next = head.song
    // The cover can come with an answer whose timing was not believed.
    if let heard, heard.id == next?.id { next?.cover = heard.cover }
    let changed =
      next?.id != track?.id || next?.source != track?.source || next?.album != track?.album
      || next?.source == "YouTube" && next?.uri != track?.uri
    if !changed && next?.cover == nil { next?.cover = track?.cover }
    let fresh = !changed && next?.cover != track?.cover
    if changed || fresh || next?.playing != track?.playing || next?.rate != track?.rate { track = next }
    if fresh { artwork() }
    if changed {
      Stage.type.turn()
      titleScore = Self.title(next)
      titleScore.retime(look.graph)
      preview = false
      origin = now
      artwork()
      load()
    }
    reconcile()
  }
  // Songs without lyrics get a title card built from the track's own metadata.
  // A title as it would stand on a poster: "Song (feat. X) - 2011 Remaster" is "Song". What makes it
  // another recording (a remix, live) stays.
  static func billed(_ s: String) -> String {
    let t = s.replacing(/\s*[\(\[](?![^\)\]]*(taylor|acoustic|live|remix|sped|slowed))[^\)\]]*(feat|ft\.|with |from |remaster|version|edit|explicit|deluxe|prod)[^\)\]]*[\)\]]/.ignoresCase(), with: "")
      .replacing(/\s-\s(?!.*(taylor|acoustic|live|remix|sped|slowed)).*(remaster|version|edit|mono|stereo).*$/.ignoresCase(), with: "")
      .replacing(/\s(feat\.|ft\.)\s.*$/.ignoresCase(), with: "").trimmingCharacters(in: .whitespaces)
    return t.isEmpty ? s : t
  }
  static func title(_ track: Track?) -> Score {
    guard let track else { return Score([]) }
    func words(_ s: String) -> [String] { s.split(separator: " ").prefix(10).map(String.init) }
    func line(_ t: Double, _ w: [String], _ end: Double) -> Line {
      var l = Line(t: t, words: w, times: w.indices.map { t + Double($0) * 0.22 })
      l.end = end
      return l
    }
    let artist = track.source == "File" ? [] : words(track.artist)
    let name = words(billed(track.name))
    return Score(
      // The cover has a moment to itself before the artist. With nobody to name, the title stays up.
      artist.isEmpty ? [line(0.2, name, 8.6)] : [line(0.2, name, 3.1), line(5, artist, 8.6)])
  }
  weak var studio: Stage?
  var pace = 0.0
  private var unseen: Double?
  // Nothing on: poll() looks round once a second. Whoever opens something says so.
  func hurry() { timer?.fireDate = Date() }
  // Seconds between questions to the player. Behind a locked screen or a full-screen app nobody misses half a second.
  private func asking(_ now: Double) -> Double {
    let seen = Shell.shared.watching || !Curtain.closed && window?.occlusionState.contains(.visible) == true
    unseen = seen ? nil : unseen ?? now
    return unseen.map { now - $0 > 15 } ?? false ? 2 : budget.ask
  }
  func poll() {
    Curtain.look(CACurrentMediaTime())
    Rest.look(CACurrentMediaTime())
    Covered.shared.look(CACurrentMediaTime(), self)
    if player == nil, !testing, mode == 0, !Shell.shared.watching { timer?.fireDate = Date(timeIntervalSinceNow: 1) }
    reel()
    if !Curtain.closed, let stage = studio, let win = stage.window, win.isVisible,
      win.occlusionState.contains(.visible), !win.isMiniaturized,
      stage.isPaused || CACurrentMediaTime() - stage.last > 1.2
    {
      stage.isPaused = true
      stage.visibility()
      stage.draw()
    }
    let now = CACurrentMediaTime()
    if let p = player {
      if track?.playing != p.isPlaying { track?.playing = p.isPlaying }
    } else if !testing && mode == 0 && !Shell.shared.watching {
      // Nothing on screen: stop asking the players until something is.
      if probe?.isRunning == true { probe?.terminate() }
      probe = nil
      lastReply = now
    } else if !testing {
      let ask = asking(now), late = max(3, ask * 2.5)
      if probe?.isRunning != true || probeFor != [chrome ? "yes" : "no", youtube ? "tube" : "none"] || pace != ask || now - lastReply > late {
        if now - lastReply > late && track != nil { receive(nil) }
        if probe?.isRunning == true { probe?.terminate() }
        probe = nil
        probeFor = [chrome ? "yes" : "no", youtube ? "tube" : "none"]
        pace = ask
        lastReply = now
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = Bundle.main.executableURL
        proc.arguments = ["--probe"] + probeFor + [String(pace)]
        proc.standardOutput = pipe
        probe = proc
        do { try proc.run() } catch {
          status = error.localizedDescription
          return
        }
        DispatchQueue.global(qos: .utility).async {
          var pending = Data()
          // This runs for as long as the app does. Without a pool of its own every answer ever read stays in memory.
          func answer() -> Bool {
            let bytes = pipe.fileHandleForReading.availableData
            if bytes.isEmpty { return false }
            pending.append(bytes)
            while let e = pending.firstIndex(of: 10) {
              let value = try? JSONDecoder().decode(Track.self, from: pending.prefix(upTo: e))
              pending.removeSubrange(...e)
              DispatchQueue.main.async { [weak self] in
                guard let self, self.probe === proc, self.player == nil else { return }
                self.lastReply = CACurrentMediaTime()
                self.receive(value)
              }
            }
            return true
          }
          while proc.isRunning, autoreleasepool(invoking: answer) {}
        }
      }
    }
    overhear()
    Hearing.shared.tend(self, now)
    if deaf != Hearing.shared.deaf { deaf = Hearing.shared.deaf }
    reconcile()
  }
  func reconcile() {
    // A video that is not a song only counts once it has words.
    let song = track?.playing == true && (track?.music != false || !lines.isEmpty)
    let wants = mode != 0 && (mode == 3 || insisted || preview || song)
    if !wants {
      if window != nil { dismiss() }
      return
    }
    guard let w = window, let stage = w.contentView as? Stage else {
      show(mode)
      return
    }
    if !w.isVisible {
      w.orderFrontRegardless()
      stage.visibility()
    }
    if !Curtain.closed && w.occlusionState.contains(.visible) && CACurrentMediaTime() - stage.last > 1.5 { show(mode) }
  }
  var file: URL { file(track) }
  func file(_ t: Track?) -> URL {
    lib.appendingPathComponent((t?.id ?? "").replacingOccurrences(of: "/", with: "_") + ".lrc")
  }
  // asked: the user pressed the button, which also allows file names and browser tabs.
  func load(asked: Bool = false) {
    generation += 1
    let token = generation
    lookup?.cancel()
    lines = []
    untimed = nil
    quiet(nil)
    guard let tr = track else {
      status = "Listening for Spotify, Music and YouTube"
      return
    }
    if let s = try? String(contentsOf: file, encoding: .utf8), !parse(s).isEmpty {
      lines = parse(s)
      status = "Your own lyrics"
      return
    }
    let key = tr.id + "|" + tr.album + "|" + (tr.source == "YouTube" ? tr.uri ?? "" : "")
    if let (known, note) = remembered[key] {
      lines = known
      status = note
      return
    }
    status = "No lyrics yet"
    // Unless they are looked up now, there won't be any.
    quiet(online || asked ? .missing : .off)
    // Adverts and podcasts arrive without an artist.
    guard asked || (online && tr.known), !tr.name.isEmpty,
      !tr.artist.isEmpty
    else { return }
    status = "Finding lyrics…"
    quiet(nil)
    lookup = Task { @MainActor in
      for attempt in 0..<3 {
        let found = await tr.lyrics()
        guard !Task.isCancelled, generation == token, track?.id == tr.id else { return }
        switch found {
        case .lyrics(let rows, let source):
          let worded = rows.contains { $0.times.count == $0.words.count && $0.words.count > 1 }
          let note = (worded ? "Word-by-word lyrics from " : "Lyrics from ") + source
          remembered[key] = (rows, note)
          lines = rows
          status = note
          return
        case .words(let text):
          untimed = text
          status = "Words found, not timed yet"
          quiet(.untimed)
          return
        case .instrumental:
          status = "Instrumental"
          quiet(.instrumental)
          return
        case .none:
          status = "No lyrics for this song yet"
          quiet(.missing)
          return
        case .offline:
          status = "Can't reach the lyrics service"
          quiet(.offline)
          try? await Task.sleep(for: .seconds(4 * (attempt + 1)))
          if Task.isCancelled { return }
        }
      }
    }
  }
  func playFile(_ u: URL, muted: Bool = false) throws {
    let p = try AVAudioPlayer(contentsOf: u)
    if muted { p.volume = 0 }
    guard p.play() else {
      status = "Could not play file"
      return
    }
    player?.stop()
    if probe?.isRunning == true { probe?.terminate() }
    probe = nil
    player = p
    analysis = []
    bpm = 0
    preview = false
    track = Track(
      name: u.deletingPathExtension().lastPathComponent, artist: "Local", album: "", source: "File",
      time: 0, playing: true)
    titleScore = Self.title(track)
    origin = CACurrentMediaTime()
    artwork(u)
    load()
    DispatchQueue.global(qos: .utility).async {
      let (values, tempo) = analyze(u)
      DispatchQueue.main.async {
        if self.player === p {
          self.analysis = values
          self.bpm = tempo
        }
      }
    }
    reconcile()
  }
  func open(_ kind: Int) {
    let panel = NSOpenPanel()
    guard panel.runModal() == .OK, let u = panel.url else { return }
    do {
      switch kind {
      case 0:
        try playFile(u)
      case 1:
        let s = try String(contentsOf: u, encoding: .utf8)
        guard track != nil, !parse(s).isEmpty else {
          status = "Select a track and a timed LRC"
          return
        }
        try s.write(to: file, atomically: true, encoding: .utf8)
        load()
        preview = false
      case 2:
        guard let l = try Look.read(u) else {
          status = "Invalid preset"
          return
        }
        selected = 0
        look = l
      default:
        guard let im = NSImage(contentsOf: u) else {
          status = "Choose album artwork"
          return
        }
        coverTask?.cancel()
        sample(im, "Custom cover")
      }
    } catch { status = error.localizedDescription }
  }
  func save() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Vega look.json"
    if panel.runModal() == .OK, let url = panel.url {
      do { try JSONEncoder().encode(look).write(to: url) } catch {
        status = error.localizedDescription
      }
    }
  }
}
