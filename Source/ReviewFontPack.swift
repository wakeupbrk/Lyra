import SwiftUI

extension Model {
  // Downloads into the check folder, never the real one. Damaged files, a dead address and a
  // cancelled download must all leave Lyra working and be possible to repeat.
  func checkFontPack(_ out: URL) throws {
    let pack = FontPack.shared
    let real = FontPack.base
    func wait(_ limit: Double) {
      let end = Date().addingTimeInterval(limit)
      while pack.loading, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
      precondition(!pack.loading, "still loading")
    }
    let good = out.appendingPathComponent("Pack")
    try? FileManager.default.removeItem(at: good)
    FontPack.home = good
    pack.load()
    precondition(!pack.ready && FontPack.faces.isEmpty)
    // A dead address.
    FontPack.base = "http://127.0.0.1:9/"
    pack.answer(true)
    wait(20)
    precondition(!pack.ready && pack.problem != nil)
    print("dead address:", pack.problem!)
    // Files of the right name with other contents.
    let fake = out.appendingPathComponent("Fake")
    for f in FontPack.fonts {
      let dir = fake.appendingPathComponent(f.id)
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      try Data(count: f.size).write(to: dir.appendingPathComponent(f.file))
    }
    FontPack.base = "file://" + fake.path + "/"
    pack.start()
    wait(20)
    precondition(!pack.ready && pack.problem?.contains("did not match") == true && FontPack.faces.isEmpty)
    print("damaged files:", pack.problem!)
    try FileManager.default.removeItem(at: fake)
    // The real thing, cancelled at first and then carried through.
    FontPack.base = option("--base") ?? real
    pack.start()
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    pack.stop()
    wait(10)
    precondition(!pack.asking && pack.problem == nil)
    print("cancelled with", FontPack.faces.count, "fonts kept")
    let from = Date()
    var seen = [Double]()
    pack.asking = true
    pack.start()
    while pack.loading, Date().timeIntervalSince(from) < 100 {
      RunLoop.main.run(until: Date().addingTimeInterval(0.2))
      seen.append(pack.progress)
    }
    precondition(pack.ready && !pack.asking && pack.problem == nil, pack.problem ?? "not ready")
    precondition(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 })
    print(String(format: "downloaded in %.1f s, %d progress steps", Date().timeIntervalSince(from), Set(seen).count))
    pack.remove()
    precondition(!pack.ready && FontPack.faces.isEmpty)
    let left = try FileManager.default.contentsOfDirectory(atPath: good.path)
    precondition(left.isEmpty)
    print("PASS font pack")
  }
}
