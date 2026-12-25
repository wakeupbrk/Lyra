import AVFoundation
import CoreAudio

extension Model {
  // --sync song.wav --video id --title "Artist - Name" --length 180
  // Plays a recording that starts where the video does, muted at the speakers, and reports positions
  // that are wrong the way a browser's are: by another amount after the start, a pause and each jump.
  // Vega Sync has to put the words back on the sound every time. Settings are not touched.
  func checkSync() throws {
    guard let file = option("--sync"), let id = option("--video"), let title = option("--title"),
      let length = Double(option("--length") ?? ""), #available(macOS 14.4, *) else { return print("what to play?") }
    (light, look, rehearsing) = (Lighting(), Look(), true)
    light.listen = true
    let sound = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: file))
    let label = (try? String(contentsOfFile: file + ".start", encoding: .utf8)).flatMap(Double.init) ?? 0
    sound.volume = 0
    sound.play()
    RunLoop.main.run(until: Date().addingTimeInterval(1))
    let me = ProcessInfo.processInfo.processIdentifier
    let d = CATapDescription(monoMixdownOfProcesses: Tap.sources(me, "studio.lyra.dev"))
    (d.isPrivate, d.muteBehavior) = (true, .muted)
    var mute = AudioObjectID(0)
    guard AudioHardwareCreateProcessTap(d, &mute) == noErr else { return print("could not mute, so nothing is played") }
    defer { AudioHardwareDestroyProcessTap(mute) }
    sound.currentTime = 0
    sound.volume = 1
    let song = title.components(separatedBy: " - ")
    var error = -0.5, state = Listener.State.off, last: Double?
    func run(_ seconds: Double, _ name: String) {
      let end = CACurrentMediaTime() + seconds
      while CACurrentMediaTime() < end {
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        var t = Track(name: song[1], artist: song[0], album: "", source: "YouTube", time: max(0, sound.currentTime + label + error), playing: sound.isPlaying)
        (t.at, t.length, t.uri, t.music) = (CACurrentMediaTime(), length, "youtube:" + id, true)
        (t.raw, t.app, t.pid) = ([title, song[0]], "studio.lyra.dev", me)
        receive(t)
        overhear()
        if ear.state != state || learned != last {
          (state, last) = (ear.state, learned)
          print(String(format: "%5.1f %@: browser wrong by %+.2f, words moved by %+.2f, so off the video by %+.2f", sound.currentTime, name, error, nudge, nudge - error), state)
        }
      }
      print(String(format: "== %@: words off the video by %+.2f", name, nudge - error), "lines", lines.count, earNote)
    }
    run(30, "start")
    sound.pause()
    run(2, "paused")
    error = -0.04
    sound.play()
    run(26, "after the pause")
    (sound.currentTime, error) = (4, -0.4)
    run(26, "after a jump back")
    (sound.currentTime, error) = (42, 0.1)
    run(26, "after a jump forward")
    ear.stop()
  }
}
