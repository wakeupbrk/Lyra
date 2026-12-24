import Foundation
import NaturalLanguage

// What Lyra knows about writing: which script a letter belongs to, where words begin in languages
// that don't use spaces, and roughly how long a word takes to sing.
enum Script: String {
  case latin, greek, cyrillic, armenian, georgian, hebrew, arabic, indic, thai, lao, khmer, myanmar,
    tibetan, ethiopic, hangul, kana, han

  // Nil for digits, punctuation and marks, which go with whatever they stand next to.
  static func of(_ u: Unicode.Scalar) -> Script? {
    switch u.value {
    case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x2AF, 0x1E00...0x1EFF,
      0x2C60...0x2C7F, 0xA720...0xA7FF, 0xFF21...0xFF3A, 0xFF41...0xFF5A: .latin
    case 0x370...0x3FF, 0x1F00...0x1FFF: .greek
    case 0x400...0x52F, 0x1C80...0x1C8F, 0x2DE0...0x2DFF, 0xA640...0xA69F: .cyrillic
    case 0x531...0x58F: .armenian
    case 0x10A0...0x10FF, 0x1C90...0x1CBF, 0x2D00...0x2D2F: .georgian
    case 0x591...0x5FF, 0xFB1D...0xFB4F: .hebrew
    case 0x610...0x61A, 0x620...0x65F, 0x66E...0x6D3, 0x6D5...0x6FF, 0x750...0x77F, 0x870...0x8FF,
      0xFB50...0xFDFF, 0xFE70...0xFEFC: .arabic
    case 0x900...0xDFF: .indic
    case 0xE01...0xE4F: .thai
    case 0xE81...0xEDF: .lao
    case 0xF00...0xFFF: .tibetan
    case 0x1000...0x109F, 0xA9E0...0xA9FF, 0xAA60...0xAA7F: .myanmar
    case 0x1200...0x139F, 0x2D80...0x2DDF: .ethiopic
    case 0x1780...0x17FF: .khmer
    case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7FF: .hangul
    case 0x3041...0x3096, 0x309D...0x309F, 0x30A1...0x30FA, 0x30FC...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: .kana
    case 0x3005, 0x3007, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x3FFFF: .han
    default: nil
    }
  }
  static func of(_ s: String) -> Script? { s.unicodeScalars.lazy.compactMap { of($0) }.first }
  var rightToLeft: Bool { self == .arabic || self == .hebrew }
  // Letters that touch their neighbours. Such a word moves in one piece.
  var joined: Bool { [.arabic, .indic, .tibetan, .myanmar, .khmer].contains(self) }
  var spaced: Bool { ![.han, .kana, .thai, .lao, .khmer, .myanmar, .tibetan].contains(self) }
  // Full-width letters: a dozen of them fill a line.
  var wide: Bool { self == .han || self == .kana || self == .hangul }
}
func sounded(_ c: Character) -> Bool { c.isLetter || c.isNumber }
// Reads right to left when most of its letters do.
func rightToLeft(_ s: String) -> Bool {
  var n = 0
  for u in s.unicodeScalars { if let k = Script.of(u) { n += k.rightToLeft ? 1 : -1 } }
  return n > 0
}
// The language of a song as a short code, or "" when it is anyone's guess.
func tongue(_ text: String) -> String {
  let text = String(text.prefix(3000))
  var count = [Script: Double]()
  for u in text.unicodeScalars { if let s = Script.of(u) { count[s, default: 0] += s.wide ? 2.2 : 1 } }
  guard let top = count.max(by: { $0.value < $1.value }) else { return "" }
  let kana = count[.kana] ?? 0
  let han = count[.han] ?? 0
  if kana > 0.08 * (kana + han), kana + han >= top.value * 0.6 { return "ja" }
  if top.key == .hangul { return "ko" }
  // macOS does not know Azerbaijani and calls it Turkish. The letter ə settles it.
  if top.key == .latin {
    let schwa = text.unicodeScalars.reduce(0.0) { $0 + ($1.value == 0x259 || $1.value == 0x18F ? 1 : 0) }
    if schwa > 0.015 * top.value { return "az" }
  }
  if top.key == .latin, arabizi(text) { return "arq" }
  let guess = NLLanguageRecognizer()
  if top.key == .han { guess.languageConstraints = [.simplifiedChinese, .traditionalChinese] }
  guess.processString(text)
  guard let best = guess.languageHypotheses(withMaximum: 1).first, best.value > 0.5 else { return "" }
  return best.key.rawValue == "pa-Guru" ? "pa" : best.key.rawValue
}

struct Piece {
  var text: String
  var at: Int  // the character it starts on
  var tight = false  // no space before it
}
private let openers = Set("「『（(《〈【“‘[¿¡")
private let trailers: Set<String> = ["的", "了", "着", "著", "过", "過", "吗", "嗎", "吧", "呢", "啊", "们", "們", "地", "得"]
// Cuts a line into the words that take the stage one after the other.
func pieces(_ text: String, _ language: String) -> [Piece] {
  let all = Array(text)
  var out = [Piece]()
  var i = 0
  while i < all.count {
    if all[i].isWhitespace {
      i += 1
      continue
    }
    var end = i
    while end < all.count, !all[end].isWhitespace { end += 1 }
    let chunk = String(all[i..<end])
    if chunk.unicodeScalars.contains(where: { Script.of($0)?.spaced == false }) {
      for (n, p) in dense(chunk, language).enumerated() {
        out.append(Piece(text: p.text, at: i + p.at, tight: n > 0))
      }
    } else {
      out.append(Piece(text: chunk, at: i))
    }
    i = end
  }
  return out
}
// Scripts without spaces. The dictionary finds the words; endings and particles stay with theirs,
// because a lone "of" or "to" on a full screen says nothing.
private func dense(_ chunk: String, _ language: String) -> [Piece] {
  let cutter = NLTokenizer(unit: .word)
  cutter.string = chunk
  if !language.isEmpty { cutter.setLanguage(NLLanguage(language)) }
  let all = Array(chunk)
  var starts = cutter.tokens(for: chunk.startIndex..<chunk.endIndex).map {
    chunk.distance(from: chunk.startIndex, to: $0.lowerBound)
  }
  if starts.isEmpty { return [Piece(text: chunk, at: 0)] }
  for k in starts.indices {
    let floor = k == 0 ? 0 : starts[k - 1] + 1
    while starts[k] > floor, openers.contains(all[starts[k] - 1]) { starts[k] -= 1 }
  }
  starts[0] = 0
  var out = [Piece]()
  var forward = false  // the last piece is waiting for a word to lean on
  for (k, a) in starts.enumerated() {
    let s = String(all[a..<(k + 1 < starts.count ? starts[k + 1] : all.count)])
    let bare = s.filter(sounded)
    let kinds = Set(bare.unicodeScalars.compactMap { Script.of($0) })
    var back = forward
    forward = false
    if let last = out.last, last.text.last.map(sounded) == true {
      let size = last.text.count + bare.count
      if kinds == [.kana] {
        let soft = bare.unicodeScalars.allSatisfy { $0.value < 0x30A0 }
        back = soft && bare.count <= 3 && size <= 6 || back && size <= 6
      } else if kinds == [.han] {
        back = language != "ja" && trailers.contains(bare) && size <= 5 || back && size <= 5
      } else if kinds.first?.spaced == false {
        back = back || bare.count == 1
      } else {
        back = false
      }
    } else {
      back = false
    }
    if back { out[out.count - 1].text += s } else { out.append(Piece(text: s, at: a)) }
    if kinds == [.han], language != "ja", bare.count == 1, s.count == 1, !trailers.contains(bare) { forward = true }
  }
  return out
}

// How many beats a word is sung on.
func beats(_ word: String, _ language: String) -> Double {
  var sum = 0.0
  var latin = ""
  var clusters = 0.0
  for c in word {
    guard let u = c.unicodeScalars.first, let s = Script.of(u) else { continue }
    switch s {
    case .latin: latin.append(c)
    case .greek, .cyrillic:
      let plain = String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
      if "аеиоуыэюяієўαεηιουω".contains(plain) || "ёїй".contains(c) && c != "й" { sum += 1 }
    case .kana: sum += "ゃゅょぁぃぅぇぉャュョァィゥェォ".contains(c) ? 0 : "ーっッんン".contains(c) ? 0.35 : 0.62
    case .han: sum += language == "ja" ? 1.05 : 1
    case .hangul: sum += 1
    case .hebrew, .arabic: clusters += 0.5
    case .thai, .lao: clusters += 0.45
    default: clusters += 0.8
    }
  }
  if !latin.isEmpty {
    let s = Array(latin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased())
    var n = 0
    var inside = false
    for c in s {
      let vowel = "aeiouyıəæøœ".contains(c)
      if vowel && !inside { n += 1 }
      inside = vowel
    }
    // "Time" and "danse" end in silence, "noche" and "amore" don't.
    if s.count > 3, s.last == "e", latin.last?.lowercased() == "e", n > 1, ["", "en", "fr"].contains(language) { n -= 1 }
    if n == 0 { n = max(1, s.count / 3) }
    sum += Double(n)
  }
  return max(0.5, sum + clusters)
}
// Words that connect rather than carry. They step back so the others can land.
private let quietWords: [String: String] = [
  "en": "a an the of to in on at is it its it's and or but for as be by so if my your i i'm you we he she they me us was are am do that this with from then than just",
  "es": "a al de del la las el los lo un una que y e o en mi mis tu tus te se me le su sus es con por para no si yo ya como",
  "fr": "à a au aux de des du la le les l' un une que qui et en ma mon mes ta ton tes te se me je j'ai tu il elle on ne pas est dans pour sur ce c'est y",
  "pt": "a o as os um uma de do da dos das que e em no na meu minha teu tua te se me eu é com por pra para não mais",
  "it": "a al il lo la i gli le un una di del della che e è in mi ti si ci me te io tu non con per ma se da",
  "de": "der die das den dem ein eine einen und oder in im an am auf zu ist ich du er sie es wir ihr mir mich dir dich mit von so nicht für was wie",
  "nl": "de het een en of in op aan te is ik je jij hij zij we wij mij me dat die met van voor niet zo",
  "sv": "en ett och att i på är jag du han hon vi det den som för med av så inte mig dig",
  "pl": "i w z na do to się nie że ja ty my mi ci jak co o a za od",
  "tr": "bir ve bu o da de ki ne ben sen mi için ile gibi",
  "az": "və bir bu o da də ki mən sən biz siz mənim sənin mənə sənə məni səni ilə üçün nə ya mi mı mu mü",
  "id": "di ke dan yang ku kau aku kamu ini itu dari untuk tak",
  "ru": "и в на с я ты он она мы вы не но а что как по за от к у о из мне меня тебя тебе это же бы ли",
  "uk": "і й в у на з я ти він вона ми ви не але а що як по за від до мені мене тебе це же",
  "el": "ο η το οι τα τον την του της και να με σε για που δε δεν μου σου θα στο στη",
  "ar": "في من على يا و ما لا أنا انا انت أنت نتي هو هي ان أن عن مع كل لي اللي راني راك راكي ولا غير باش",
  "arq": "w ou o fi f fel men mn mel 3la ala 3lia ya ma la li lli ana nti nta hiya houwa m3a maa ila bach ghir ghi rani rak raki had hada hadi b bel l el w'ana wana te me je tu le les de et",
  "he": "של את על לא אני אתה הוא היא זה עם כל כי גם מה אם",
  "hi": "है हैं का की के में से को ने और मैं तू ये वो जो भी हो पर तो ना ही",
  "ur": "ہے کا کی کے میں سے کو نے اور تو یہ وہ جو بھی",
  "fa": "و در به از که را این آن من تو با تا",
  "vi": "là và của có không cho em anh ta mà thì đã sẽ với",
]
func connecting(_ language: String) -> Set<String> {
  let known = quietWords[language] ?? quietWords[String(language.prefix(2))] ?? [quietWords["en"]!, quietWords["es"]!, quietWords["fr"]!].joined(separator: " ")
  // Songs in every language borrow English lines.
  let extra = language == "en" || language == "de" ? "" : " the and to of my your i'm it's you i"
  return Set((known + extra).split(separator: " ").map(String.init))
}
