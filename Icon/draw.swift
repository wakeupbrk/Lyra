// Draws Lyra.icns: swift Icon/draw.swift <font.ttf> <output folder>
import AppKit

let args = CommandLine.arguments
let provider = CGDataProvider(url: URL(fileURLWithPath: args[1]) as CFURL)!
let face = CTFontCreateWithGraphicsFont(CGFont(provider)!, 1000, nil, nil)
let set = URL(fileURLWithPath: args[2]).appendingPathComponent("Lyra.iconset")
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
var ch: UniChar = 0x201D
var g: CGGlyph = 0
CTFontGetGlyphsForCharacters(face, &ch, &g, 1)
let mark = CTFontCreatePathForGlyph(face, g, nil)!
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
  CGColor(colorSpace: space, components: [r, g, b, a])!
}
func draw(_ px: Int) -> Data {
  let c = CGContext(
    data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
  let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
  let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
  c.saveGState()
  c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024,
    color: color(0, 0, 0, 0.3))
  c.addPath(shape)
  c.setFillColor(color(0.96, 0.957, 0.937))
  c.fillPath()
  c.restoreGState()
  c.addPath(shape)
  c.clip()
  c.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(0.985, 0.98, 0.965), color(0.90, 0.885, 0.85)] as CFArray,
      locations: [0, 1])!, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
  let box = mark.boundingBoxOfPath
  let k = 470 / box.width
  var move = CGAffineTransform(translationX: 512, y: 512).scaledBy(x: k, y: k)
    .translatedBy(x: -box.midX, y: -box.midY)
  c.addPath(mark.copy(using: &move)!)
  c.clip()
  c.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(0.93, 0.27, 0.18), color(0.78, 0.15, 0.10)] as CFArray,
      locations: [0, 1])!, start: CGPoint(x: 512, y: 720), end: CGPoint(x: 512, y: 300), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
  try! draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
  try! draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
