import AppKit
import CoreText

// The faces Vega brings along or borrows from macOS, each at the exact cut that looks best this large.
// Some have an axis that moves while a word is sung: the letters themselves grow wider, heavier or
// melt. Nothing is scaled, every width is drawn by the typeface's own designer.
struct Cut {
  enum Kind { case house, own, mac, system(NSFontDescriptor.SystemDesign) }
  struct Flex { let tag: String, from: Double, to: Double, rest: Double }  // rest: 0...1, where it sits by itself
  var kind = Kind.own
  var name = ""  // file name in Fonts, or the PostScript name of a face macOS has
  var italic = false
  var axes = [String: Double]()
  var flex: Flex?
  var scale = 1.0, stroke = 0.0  // set larger to look as big as the others; extra stroke in em
}
let cuts: [String: Cut] = [
  "Flex": Cut(kind: .system(.default), axes: ["wght": 1000, "opsz": 96], flex: .init(tag: "wdth", from: 30, to: 150, rest: 0.60)),
  "Flex Italic": Cut(kind: .system(.default), italic: true, axes: ["wght": 1000, "opsz": 96], flex: .init(tag: "wdth", from: 30, to: 150, rest: 0.72)),
  "Swell": Cut(kind: .system(.rounded), flex: .init(tag: "wght", from: 120, to: 1000, rest: 1)),
  "Editorial": Cut(kind: .system(.serif), axes: ["wght": 1000, "opsz": 256]),
  "Editorial Italic": Cut(kind: .system(.serif), italic: true, axes: ["wght": 1000, "opsz": 256]),
  "Anybody": Cut(name: "Anybody", axes: ["wght": 900], flex: .init(tag: "wdth", from: 50, to: 150, rest: 0.5)),
  "Climate": Cut(name: "ClimateCrisis", flex: .init(tag: "YEAR", from: 1979, to: 2050, rest: 0), scale: 0.96),
  "Fraunces": Cut(name: "Fraunces", axes: ["SOFT": 100, "WONK": 1, "opsz": 144, "wght": 900], scale: 1.04),
  "Fraunces Italic": Cut(name: "Fraunces-Italic", axes: ["SOFT": 100, "WONK": 1, "opsz": 144, "wght": 900], scale: 1.06),
  "Shrikhand": Cut(name: "Shrikhand-Regular"),
  "Bodoni Italic": Cut(name: "BodoniModa-Italic", axes: ["opsz": 28, "wght": 900], scale: 1.06, stroke: 0.006),
  "Playfair Italic": Cut(name: "Playfair-Italic", axes: ["opsz": 1200, "wdth": 112.5, "wght": 900], scale: 1.08, stroke: 0.006),
  "Instrument Italic": Cut(name: "InstrumentSerif-Italic", scale: 1.14, stroke: 0.008),
  "Gotisch": Cut(name: "GrenzeGotisch", axes: ["wght": 900], scale: 1.10),
  "Syne": Cut(name: "Syne", axes: ["wght": 800]),
  "Bricolage": Cut(name: "BricolageGrotesque", axes: ["opsz": 96, "wdth": 75, "wght": 800], scale: 1.08),
  "Bagel": Cut(name: "BagelFatOne-Regular", scale: 1.04),
  "Gasoek": Cut(name: "GasoekOne-Regular", scale: 0.96),
  "Sedgwick": Cut(name: "SedgwickAveDisplay-Regular", scale: 1.16, stroke: 0.010),
  "League Gothic": Cut(name: "LeagueGothic", axes: ["wdth": 75], scale: 1.20),
  "Snell": Cut(kind: .mac, name: "SnellRoundhand-Black", scale: 1.16, stroke: 0.010),
  "Hoefler Italic": Cut(kind: .mac, name: "HoeflerText-BlackItalic", scale: 1.06, stroke: 0.004),
  "Futura Condensed": Cut(kind: .mac, name: "Futura-CondensedExtraBold", scale: 1.06),
  "Didot": Cut(kind: .mac, name: "Didot-Bold", scale: 1.06, stroke: 0.010),
  "American Typewriter": Cut(kind: .mac, name: "AmericanTypewriter-Bold", stroke: 0.010),
  "SignPainter": Cut(kind: .mac, name: "SignPainter-HouseScriptSemibold", scale: 1.16, stroke: 0.010),
  "Phosphate": Cut(kind: .mac, name: "Phosphate-Inline", scale: 1.04),
  "DIN Condensed": Cut(kind: .mac, name: "DINCondensed-Bold", scale: 1.16, stroke: 0.006),
  "Gill Sans UltraBold": Cut(kind: .mac, name: "GillSans-UltraBold", scale: 0.94),
  "Avenir Next Heavy": Cut(kind: .mac, name: "AvenirNext-HeavyItalic"),
  "Archivo Black": Cut(name: "ArchivoBlack-Regular"),
  "Outfit Black": Cut(name: "Outfit", axes: ["wght": 900]),
  "Unbounded Black": Cut(name: "Unbounded", axes: ["wght": 900]),
  "Anton": Cut(name: "Anton-Regular"),
  "Barlow Condensed Black": Cut(name: "BarlowCondensed-Black"),
  "Bowlby One": Cut(name: "BowlbyOne-Regular"),
]
// "Flex@3" is the fourth of the drawn steps along the axis. Between two steps the letters are blended.
let flexSteps = 8
func cutName(_ font: String) -> String { font.firstIndex(of: "@").map { String(font[..<$0]) } ?? font }
func cutOf(_ font: String) -> Cut? { cuts[cutName(font)] }
private func tag(_ s: String) -> NSNumber { NSNumber(value: s.utf8.reduce(0) { $0 << 8 | Int($1) }) }
private var files = [String: CTFontDescriptor]()
func displayFace(_ font: String, _ size: CGFloat) -> NSFont {
  guard let c = cutOf(font) else {
    if font.isEmpty || font == houseFace {
      return NSFont(name: "HelveticaNeue-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
    }
    return NSFont(name: font, size: size) ?? NSFontManager.shared.font(withFamily: font, traits: [], weight: 9, size: size)
      ?? .systemFont(ofSize: size, weight: .black)
  }
  let size = size * c.scale
  var axes = c.axes
  if let f = c.flex {
    let k = font.firstIndex(of: "@").flatMap { Double(font[font.index(after: $0)...]) }.map { $0 / Double(flexSteps - 1) } ?? f.rest
    // Widths are spread evenly to the eye, which means by ratio.
    axes[f.tag] = f.from * pow(f.to / f.from, k)
  }
  let set = [kCTFontVariationAttribute: Dictionary(uniqueKeysWithValues: axes.map { (tag($0), NSNumber(value: $1)) })] as CFDictionary
  let plain = NSFont.systemFont(ofSize: size, weight: .black)
  switch c.kind {
  case .house: return plain
  case .mac: return NSFont(name: c.name, size: size) ?? plain
  case .system(let design):
    var d = plain.fontDescriptor
    if design != .default { d = d.withDesign(design) ?? d }
    if c.italic { d = d.withSymbolicTraits(.italic) }
    guard let f = NSFont(descriptor: d, size: size) else { return plain }
    return axes.isEmpty ? f : CTFontCreateCopyWithAttributes(f, size, nil, CTFontDescriptorCreateWithAttributes(set)) as NSFont
  case .own:
    if files[c.name] == nil, let u = Bundle.main.url(forResource: c.name, withExtension: "ttf") {
      files[c.name] = (CTFontManagerCreateFontDescriptorsFromURL(u as CFURL) as? [CTFontDescriptor])?.first
    }
    guard let d = files[c.name] else { return plain }
    return CTFontCreateWithFontDescriptor(axes.isEmpty ? d : CTFontDescriptorCreateCopyWithAttributes(d, set), size, nil) as NSFont
  }
}
