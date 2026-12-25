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
    CGGradient(colorsSpace: space, colors: [color(0.985, 0.98, 0.995), color(0.90, 0.89, 0.955)] as CFArray, locations: [0, 1])!,
    start: CGPoint(x: 340, y: 420), end: CGPoint(x: 340, y: 0), options: [])
  // A large, pale star at each side, the one from the icon.
  func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ink: CGColor) {
    let p = CGMutablePath(), n = r * 0.10
    p.move(to: CGPoint(x: x, y: y + r))
    for (cx, cy, ex, ey) in [(n, n, r, 0), (n, -n, 0, -r), (-n, -n, -r, 0), (-n, n, 0, r)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
      p.addQuadCurve(to: CGPoint(x: x + ex, y: y + ey), control: CGPoint(x: x + cx, y: y + cy))
    }
    c.addPath(p)
    c.setFillColor(ink)
    c.fillPath()
  }
  let pale = color(0.40, 0.26, 0.86, 0.085)
  star(40, 356, 118, pale)
  star(640, 52, 150, pale)
  star(560, 372, 26, pale)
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
  line("Vega", 46, 338, color(0.09, 0.08, 0.14), -1.4)
  line("Drag the app to Applications to install", 16, 306, color(0.35, 0.33, 0.42), -0.2)
  c.setStrokeColor(color(0.40, 0.26, 0.86))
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
