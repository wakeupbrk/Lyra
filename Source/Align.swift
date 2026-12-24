import Foundation

// A word somebody sang: when, and which. From speech recognition or from the lyrics.
struct Sung: Equatable {
  var t: Double, word: String
  var vague = false
  init?(_ t: Double, _ text: String) {
    let w = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    guard !w.isEmpty else { return nil }
    (self.t, word) = (t, w)
  }
  // Recognition starts a word where the last one ended, so after a pause it starts far too early.
  // Its end is right. Measured on words at known times: the others start 0.05 s late, very steadily.
  init?(_ from: Double, to: Double, _ text: String) {
    self.init(max(from, to - 0.5) - 0.05, text)
    vague = to - from > 0.6
  }
}
// How much later the lyrics must come to fit what was heard, or nil when that is not certain.
// Choruses repeat and recognition mishears singing, so one place has to win clearly over every other
// one, with enough different words, and the earlier and later half of them have to agree on it.
struct Fit { var move: Double, words: Int, lead: Double, share: Double, timed: Int, span: Double }
let reach = 30.0
func fit(_ heard: [Sung], _ lyrics: [Sung]) -> Fit? {
  guard heard.count > 5, !lyrics.isEmpty else { return nil }
  var places = [String: [Int]]()
  for (i, l) in lyrics.enumerated() { places[l.word, default: []].append(i) }
  struct Pair { var i: Int, d: Double, weight: Double }
  var pairs = [Pair]()
  for (i, h) in heard.enumerated() {
    guard let at = places[h.word] else { continue }
    // A word that is all over the song says little about where we are, one next to its neighbours a lot.
    let rare = (h.word.count > 2 ? 1 : 0.5) / Double(at.count).squareRoot()
    for j in at where abs(h.t - lyrics[j].t) < reach {
      var run = 1.0
      for s in [-2, -1, 1, 2] where heard.indices.contains(i + s) && lyrics.indices.contains(j + s) {
        if heard[i + s].word == lyrics[j + s].word { run += abs(s) == 1 ? 1 : 0.5 }
      }
      pairs.append(Pair(i: i, d: h.t - lyrics[j].t, weight: rare * run))
    }
  }
  let near = 0.6, step = 0.1, n = Int(2 * reach / step) + 1
  var total = [Double](repeating: 0, count: n), best = total
  var k = 0
  while k < pairs.count {
    let i = pairs[k].i
    for q in best.indices { best[q] = 0 }
    while k < pairs.count, pairs[k].i == i {
      let p = pairs[k]
      for q in max(0, Int((p.d - near + reach) / step))...min(n - 1, Int((p.d + near + reach) / step) + 1) {
        best[q] = max(best[q], p.weight * max(0, 1 - abs(Double(q) * step - reach - p.d) / near))
      }
      k += 1
    }
    for q in total.indices { total[q] += best[q] }
  }
  guard let top = total.indices.max(by: { total[$0] < total[$1] }), total[top] > 0 else { return nil }
  let place = Double(top) * step - reach
  let other = total.indices.filter { abs(Double($0) * step - reach - place) > 1.2 }.map { total[$0] }.max() ?? 0
  var chosen = [Int: Pair]()
  for p in pairs where abs(p.d - place) < near && p.weight > chosen[p.i]?.weight ?? 0 { chosen[p.i] = p }
  let hits = chosen.values.sorted { $0.i < $1.i }
  func middle(_ v: [Pair]) -> Double {
    let s = v.sorted { $0.d < $1.d }
    var left = s.reduce(0) { $0 + $1.weight } / 2
    for p in s { left -= p.weight; if left <= 0 { return p.d } }
    return s.last?.d ?? 0
  }
  // All of them say where we are, only the well timed ones by how much.
  let timed = hits.filter { !heard[$0.i].vague }
  let half = timed.count / 2
  guard half > 2, abs(middle(Array(timed[..<half])) - middle(Array(timed[half...]))) < 0.45 else { return nil }
  return Fit(move: middle(timed), words: Set(hits.map { heard[$0.i].word }).count, lead: total[top] / max(0.01, other),
    share: Double(hits.count) / Double(heard.count), timed: timed.count, span: heard[timed.last!.i].t - heard[timed[0].i].t)
}
// Single lines are often off by themselves, so the exact step takes some seconds of singing.
func solid(_ f: Fit) -> Bool { f.span > 12 && f.timed >= 16 }
// now: how much later the words come already. When they are clearly off a rough step comes first.
func sure(_ f: Fit, now: Double = 0) -> Bool {
  let far = abs(f.move) > 2, off = abs(f.move - now)
  guard off > 1 || off > 0.35 && f.span > 6 && f.timed >= 8 || solid(f) else { return false }
  return f.words >= (far ? 12 : 8) && f.lead > (far ? 2 : 1.6) && f.share > (far ? 0.45 : 0.4)
}
