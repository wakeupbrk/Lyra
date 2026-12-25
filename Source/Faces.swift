import CoreText
import AppKit

// The display faces only draw Latin letters. Every other script gets a partner of the same weight
// from the ones macOS brings along, set to the same optical size, so a Korean or Arabic line hits as
// hard as an English one and mixed lines look like they belong together.
struct Cast {
  var font: NSFont
  var stroke = 0.0  // thickens faces that have no black weight, in em
  var lift = 0.0  // centres the letters where capitals have their middle, in em
}
enum Faces {
  // What the chosen face is like, which decides its partner: 0 heavy, 1 soft, 2 condensed or formal.
  private static func manner(_ font: String) -> Int {
    ["Outfit Black", "Bowlby One", "Gill Sans UltraBold", "SignPainter", "Swell", "Bagel", "Shrikhand", "Climate", "Sedgwick", "Fraunces", "Fraunces Italic", "Snell"].contains(cutName(font)) ? 1
      : ["Anton", "Barlow Condensed Black", "DIN Condensed", "Didot", "Editorial", "Editorial Italic", "Bodoni Italic", "Playfair Italic", "Instrument Italic", "Hoefler Italic", "League Gothic", "Bricolage", "Futura Condensed", "Gotisch"].contains(cutName(font)) ? 2 : 0
  }
  private static func partners(_ s: Script, _ block: UInt32, _ language: String) -> [[(String, Double)]] {
    switch s {
    case .han, .kana:
      if language == "ja" || s == .kana {
        return [[("HiraginoSans-W9", 0)], [("HiraMaruProN-W4", 0.030)], [("HiraMinProN-W6", 0.016)]]
      }
      if language == "zh-Hant" { return [[], [("STYuanti-TC-Bold", 0.012)], [("STSongti-TC-Bold", 0.014)]] }
      return [[], [("STYuanti-SC-Bold", 0.012), ("HiraginoSansGB-W6", 0.012)], [("STSongti-SC-Black", 0)]]
    case .hangul: return [[], [("BMJUAOTF", 0), ("NanumGothicExtraBold", 0.006)], [("AppleMyungjo", 0.026)]]
    case .arabic: return [[], [("MunaBlack", 0)], [("KufiStandardGK", 0.010)]]
    case .hebrew: return [[], [("RaananaBold", 0.012)], [("ArialHebrew-Bold", 0.012)]]
    case .thai: return [[("Thonburi-Bold", 0.016)], [("SukhumvitSet-Bold", 0.016)], [("Krungthep", 0.004)]]
    case .indic:
      return block == 0x900
        ? [[], [("KohinoorDevanagari-Bold", 0.010)], [("ShreeDev0714-Bold", 0.010)]]
        : block == 0xA00 ? [[], [("MuktaMahee-ExtraBold", 0)], []] : [[], [], []]
    case .latin, .greek, .cyrillic:
      return [
        [("HelveticaNeue-Bold", 0.017), ("ArialMT-Black", 0)], [("Unbounded-Black", 0), ("Arial-Black", 0)],
        [("HelveticaNeue-CondensedBlack", 0), ("Impact", 0)],
      ]
    default: return [[], [], []]
    }
  }
  // The downloaded set, in the same three manners.
  private static func pack(_ s: Script, _ block: UInt32, _ language: String) -> [[(String, Double)]] {
    switch s {
    case .han, .kana:
      if language == "ja" || s == .kana { return [[("notosansjp", 0)], [("mplusrounded1c", 0)], [("delagothicone", 0)]] }
      return language == "zh-Hant" ? [[("notosanstc", 0)], [], []] : [[("notosanssc", 0)], [("zcoolkuaile", 0.014)], []]
    case .hangul: return [[("notosanskr", 0)], [("jua", 0.010)], [("blackhansans", 0)]]
    case .arabic: return [[("cairo", 0)], [("lalezar", 0)], []]
    case .hebrew: return [[("heebo", 0)], [("rubik", 0)], []]
    case .thai: return [[("kanit", 0)], [("prompt", 0)], []]
    case .latin: return [[], [("poppins", 0)], []]
    case .indic:
      return switch block {
      case 0x900: [[("poppins", 0)], [("baloo2", 0.004)], []]
      case 0x980: [[("notosansbengali", 0)], [], []]
      case 0xA00: [[("notosansgurmukhi", 0)], [], []]
      case 0xB80: [[("notosanstamil", 0)], [], []]
      case 0xC00: [[("notosanstelugu", 0)], [], []]
      default: [[], [], []]
      }
    default: return [[], [], []]
    }
  }
  // Letters a language needs beyond plain Latin. A face without them all sits out the whole song,
  // so words with and without them never look different.
  static let alphabets = [
    "az": "əƏğĞıİşŞçÇöÖüÜ", "tr": "ğĞıİşŞçÇöÖüÜ", "vi": "ăâđêôơưạảấầẩẫậắằẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ",
    "pl": "ąćęłńóśźżŁŚŻ", "cs": "áčďéěíňóřšťúůýž", "sk": "áäčďéíĺľňóôŕšťúýž", "hu": "áéíóöőúüű", "ro": "ăâîșț",
    "hr": "čćđšž",
  ]
  static func forget() { known = [:] }
  private static var sets = [String: CharacterSet]()
  static func covers(_ f: NSFont, _ s: String) -> Bool {
    let set = sets[f.fontName] ?? CTFontCopyCharacterSet(f) as CharacterSet
    sets[f.fontName] = set
    return s.unicodeScalars.allSatisfy { Script.of($0) == nil || set.contains($0) }
  }
  // A letter or two that show how large a script is drawn, and how tall they should come out.
  private static func measure(_ s: Script, _ block: UInt32) -> (String, Double)? {
    switch s {
    case .latin, .greek, .cyrillic, .armenian, .georgian: nil
    case .han, .kana: ("国", 0.84)
    case .hangul: ("한", 0.82)
    case .arabic: ("لعم", 0.98)
    case .hebrew: ("ה", 0.70)
    case .thai: ("บ", 0.52)
    case .lao: ("ບ", 0.52)
    case .khmer: ("ក", 0.52)
    case .myanmar: ("က", 0.52)
    case .tibetan: ("ཀ", 0.74)
    case .ethiopic: ("ሀ", 0.70)
    case .indic: (String(UnicodeScalar(block == 0xD80 ? 0xD9A : block + 0x15)!), 0.64)
    }
  }
  private static var known = [String: Cast]()
  // The face for one stretch of text in a single script.
  static func cast(_ text: String, _ script: Script, _ font: String, _ base: NSFont, _ language: String) -> Cast {
    let em = base.pointSize / (cutOf(font)?.scale ?? 1)
    let house = font.isEmpty || font == houseFace
    let need = script == .latin ? text + (alphabets[language] ?? "") : text
    if covers(base, need), script != .han || language != "ja" || base.fontName != "HiraginoSansGB-W6" {
      return Cast(font: base, stroke: house ? 0.017 : cutOf(font)?.stroke ?? 0)
    }
    let block = (text.unicodeScalars.first { Script.of($0) == script }?.value ?? 0) & ~0x7F
    // The system may split a script over several files, so the letters themselves are part of the key
    // only when a named partner does not have them all.
    let key = "\(script.rawValue)|\(block)|\(manner(font))|\(script == .han || script == .latin ? language : "")|\(Int(em))"
    if let hit = known[key], covers(hit.font, text) { return hit }
    let all = partners(script, block, language)
    var out: Cast?
    let extra = pack(script, block, language)
    let m = manner(font)
    for (own, list) in [(true, extra[m]), (false, all[m]), (true, extra[0]), (false, all[0])] where out == nil {
      for (name, stroke) in list {
        if let f = own ? FontPack.face(name, em) : NSFont(name: name, size: em), covers(f, need) {
          out = Cast(font: f, stroke: stroke)
          break
        }
      }
    }
    if out == nil {
      let system = CTFontCreateForStringWithLanguage(
        NSFont.systemFont(ofSize: em, weight: .black), text as CFString,
        CFRange(location: 0, length: text.utf16.count), language.isEmpty ? nil : language as CFString)
      out = Cast(font: system, stroke: CTFontGetSymbolicTraits(system).contains(.traitBold) ? 0.004 : 0.022)
    }
    if let (sample, want) = measure(script, block) {
      let line = CTLineCreateWithAttributedString(NSAttributedString(string: sample, attributes: [.font: out!.font]))
      let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
      if box.height > 1 {
        let k = clamp(want * em / box.height, 0.7, 1.4)
        out!.font = CTFontCreateCopyWithAttributes(out!.font, em * k, nil, nil)
        out!.lift = (base.capHeight / 2 - box.midY * k) / em
      }
    }
    known[key] = out
    return out!
  }
  // Stretches of one script. Spaces, digits and marks go with the letters before them.
  static func runs(_ text: String) -> [(String, Script)] {
    var out = [(String, Script)]()
    var lead = ""
    for c in text {
      var s = c.unicodeScalars.lazy.compactMap { Script.of($0) }.first
      if s == .kana { s = .han }  // one face for Japanese
      if let s, s != out.last?.1 {
        out.append((lead + String(c), s))
        lead = ""
      } else if out.isEmpty {
        lead.append(c)
      } else {
        out[out.count - 1].0.append(c)
      }
    }
    if !lead.isEmpty { out.append((lead, .latin)) }
    return out
  }
}
// Marks above and below need rows further apart than capitals do.
func airy(_ text: String) -> Double {
  var most = 1.0
  for u in text.unicodeScalars {
    switch Script.of(u) {
    case .thai, .lao, .khmer, .myanmar, .tibetan, .indic: return 1.30
    case .arabic: most = 1.26
    case .han, .kana, .hangul: most = max(most, 1.10)
    case .latin where (0x1EA0...0x1EF9).contains(u.value): most = max(most, 1.12)
    default: break
    }
  }
  return most
}
