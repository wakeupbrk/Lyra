import Foundation

// A video is named by whoever uploaded it: "Artist - Song (Official Video) [4K]" on some channel, or
// only "Song" on the artist's own. This turns that into names a lyrics library knows.
private let extras =
  #"official|officiel|oficial|offizielle|videos?|vidéo|audio|lyrics?|lyric|letra|paroles|clip|visuali[sz]er|mv|m/v|hd|hq|uhd|4k|8k|60fps|explicit|remaster(ed)?|colou?r coded|sing.?a.?long|prod\.?|premiere|legendado|subtitulad[ao]|subs?|full song|out now"#
private func cut(_ s: String, _ pattern: String, _ with: String = "") -> String {
  s.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
}
private func tidy(_ s: String) -> String {
  cut(s, #"\s+"#, " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–—|:,\"“”").union(.whitespacesAndNewlines))
}
func channelName(_ s: String) -> String {
  var t = cut(s, #"\s+-\s+(topic|thema|tema|sujet)$"#)
  if t.hasSuffix("VEVO"), t.count > 4 {
    // "RickAstleyVEVO" is "Rick Astley".
    t = String(t.dropLast(4)).replacingOccurrences(of: #"(?<=[a-z])(?=[A-Z])"#, with: " ", options: .regularExpression)
  }
  t = cut(t, #"\s+official(\s+(channel|music|artist channel))?$|^official\s+"#)
  return tidy(t).isEmpty ? s : tidy(t)
}
// The likely title and artist, best guess first.
func songNames(_ title: String, _ channel: String) -> [(title: String, artist: String)] {
  let by = channelName(channel)
  // On these channels YouTube fills in the names itself.
  if channel.hasSuffix(" - Topic") { return [(title, by)] }
  var t = title.replacingOccurrences(of: #"[\p{Extended_Pictographic}\x{FE0F}]"#, with: "", options: .regularExpression)
  t = cut(t, #"\s*[\(\[【（][^\)\]】）]*(?<![\p{L}])("# + extras + #")(?![\p{L}])[^\)\]】）]*[\)\]】）]"#)
  t = cut(t, #"\s+(\||｜|//)\s*.*$"#)
  t = cut(t, #"\s+#\S+"#)
  // The same words without brackets, as long as a title is left in front of them.
  let bare = cut(t, #"\s+(the\s+)?(official|officiel|clip officiel|(with\s+)?lyrics?|music video|lyric video|visuali[sz]er|m/v|mv|hd|hq|4k|audio)(?![\p{L}]).*$"#)
  if !tidy(bare).isEmpty, bare.range(of: #"[-–—:]\s*$"#, options: .regularExpression) == nil { t = bare }
  t = tidy(t)
  if t.isEmpty { t = title }
  func same(_ a: String, _ b: String) -> Bool { !singers(a).isDisjoint(with: singers(b)) }
  func person(_ s: String) -> String { let p = tidy(cut(s, #"\s*[\(\[（][^\)\]）]*[\)\]）]"#)); return p.isEmpty ? s : p }
  if let r = t.range(of: #"\s+[-–—]\s+|(?<=\S)[-–—]\s+|\s+[-–—](?=\S)"#, options: .regularExpression) {
    let (a, b) = (tidy(String(t[..<r.lowerBound])), tidy(String(t[r.upperBound...])))
    if !a.isEmpty, !b.isEmpty {
      if same(a, by) { return [(b, person(a))] }
      if same(b, by) { return [(a, person(b))] }
      return [(b, person(a)), (a, person(b)), (a, by)]
    }
  }
  // BTS (방탄소년단) 'Dynamite', YOASOBI「アイドル」
  if let m = t.firstMatch(of: /^(.+?)(?:\s+['‘"“]|\s*[「『])(.{2,}?)(?:['’"”](?=\s|$)|[」』])/) {
    let (a, b) = (person(String(m.1)), tidy(String(m.2)))
    if !a.isEmpty, !b.isEmpty { return [(b, a), (t, by)] }
  }
  return [(t, by)]
}
// Whether a video says about itself that it is a song. Only used when YouTube's own category is not known.
func soundsLikeSong(_ title: String, _ channel: String) -> Bool {
  if channel.hasSuffix(" - Topic") || channel.hasSuffix("VEVO") { return true }
  return title.range(
    of: #"(official|officiel|oficial)\s+(music\s+|lyrics?\s+|hd\s+)?(video|vidéo|audio|visuali[sz]er|mv)|clip officiel|(music|lyrics?) video|[\(\[](audio|lyrics?|visuali[sz]er|m/?v)[\)\]]"#,
    options: [.regularExpression, .caseInsensitive]) != nil
}
