import AppKit
import MetalKit

// Sample lines written for this check, two short ones and a long one each.
let verses: [(String, String, [String])] = [
  ("ja", "Japanese", ["夜の街を歩いてゆく", "君の声が聞こえるまで", "雨が止んだら空を見上げて笑おう"]),
  ("zh-Hans", "Chinese", ["我们在夜里慢慢走", "把灯都关掉", "听见城市的心跳越来越近"]),
  ("zh-Hant", "Traditional", ["我們在夜裡慢慢走", "把燈都關掉", "聽見城市的心跳越來越近"]),
  ("ko", "Korean", ["밤거리를 천천히 걸어가", "너의 목소리", "불빛이 꺼지면 다시 노래할게"]),
  ("ar", "Arabic", ["نمشي في شوارع الليل", "اسمع صوتي", "المدينة نائمة والقلب صاحي يا قمر"]),
  ("fa", "Persian", ["در شب آرام راه می رویم", "صدای تو", "چراغ ها خاموش و دل ما بیدار است"]),
  ("he", "Hebrew", ["הולכים לאט בלילה", "תקשיבי לי", "העיר ישנה והלב שלי ער עד הבוקר"]),
  ("hi", "Hindi", ["रात की सड़कों पर चलते हैं", "मेरी आवाज़", "शहर सोया है पर दिल अभी जागता है"]),
  ("pa", "Punjabi", ["ਰਾਤ ਨੂੰ ਹੌਲੀ ਤੁਰਦੇ ਹਾਂ", "ਮੇਰੀ ਆਵਾਜ਼", "ਸ਼ਹਿਰ ਸੁੱਤਾ ਹੈ ਪਰ ਦਿਲ ਜਾਗਦਾ ਹੈ"]),
  ("bn", "Bengali", ["রাতের পথে হেঁটে যাই", "আমার গান", "শহর ঘুমায় তবু মন জেগে থাকে"]),
  ("ta", "Tamil", ["இரவில் மெல்ல நடக்கிறோம்", "என் குரல்", "நகரம் தூங்கும் போது இதயம் விழிக்கும்"]),
  ("te", "Telugu", ["రాత్రి నెమ్మదిగా నడుస్తాం", "నా పాట", "నగరం నిద్రపోయినా మనసు మేలుకుంది"]),
  ("th", "Thai", ["เดินช้าๆในคืนนี้", "ฟังเสียงฉัน", "เมืองหลับแล้วแต่หัวใจยังตื่นอยู่"]),
  ("ru", "Russian", ["Мы идём по ночным улицам", "Слышишь меня", "Город уснул, а сердце ещё поёт"]),
  ("arq", "Algerian", ["Rani nemchi fi zen9et el lil", "Sma3ni ya 9albi", "El b7ar hadi w ana 3la balek mazal sahran"]),
  ("el", "Greek", ["Περπατάμε αργά τη νύχτα", "Άκου με", "Η πόλη κοιμάται μα η καρδιά ξυπνά"]),
  ("vi", "Vietnamese", ["Đường phố đêm nay thật dài", "Nghe tiếng anh", "Thành phố ngủ rồi mà tim vẫn thức"]),
  ("tr", "Turkish", ["Gece yavaşça yürürüz", "Işığı söndür", "Şehir uyur ama kalbim hâlâ şarkı söylüyor"]),
  ("az", "Azeri", ["Gecə küçələrdə yavaş gəzirik", "Səsimi eşit", "Şəhər yatır, ürəyim isə hələ oxuyur"]),
  ("pl", "Polish", ["Idziemy powoli przez noc", "Słyszysz mnie", "Miasto śpi, a serce wciąż głośno śpiewa"]),
  ("es", "Spanish", ["Caminamos lento por la noche", "Escúchame", "La ciudad duerme, mi corazón no"]),
  ("fr", "French", ["On marche doucement la nuit", "Écoute-moi", "La ville dort, mon cœur chante encore"]),
  ("km", "Khmer", ["យើងដើរយឺតៗនៅពេលយប់", "ស្តាប់ខ្ញុំ"]),
  ("ka", "Georgian", ["ღამით ნელა მივდივართ", "მომისმინე"]),
  ("hy", "Armenian", ["Գիշերով դանդաղ քայլում ենք", "Լսիր ինձ"]),
  ("am", "Amharic", ["በሌሊት ቀስ ብለን እንሄዳለን", "ስማኝ"]),
]
func verseScore(_ rows: [String]) -> Score {
  Score(parse(rows.enumerated().map { "[00:0\($0 * 3).00]" + $1 }.joined(separator: "\n")))
}
extension Model {
  // Every language in the three kinds of face, then in every style: nothing missing, nothing thin,
  // nothing off the screen, and the picture never empty while someone sings.
  func checkLanguages(_ out: URL) throws {
    let only = option("--languages")
    let list = verses.filter { v in only.map { $0.hasPrefix("-") || $0.split(separator: ",").contains(Substring(v.0)) } ?? true }
    if let at = option("--pack") {
      FontPack.home = URL(fileURLWithPath: at)
      FontPack.shared.load()
      precondition(FontPack.shared.ready)
    }
    let stage = Stage(false)
    look = Look()
    light = Lighting(backdrop: 0, rotate: nil)
    track = Track(name: "Check", artist: "Test", album: "", source: "Test", time: 0, playing: true)
    var bad = [String]()
    for (code, name, rows) in list {
      for font in ["", "Gill Sans UltraBold", "Anton"] {
        for (text, script) in rows.flatMap({ Faces.runs($0) }) {
          let c = Faces.cast(text, script, font, displayFace(font, TypeCase.em), code)
          let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: c.font]))
          for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            if (CTFontCopyPostScriptName(f) as String).contains("LastResort") { bad.append("\(name): no letters for \(text)") }
          }
          if font.isEmpty, text == Faces.runs(rows[0])[0].0 { print(name, c.font.fontName, "stroke", c.stroke, "size", (c.font.pointSize / TypeCase.em * 100).rounded() / 100) }
        }
      }
      let s = verseScore(rows)
      if s.language != code, !["fa", "km", "ka", "hy", "am"].contains(code) { print("  heard as", s.language) }
      if s.mirrored.contains(true) != ["ar", "fa", "he"].contains(code) { bad.append("\(name): reads the wrong way") }
    }
    // No letter may get lost between the text and the screen.
    for v in list {
      for font in ["", "Gill Sans UltraBold", "Anton"] {
        for word in verseScore(v.2).words where !word.text.isEmpty {
          let got = Set(Stage.type.shape(word.text, font, v.0).letters.map(\.own)).count
          let least = [.arabic, .indic, .khmer, .thai].contains(Script.of(word.text)!) ? 1 : word.text.filter(sounded).count - (word.text.contains("fi") || word.text.contains("fl") ? 1 : 0)  // drawn as one
          if got < least { bad.append("\(v.1) \(font): \(word.text) has \(got) of \(least) letters") }
        }
      }
    }
    // Fill the letter sheet several times over. Every word must stay whole, also the one being drawn
    // when a new sheet starts, and new letters must be quick enough to make while a song plays.
    if only == nil || only == "sheet" || only!.hasPrefix("-") {
      let case_ = TypeCase(Stage.gpu)
      let start = case_.epoch
      var made = 0
      var worst = 0.0
      let from = CACurrentMediaTime()
      for block in stride(from: 0x4E00, to: 0x4E00 + 1800, by: 3) {
        let word = String(String.UnicodeScalarView((0..<3).map { UnicodeScalar(block + $0)! }))
        let a = CACurrentMediaTime()
        let got = case_.shape(word, "", "ja")
        worst = max(worst, CACurrentMediaTime() - a)
        made += got.letters.count
        for (i, x) in got.letters.enumerated() {
          for y in got.letters[(i + 1)...] where x.uv.x < y.uv.z && y.uv.x < x.uv.z && x.uv.w < y.uv.y && y.uv.w < x.uv.y {
            bad.append("letters share a place in \(word)")
          }
        }
      }
      let each = (CACurrentMediaTime() - from) / Double(made) * 1000
      print(String(format: "letter sheet: %d letters, %d new sheets, %.2f ms each, slowest word %.1f ms", made, case_.epoch - start, each, worst * 1000))
      if case_.epoch - start < 1 { bad.append("the sheet never filled up") }
      if only == "sheet" {
        print("language problems:", bad.isEmpty ? "none" : bad.prefix(9).joined(separator: "\n"))
        return
      }
    }
    // One row of a few moments per language.
    let w = 300, h = 188
    let cols = option("--styles")?.split(separator: ",").compactMap { Int($0) } ?? [3, 13, 12, 1, 7, 16]
    stage.aim(w * 2, h * 2)
    let c = CGContext(
      data: nil, width: cols.count * w, height: list.count * h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    let faces = option("--font").map { [$0] } ?? ["", "Gill Sans UltraBold", "Anton"]
    for (n, v) in list.enumerated() {
      score = verseScore(v.2)
      for (k, s) in cols.enumerated() {
        look.style = s
        look.font = faces[k % faces.count]
        let full = score.phrases.filter { !score.words[$0.lowerBound].text.isEmpty }
        let phrase = full[k < 3 ? 0 : full.count - 1]
        reviewTime = score.words[phrase.upperBound - 1].time + 0.35
        reviewClock = session + 30 + reviewTime!
        stage.draw(in: stage)
        c.draw(stage.picture()!, in: CGRect(x: k * w + 1, y: c.height - (n + 1) * h + 1, width: w - 2, height: h - 2))
      }
    }
    try save(c.makeImage()!, out.appendingPathComponent((option("--name") ?? "Languages") + ".jpg"))
    // Styles that keep words whole must keep them on screen.
    stage.aim(480, 300)
    stage.overlay = true
    light.x = 0
    light.y = 0
    look.font = ""
    for v in list {
      score = verseScore(v.2)
      for s in moves.dropFirst() {
        look.style = s
        for r in score.phrases where !score.words[r.lowerBound].text.isEmpty {
          let last = score.words[r.upperBound - 1]
          reviewTime = last.start + last.length + 0.24
          // A short word is already making room for the next one by then.
          if r.upperBound < score.words.count { reviewTime = min(reviewTime!, score.words[r.upperBound].start - 0.01) }
          stage.draw(in: stage)
          let ink = stage.motion.out
          if ink.reduce(Float(0), { $0 + max(0, $1.ink.w) }) < 0.5 { bad.append("\(v.1) \(styles[s]) empty") }
          if ink.contains(where: { !($0.word.sum() + $0.move.sum() + $0.rect.sum()).isFinite }) { bad.append("\(v.1) \(styles[s]) not finite") }
          if passing.contains(s) { continue }  // these run through the frame
          var bytes = [UInt8](repeating: 0, count: 480 * 300 * 4)
          stage.offline!.getBytes(&bytes, bytesPerRow: 1920, from: MTLRegionMake2D(0, 0, 480, 300), mipmapLevel: 0)
          let cut = (0..<480).contains { bytes[$0 * 4 + 3] > 24 || bytes[(299 * 480 + $0) * 4 + 3] > 24 }
            || (0..<300).contains { bytes[$0 * 1920 + 3] > 24 || bytes[$0 * 1920 + 1919] > 24 }
          if cut { bad.append("\(v.1) \(styles[s]) cut off: \(score.words[r].map(\.text).joined(separator: "|"))") }
        }
      }
    }
    stage.overlay = false
    let all = Set(bad).sorted()
    print("language problems:", all.isEmpty ? "none" : "\(all.count)\n" + all.prefix(60).joined(separator: "\n"))
    print(all.isEmpty ? "PASS languages" : "FAIL languages", list.count)
  }
}
