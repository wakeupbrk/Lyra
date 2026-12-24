// Draws the disk image's background: swift Icon/installer.swift <font.ttf> <output folder>
import AppKit

let args = CommandLine.arguments
let provider = CGDataProvider(url: URL(fileURLWithPath: args[1]) as CFURL)!
let face = CTFontCreateWithGraphicsFont(CGFont(provider)!, 1000, nil, nil)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
  CGColor(colorSpace: space, components: [r, g, b, a])!
}
func draw(_ k: CGFloat) -> Data {
  let c = CGContext(
    data: nil, width: Int(680 * k), height: Int(420 * k), bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  c.scaleBy(x: k, y: k)
  c.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(0.985, 0.98, 0.965), color(0.93, 0.915, 0.885)] as CFArray, locations: [0, 1])!,
    start: CGPoint(x: 340, y: 420), end: CGPoint(x: 340, y: 0), options: [])
  // A large, pale quote mark at each side.
  for (ch, x) in [(UniChar(0x201C), CGFloat(-26)), (UniChar(0x201D), CGFloat(520))] {
    var u = ch, g: CGGlyph = 0
    CTFontGetGlyphsForCharacters(face, &u, &g, 1)
    let p = CTFontCreatePathForGlyph(face, g, nil)!, b = p.boundingBoxOfPath
    let s = 186 / b.width
    var m = CGAffineTransform(translationX: x, y: x < 0 ? 262 : -22).scaledBy(x: s, y: s).translatedBy(x: -b.minX, y: -b.minY)
    c.addPath(p.copy(using: &m)!)
    c.setFillColor(color(0.86, 0.19, 0.13, 0.075))
    c.fillPath()
  }
  func line(_ s: String, _ size: CGFloat, _ y: CGFloat, _ ink: CGColor, _ track: CGFloat) {
    let a = NSAttributedString(
      string: s,
      attributes: [
        .font: CTFontCreateCopyWithAttributes(face, size, nil, nil) as NSFont, .kern: track,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
      ])
    let l = CTLineCreateWithAttributedString(a)
    c.textPosition = CGPoint(x: 340 - (CTLineGetTypographicBounds(l, nil, nil, nil) - track) / 2, y: y)
    CTLineDraw(l, c)
  }
  line("Lyra", 46, 338, color(0.11, 0.10, 0.09), -1.4)
  line("Drag the app to Applications to install", 16, 306, color(0.38, 0.35, 0.32), -0.2)
  c.setStrokeColor(color(0.84, 0.19, 0.13))
  c.setLineWidth(5)
  c.setLineCap(.round)
  c.setLineJoin(.round)
  c.addLines(between: [CGPoint(x: 298, y: 213), CGPoint(x: 380, y: 213)])
  c.addLines(between: [CGPoint(x: 364, y: 229), CGPoint(x: 380, y: 213), CGPoint(x: 364, y: 197)])
  c.strokePath()
  return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
let out = URL(fileURLWithPath: args[2])
try! draw(1).write(to: out.appendingPathComponent("Installer.png"))
try! draw(2).write(to: out.appendingPathComponent("Installer@2x.png"))
