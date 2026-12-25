import Metal
import QuartzCore

// What goes to the graphics chip anew with every frame: where each letter stands, and the drops on the glass. A new
// buffer per frame is a hundred of them a second, and the driver keeps thousands for a while after they are used, more
// than a gigabyte. So a few are handed round instead, each only once the chip is done with it.
final class Parcels {
  static let shared = Parcels()
  static var fresh = false  // checks only: the old way, to compare
  private let lock = NSLock()
  private var free = [(MTLBuffer, Double)]()  // and when it was last needed
  private var out = [MTLBuffer]()  // in the frame being drawn
  private(set) var made = 0
  func pack<T>(_ items: [T]) -> MTLBuffer? {
    let need = items.count * MemoryLayout<T>.stride
    guard need > 0 else { return nil }
    if Self.fresh { return Stage.gpu.makeBuffer(bytes: items, length: need, options: .storageModeShared) }
    lock.lock()
    let k = free.indices.filter { free[$0].0.length >= need }.min { free[$0].0.length < free[$1].0.length }
    let old = k.map { free.remove(at: $0).0 }
    lock.unlock()
    var size = 16384
    while size < need { size *= 2 }
    if old == nil { made += 1 }
    guard let b = old ?? Stage.gpu.makeBuffer(length: size, options: .storageModeShared) else { return nil }
    items.withUnsafeBytes { b.contents().copyMemory(from: $0.baseAddress!, byteCount: need) }
    out.append(b)
    return b
  }
  // With the last commands of a frame: whatever it used comes back when the chip has drawn it.
  func post(_ cmd: MTLCommandBuffer) {
    guard !out.isEmpty else { return }
    let used = out
    out = []
    cmd.addCompletedHandler { [self] _ in
      lock.lock()
      let now = CACurrentMediaTime()
      free += used.map { ($0, now) }
      // A burst of letters needs megabytes, for a moment.
      free.removeAll { now - $0.1 > 5 }
      if free.count > 8 { free = Array(free.sorted { $0.0.length > $1.0.length }.prefix(8)) }
      lock.unlock()
    }
  }
  // A frame that was given up halfway: its buffers are simply let go.
  func begin() { out = [] }
  func rest() { lock.withLock { free = [] } }
}

// Letters are laid over a grid of 8 by 6 cells. Neighbouring cells share their points, so 63 are worked out and not
// 288. That matters: the chip keeps every point with all it carries, for every exposure of a blurred word, and at a
// change of line that was hundreds of megabytes.
enum Mesh {
  static let across = 8, down = 6, count = across * down * 6
  static let order: MTLBuffer = {
    var o = [UInt16]()
    for cell in 0..<across * down {
      let x = cell % across, y = cell / across
      func at(_ i: Int, _ j: Int) -> UInt16 { UInt16((y + j) * (across + 1) + x + i) }
      o += [at(0, 0), at(1, 0), at(0, 1), at(1, 0), at(1, 1), at(0, 1)]
    }
    return Stage.gpu.makeBuffer(bytes: o, length: o.count * 2, options: .storageModeShared)!
  }()
  static func draw(_ e: MTLRenderCommandEncoder, _ letters: Int) {
    e.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint16, indexBuffer: order, indexBufferOffset: 0, instanceCount: letters)
  }
}
