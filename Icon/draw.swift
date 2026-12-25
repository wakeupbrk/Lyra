// Makes Vega.icns from a square picture that the app drew itself:
//   Vega --check --vega "9/2/37/Flex/Violet" --words "✦" --size 1.62 --at 1.0 --width 1648 --tall 1648 --name star --out <folder>
//   swift Icon/draw.swift <folder>/star.jpg <output folder>
import AppKit

let args = CommandLine.arguments
let picture = NSImage(contentsOfFile: args[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let set = URL(fileURLWithPath: args[2]).appendingPathComponent("Vega.iconset")
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ v: CGFloat, _ a: CGFloat) -> CGColor { CGColor(colorSpace: space, components: [v, v, v, a])! }
func draw(_ px: Int) -> Data {
  let c = CGContext(
    data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.interpolationQuality = .high
  let k = CGFloat(px) / 1024
  c.scaleBy(x: k, y: k)
  let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
  let shape = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186).cgPath
  c.saveGState()
  c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: color(0, 0.4))
  c.addPath(shape)
  c.setFillColor(color(0.04, 1))
  c.fillPath()
  c.restoreGState()
  c.saveGState()
  c.addPath(shape)
  c.clip()
  // Small sizes come closer, so the star stays a star in a list.
  let near: CGFloat = px <= 64 ? 1.14 : 1.04
  c.draw(picture, in: tile.insetBy(dx: 412 * (1 - near), dy: 412 * (1 - near)))
  c.restoreGState()
  // The light that falls on the edge of the tile.
  c.addPath(NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 184, yRadius: 184).cgPath.copy(strokingWithWidth: 4, lineCap: .round, lineJoin: .round, miterLimit: 1))
  c.clip()
  c.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(1, 0.55), color(1, 0.06), color(1, 0.16)] as CFArray, locations: [0, 0.55, 1])!,
    start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
  return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
  try! draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
  try! draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
