import AppKit
import SwiftUI

#if !RELEASE
extension Model {
  // --algeria    spelling, language and tap-along timing for raï and Algerian rap
  func checkAlgeria(_ out: URL) throws {
    let same = [
      ("Einehom Mesawsa", "3inehom Mesawsa", "Cheb Bello"), ("لي يعرف ضري", "Li Yâref Dorri", "Cheb Djalil"),
      ("El 3achk mamnou3", "Al 3ichq Al Mamnou3", "Cheb Akil"), ("Taila", "til taila", "Raïna Raï"),
      ("WESH BB", "Didine Canon 16 x @ArtisanMc  - Wesh BB", "Didine Canon 16"), ("Zahri Ouine", "zahri ouine", "Raïna Raï"),
      ("Ana Aacheki Liya Wahedi", "Ana 3achki Liya Wahdi", "Cheba Warda"), ("Kan 3labali", "Kan Ala Bali", "Houari Dauphin"),
    ]
    for (a, b, who) in same { precondition(sameSong(a, b, who) && sameSong(b, a, who), "\(a) should be \(b)") }
    let apart = [
      ("Dictator 2", "Dictator", "Trap King"), ("Nti Sbabi", "Nti Sbabi - Live", "Kader Japonais"), ("Lila", "Leila Ya Leila", "Babylone"),
      ("Zina", "Zahri Ouine", "Raïna Raï"), ("Tesla", "Timberland", "Didine Canon 16"), ("Mamnou3", "Manich Kima Bakri", "Cheb Bello"),
      ("Voyou", "Normal", "Didine Canon 16"), ("Nti Rouhi Wana Rabi Ijibli", "Nti Sbabi", "Kader Japonais"), ("Love", "Leave", "Someone"),
    ]
    for (a, b, who) in apart { precondition(!sameSong(a, b, who) && !sameSong(b, a, who), "\(a) is not \(b)") }
    precondition(!singers("Cheb Khaled").isDisjoint(with: singers("الشاب خالد")) && !singers("Khaled").isDisjoint(with: singers("Cheb Khaled - Topic")))
    precondition(!singers("Cheb Mami & Zaho").isDisjoint(with: singers("Mami")) && singers("Cheb Hasni").isDisjoint(with: singers("Cheb Nasro")))
    precondition(titled("Cheb Akil") && titled("الشاب خالد") && !titled("Khaled") && !titled("Hans Zimmer - Topic"))
    precondition(singers("Cheb").isEmpty && singers("").isEmpty)
    precondition(arabizi("Rani nemchi fi zen9et el lil ya khouya wach rak dayer 3la balek"))
    precondition(!arabizi("I'm 21 and it's the 2nd time I called at 3am, 50s music, 4x4 on the road, MP3 playing"))
    precondition(!arabizi("On marche doucement la nuit et la ville dort encore sous la pluie"))
    precondition(!arabizi("Şəhər yatır ürəyim isə hələ oxuyur mən sənə baxıram"))

    var t = Tapping("[Chorus]\nRani nemchi\n\n(x2)\nنمشي في الليل\nSma3ni\n♪")
    precondition(t.rows.count == 3 && t.next == 0 && !t.done)
    for s in [10.16, 14.16, 20.16] { t.tap(s) }
    t.tap(26)  // one too many changes nothing
    precondition(t.done && t.times.count == 3)
    let blob = Tapping((0..<100).map { "kelma\($0)" }.joined(separator: " "))
    precondition(blob.rows.count == 13 && blob.rows.joined(separator: " ").split(separator: " ").count == 100)
    precondition(Tapping("").rows.isEmpty && !Tapping("").done)
    let back = parse(t.file)
    precondition(back.count == 3 && abs(back[1].t - 14) < 0.011 && back[1].words.count == 3)
    t.tap(12.16)  // went back in the song: the later lines are asked for again
    precondition(t.next == 2 && abs(t.times[1] - 12) < 0.001)
    t.back()
    precondition(t.next == 1)

    // What copying a transcript gives, in the shapes seen on YouTube.
    let glued = "Transcript\n0:088 secondsنمشي في الليل\n0:1919 seconds[موسيقى]\n1:011 minute, 1 secondsma3ni ya 9albi\n1:071 minute, 7 seconds\(Array(repeating: "kelma", count: 20).joined(separator: " "))\n1:211 minute, 21 secondsمازال"
    let l = Lineup(glued)!
    precondition(l.rows.count == 6 && l.rows[0] == "نمشي في الليل" && l.rows[1] == "sma3ni ya 9albi" && l.rows[5] == "مازال", "\(l.rows)")
    precondition(l.starts[0] == 8 && l.starts[1] == 61 && l.starts[2] == 67 && l.starts[3] > 71 && l.starts[4] < 81 && l.starts[5] == 81)
    let apartRows = Lineup("0:05\n5 seconds\nRani hna\n0:12\n12 seconds\nWin rak\n٠:٢٠\nوين راك")!
    precondition(apartRows.rows == ["Rani hna", "Win rak", "وين راك"] && apartRows.starts == [5, 12, 20])
    precondition(Lineup("[00:05.00]Rani hna\n[00:09.50]Win rak\n[00:12.00]Ya galbi")!.starts == [5, 9.5, 12])
    precondition(Lineup("Rani nemchi\nSma3ni\n3:00 du matin\nYa galbi") == nil && Lineup("") == nil)
    var moved = apartRows
    moved.here(7.16)  // nearest to the first line, sung at 7
    precondition(abs(moved.shift - 2) < 0.001 && moved.now(6.9) == -1 && moved.now(7.1) == 0 && moved.now(99) == 2)
    moved.here(15.16)
    precondition(abs(moved.shift - 3) < 0.001 && abs(parse(moved.file)[0].t - 8) < 0.011)
    moved.shift = -8  // lines that fall before the song are left out
    precondition(parse(moved.file).count == 2)

    let song = Track(name: "Zen9et El Lil", artist: "Cheb Test", album: "", source: "Test", time: 0, playing: true)
    track = song
    var half = Tapping("Rani nemchi fi zen9et el lil\nSma3ni ya 9albi\nنمشي في شوارع الليل يا قلبي\nEl b7ar hadi")
    half.tap(8)
    half.tap(12)
    let words = half.rows.joined(separator: "\n")
    for (name, view) in [("Words", Tapper(song: song, text: words)), ("Tap", Tapper(song: song, text: words, taps: half)), ("Line", Tapper(song: song, text: glued, lineup: moved))] {
      let host = NSHostingView(rootView: view)
      host.frame.size = host.fittingSize
      host.layoutSubtreeIfNeeded()
      let r = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: r)
      try r.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
      precondition(r.pixelsWide > 500)
    }
    // The button that leads there has to fit beside a long title, also in a small window.
    light.level = Level.pro.rawValue
    track = Track(name: "El 3achk mamnou3 w galbi mazal sahran", artist: "Cheb Test", album: "", source: "Spotify", time: 0, playing: true)
    lines = []
    untimed = words
    status = "Words found, not timed yet"
    for w in [1000.0, 1280] {
      let host = NSHostingView(rootView: Studio().environment(\.colorScheme, .dark))
      host.appearance = NSAppearance(named: .darkAqua)
      host.frame = NSRect(x: 0, y: 0, width: w, height: 810)
      host.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.3))
      let r = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: r)
      try r.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("Studio\(Int(w)).png"))
    }
    print("PASS algeria")
  }
}
#endif
