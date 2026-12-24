import AppKit
import QuartzCore

// Songs playing on YouTube in a browser. macOS knows what every browser is playing and where it is in
// it (the Now Playing panel), but not from which site. So the browser is asked for its YouTube tabs,
// and only for those, and YouTube's page for the video says whether it is music.
struct Sound: Decodable {
  var app = "", pid: Int32?, title = "", artist = "", album = "", length = 0.0, elapsed = 0.0, stamp = 0.0, rate = 0.0
  var tabs: [[String]]?  // address and name; nil when the browser would not say
}
struct Clip: Equatable {
  var id: String?, music = false, short = false
  // Only an address on YouTube that can be playing something.
  init?(_ address: String) {
    guard let u = URLComponents(string: address), let host = u.host, host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
    music = host == "music.youtube.com"
    let path = u.path.split(separator: "/")
    if path.first == "watch" { id = u.queryItems?.first { $0.name == "v" }?.value }
    if ["shorts", "live"].contains(path.first), path.count > 1 { (id, short) = (String(path[1]), path[0] == "shorts") }
    if let v = id, v.isEmpty || !v.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) }) { id = nil }
  }
  // The tab a sound comes from. While an advert plays the names don't match, so what was playing
  // before it counts, and then a tab that is the only one with a video.
  static func find(_ title: String, _ tabs: [[String]], last: Clip?) -> Clip? {
    let all = tabs.compactMap { t in t.count == 2 ? Clip(t[0]).map { ($0, t[1]) } : nil }
    let named = all.filter { !title.isEmpty && $0.1.contains(title) }.map(\.0)
    if let c = named.first(where: { $0 == last }) ?? named.first(where: { $0.id != nil }) { return c }
    if let last, all.contains(where: { $0.0 == last }) { return last }
    let playable = all.map(\.0).filter { $0.id != nil }
    if playable.count == 1 { return playable[0] }
    return playable.isEmpty ? all.map(\.0).first { $0.music } ?? named.first : nil
  }
}
// What YouTube's page says about a video.
struct Video {
  var title: String, channel: String, length: Double, music: Bool
  init?(page: String) {
    func text(_ key: String, after start: String.Index) -> String? {
      guard let r = page.range(of: "\"\(key)\":\"", range: start..<page.endIndex) else { return nil }
      var i = r.upperBound
      while i < page.endIndex, page[i] != "\"" {
        if page[i] == "\\" { i = page.index(after: i) }
        if i < page.endIndex { i = page.index(after: i) }
      }
      let raw = "[\"" + page[r.upperBound..<i] + "\"]"
      return (try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String])?.first
    }
    guard let d = page.range(of: "\"videoDetails\":{")?.upperBound, let title = text("title", after: d),
      let length = text("lengthSeconds", after: d).flatMap(Double.init)
    else { return nil }
    (self.title, self.length) = (title, length)
    channel = text("ownerChannelName", after: page.startIndex) ?? text("author", after: d) ?? ""
    music = text("category", after: page.startIndex) == "Music"
  }
}
final class YouTube {
  static let shared = YouTube()
  static let safari = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
  static let chromium = [
    "com.google.Chrome", "com.google.Chrome.beta", "com.brave.Browser", "com.microsoft.edgemac",
    "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "org.chromium.Chromium",
  ]
  private let lock = NSLock()
  private var helper: Process?, tried = -99.0, sound: Sound?
  private var pages = [String: Video?](), asked = [String: Double]()  // nil: could not be read
  private var last: Clip?, lastSound = "", resume = [String: Double]()

  // macOS answers questions about Now Playing only to its own programs, so one of those does the
  // asking: osascript, for as long as this process lives. It writes a line when something changed.
  private static let script = #"""
    ObjC.import('AppKit'); ObjC.import('unistd');
    $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
    const R = $.NSClassFromString('MRNowPlayingRequest'), out = $.NSFileHandle.fileHandleWithStandardOutput;
    const safari = SAFARI, chromium = CHROMIUM, parent = $.getppid(), scripts = {};
    function tabs(app) {
      if (!scripts[app]) {
        const some = '(tabs of w whose URL contains "youtube.com/")', name = safari.includes(app) ? 'name' : 'title';
        scripts[app] = $.NSAppleScript.alloc.initWithSource(`tell application id "${app}"
          set o to ""
          repeat with w in windows
            try
              set u to URL of ${some}
              set n to ${name} of ${some}
              repeat with i from 1 to count of u
                set o to o & item i of u & (character id 31) & item i of n & (character id 30)
              end repeat
            end try
          end repeat
          return o
        end tell`);
      }
      const r = scripts[app].executeAndReturnError(null);
      const s = r && !r.isNil() ? ObjC.unwrap(r.stringValue) : undefined;
      return s === undefined ? null : s.split('\x1e').filter(x => x).map(x => x.split('\x1f'));
    }
    let said = '', heard = '', seen = null, next = 0;
    while ($.getppid() === parent) {
      let now = null;
      try {
        const c = R.localNowPlayingPlayerPath.client;
        const app = ObjC.unwrap(c.parentApplicationBundleIdentifier) || ObjC.unwrap(c.bundleIdentifier);
        if ((safari.includes(app) || chromium.includes(app)) && $.NSRunningApplication.runningApplicationsWithBundleIdentifier(app).count > 0) {
          const d = R.localNowPlayingItem.nowPlayingInfo, g = k => ObjC.unwrap(d.objectForKey('kMRMediaRemoteNowPlayingInfo' + k));
          const at = d.objectForKey('kMRMediaRemoteNowPlayingInfoTimestamp');
          now = {app, pid: Number(c.processIdentifier), title: g('Title') || '', artist: g('Artist') || '', album: g('Album') || '', length: g('Duration') || 0,
            elapsed: g('ElapsedTime') || 0, stamp: at.isNil() ? 0 : at.timeIntervalSince1970, rate: R.localIsPlaying ? g('PlaybackRate') || 0 : 0};
        }
      } catch (e) {}
      if (now) {
        const what = [now.app, now.title, now.length].join('\n'), t = Date.now();
        // Looked up again when something else starts, and now and then in case the tab was closed.
        if (what !== heard) { heard = what; next = 0; again = 3; }
        if (t >= next) { seen = tabs(now.app); next = t + (seen === null ? 15000 : again-- > 0 ? 1000 : 5000); }
        now.tabs = seen;
      }
      const line = JSON.stringify(now);
      if (line !== said) { said = line; out.writeData($(line + '\n').dataUsingEncoding(4)); }
      $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(PACE));
    }
    """#
  private func listen(_ pace: Double) {
    let now = CACurrentMediaTime()
    let open = (Self.safari + Self.chromium).contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    guard open, helper?.isRunning != true, now - tried > 5 else { return }
    tried = now
    func list(_ v: [String]) -> String { "[" + v.map { "'\($0)'" }.joined(separator: ",") + "]" }
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = [
      "-l", "JavaScript", "-e",
      "let again = 0;\n" + Self.script.replacingOccurrences(of: "SAFARI", with: list(Self.safari))
        .replacingOccurrences(of: "CHROMIUM", with: list(Self.chromium)).replacingOccurrences(of: "PACE", with: String(min(pace, 0.4))),
    ]
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    var pending = Data()
    pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
      let bytes = h.availableData
      if bytes.isEmpty {
        h.readabilityHandler = nil
        self?.lock.withLock { self?.sound = nil }
        return
      }
      pending.append(bytes)
      while let e = pending.firstIndex(of: 10) {
        let s = try? JSONDecoder().decode(Sound.self, from: pending.prefix(upTo: e))
        pending.removeSubrange(...e)
        self?.lock.withLock { self?.sound = s }
      }
    }
    do { try p.run() } catch { return }
    helper = p
  }
  // The page is the one that is already open in the browser, so YouTube learns nothing new.
  private func video(_ id: String) -> (known: Bool, Video?) {
    let now = CACurrentMediaTime()
    let (page, since) = lock.withLock { (pages[id], asked[id]) }
    if let page, page != nil || now - (since ?? 0) < 60 { return (true, page) }
    if since == nil || page != nil {
      lock.withLock {
        asked[id] = now
        pages[id] = nil
      }
      var r = URLRequest(url: URL(string: "https://www.youtube.com/watch?v=" + id)!, timeoutInterval: 8)
      r.setValue("Lyra/\(version) (macOS)", forHTTPHeaderField: "User-Agent")
      r.httpShouldHandleCookies = false
      URLSession.shared.dataTask(with: r) { data, _, _ in
        let v = data.flatMap { Video(page: String(decoding: $0, as: UTF8.self)) }
        self.lock.withLock { self.pages[id] = .some(v) }
      }.resume()
      return (false, nil)
    }
    return (now - since! > 4, nil)
  }
  func track(_ pace: Double) -> Track? {
    listen(pace)
    guard let s = lock.withLock({ sound }), let tabs = s.tabs, !tabs.isEmpty else { return nil }
    let key = s.title + "\n" + String(s.length)
    let found = Clip.find(s.title, tabs, last: last)
    // The small player goes on while the tab shows another page of YouTube.
    guard let clip = key == lastSound && found?.id == nil ? last ?? found : found else { return nil }
    var page: Video?
    if let id = clip.id {
      let (known, v) = video(id)
      guard known else { return nil }
      page = v
    }
    (last, lastSound) = (clip, key)
    return Self.track(s, clip, page, now: Date().timeIntervalSince1970, resume: &resume)
  }
  // The browser says "playing" before there is sound: measured 0.28 s at the start of a video, 0.23
  // after a jump and 0.13 after a pause. Chrome is the other way round, 0.03 to 0.5 late.
  static func lag(_ app: String) -> Double { chromium.contains(app) ? 0 : 0.2 }
  static func track(_ s: Sound, _ clip: Clip, _ page: Video?, now: Double, resume: inout [String: Double]) -> Track {
    let title = page?.title ?? s.title
    let channel = page?.channel ?? s.artist
    let song = songNames(title, channel)[0]
    var tr = Track(name: song.title, artist: song.artist, album: s.album, source: "YouTube", time: 0, playing: false)
    if clip.music { (tr.name, tr.artist) = (s.title, s.artist) }
    tr.raw = [title, channel]
    tr.music = clip.music || !clip.short && (page?.music == true || soundsLikeSong(title, channel))
    if let page, page.length == 0 { tr.music = false }  // a live stream
    tr.length = s.length > 0 ? s.length : page?.length
    tr.at = CACurrentMediaTime()
    (tr.app, tr.pid) = (s.app, s.pid)
    if let id = clip.id {
      tr.uri = "youtube:" + id
      tr.cover = "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"
    }
    // An advert has its own length. The song waits where it was.
    if let page, page.length > 0, s.length > 0, abs(page.length - s.length) > 2.5 {
      tr.length = page.length
      tr.time = clip.id.flatMap { resume[$0] } ?? 0
      return tr
    }
    let here = s.elapsed + (s.rate > 0 ? max(0, now - s.stamp - lag(s.app)) * s.rate : 0)
    tr.rate = s.rate > 0 ? s.rate : 1
    // macOS keeps saying "playing" about a tab that has gone or a video that is over.
    tr.playing = s.rate > 0 && (s.length <= 0 || here < s.length + 0.5)
    tr.time = s.length > 0 ? min(here, s.length) : here
    if let id = clip.id { resume = [id: tr.time] }
    return tr
  }
}
