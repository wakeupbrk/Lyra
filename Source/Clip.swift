import AVFoundation
import MetalKit
import SwiftUI

// Clips: a part of the song as a video file, drawn frame by frame by the same renderer, so it is
// smooth however busy the Mac is. Silent, because the sound belongs to the player. Or only the words,
// on nothing, to lay over footage in an editor.
final class Clipper: ObservableObject {
  static let shared = Clipper()
  static let shapes = [("Phone", 1080, 1920), ("Wide", 1920, 1080), ("Square", 1080, 1080)]
  static let starts = ["This line", "Chorus", "Start"]
  static let lengths = [10.0, 15, 30, 0]  // 0 is the whole song
  @Published var shape = 0
  @Published var start = 0
  @Published var length = 1
  @Published var hollow = false  // only the words
  @Published private(set) var progress: Double?
  @Published private(set) var file: URL?
  @Published private(set) var problem: String?
  private var job: Task<Void, Never>?
  struct Failed: Error { let why: String }

  // Where a clip begins and ends in this song.
  func span(_ s: Score, _ now: Double, _ whole: Double?) -> (Double, Double) {
    let last = (s.words.last { !$0.text.isEmpty }?.time ?? 0) + 3
    let end = max(last, 1)
    func opens(_ n: Int) -> Double { max(0, s.words[s.phrases[n].lowerBound].start - 0.25) }
    var from = 0.0
    if length < 3 {
      if start == 0, let i = Optional(max(0, s.index(now))), s.words.indices.contains(i) {
        from = opens(s.words[i].phrase)
      } else if start == 1, let n = s.feel.hook.firstIndex(of: true) {
        from = opens(n)
      } else if start == 2, let first = s.words.first {
        from = max(0, first.start - 1.2)
      }
    }
    let long = Self.lengths[length]
    return (from, long == 0 ? min(whole ?? end, max(end, 1)) : from + long)
  }
  static func place(_ name: String, _ ending: String, _ folder: URL) -> URL {
    let plain = name.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
    let base = String(plain.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).prefix(90))
    var n = 1
    while true {
      let u = folder.appendingPathComponent((base.isEmpty ? "Lyrics" : base) + (n > 1 ? " \(n)" : "") + "." + ending)
      if !FileManager.default.fileExists(atPath: u.path) { return u }
      n += 1
    }
  }
  func begin() {
    guard progress == nil else { return }
    let m = Model.shared
    let sample = m.track == nil || m.preview
    let score = sample ? demoScore : m.score
    guard !score.words.isEmpty else {
      problem = "This song has no words to film."
      return
    }
    let (from, to) = sample ? (0, min(demoLength, Self.lengths[length] == 0 ? demoLength : Self.lengths[length])) : span(score, m.time, m.track?.length)
    let name = sample ? "Vega sample" : [m.track!.name, m.track!.artist].filter { !$0.isEmpty }.joined(separator: " - ")
    (progress, file, problem) = (0, nil, nil)
    job = Task { @MainActor in
      do {
        let folder = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("Vega")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let at = Self.place(name + (hollow ? " (words)" : ""), hollow ? "mov" : "mp4", folder)
        try await film(from, to, at) { self.progress = $0 }
        file = at
      } catch is CancellationError {
      } catch let f as Failed { problem = f.why } catch { problem = error.localizedDescription }
      progress = nil
    }
  }
  func stop() { job?.cancel() }

  // Draws every frame and hands it to the encoder. Other work gets its turn in between.
  @MainActor func film(_ from: Double, _ to: Double, _ at: URL, fps: Double = 60, _ tell: (Double) -> Void) async throws {
    let m = Model.shared, (_, w, h) = Self.shapes[shape], hollow = hollow
    let stage = Stage(false)
    stage.aim(w, h)
    (stage.filming, stage.hollow) = (true, hollow)
    // Phones cover the bottom of a video with buttons and text.
    stage.room = h > w ? [0, 0.05, 0, 0.13] : .zero
    stage.cleared = stage.room
    let writer = try AVAssetWriter(outputURL: at, fileType: hollow ? .mov : .mp4)
    var how: [String: Any] = [AVVideoWidthKey: w, AVVideoHeightKey: h]
    if hollow {
      how[AVVideoCodecKey] = AVVideoCodecType.proRes4444
    } else {
      how[AVVideoCodecKey] = AVVideoCodecType.h264
      how[AVVideoCompressionPropertiesKey] = [
        AVVideoAverageBitRateKey: w * h * 12, AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
      ]
      how[AVVideoColorPropertiesKey] = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
      ]
    }
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: how)
    input.expectsMediaDataInRealTime = false
    let feed = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w,
        kCVPixelBufferHeightKey as String: h, kCVPixelBufferMetalCompatibilityKey as String: true,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? Failed(why: "The video could not be started.") }
    writer.startSession(atSourceTime: .zero)
    var cache: CVMetalTextureCache?
    CVMetalTextureCacheCreate(
      nil, nil, Stage.gpu, [kCVMetalTextureUsage: MTLTextureUsage([.renderTarget, .shaderRead]).rawValue] as CFDictionary, &cache)
    guard let cache else { throw Failed(why: "The video could not be started.") }
    let frames = max(1, Int((to - from) * fps)), clock = CACurrentMediaTime()
    do {
      for k in 0..<frames {
        while !input.isReadyForMoreMediaData {
          try Task.checkCancellation()
          guard writer.status == .writing else { break }
          try await Task.sleep(for: .milliseconds(2))
        }
        try Task.checkCancellation()
        guard writer.status == .writing, let pool = feed.pixelBufferPool else { throw writer.error ?? Failed(why: "The video could not be written.") }
        try autoreleasepool {
          var buffer: CVPixelBuffer?, face: CVMetalTexture?
          CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
          guard let buffer else { throw Failed(why: "The Mac ran out of memory.") }
          CVMetalTextureCacheCreateTextureFromImage(nil, cache, buffer, nil, .bgra8Unorm, w, h, 0, &face)
          guard let face, let texture = CVMetalTextureGetTexture(face) else { throw Failed(why: "The Mac ran out of memory.") }
          let old = (m.reviewTime, m.reviewClock)
          m.reviewTime = from + Double(k) / fps
          m.reviewClock = clock + Double(k) / fps
          stage.offline = texture
          stage.draw(in: stage)
          (m.reviewTime, m.reviewClock) = old
          if hollow { CVBufferSetAttachment(buffer, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha, .shouldPropagate) }
          if !feed.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: CMTimeScale(fps))) {
            throw writer.error ?? Failed(why: "The video could not be written.")
          }
        }
        if k % 6 == 0 { tell(Double(k) / Double(frames)) }
        await Task.yield()
        try await Task.sleep(for: .microseconds(200))
      }
    } catch {
      input.markAsFinished()
      writer.cancelWriting()  // also takes the unfinished file away
      throw error
    }
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? Failed(why: "The video could not be finished.") }
    tell(1)
  }
}
// What is on the side panel.
struct ClipPanel: View {
  @ObservedObject var m = Model.shared
  @ObservedObject var c = Clipper.shared
  @State private var still: NSImage?
  private func label(_ s: String) -> some View { Text(s).font(Skin.ui(12)).foregroundStyle(Skin.mute) }
  private var asks: String { "\(c.shape)\(c.start)\(c.hollow)\(m.track?.id ?? "")\(m.look.style)\(m.look.direction ?? "")\(m.look.vibe ?? -1)\(m.light.scene)" }
  var body: some View {
    let (_, w, h) = Clipper.shapes[c.shape]
    VStack(alignment: .leading, spacing: 14) {
      Text("Save a clip").font(Skin.ui(13, .semibold)).foregroundStyle(Skin.paper)
      ZStack {
        if c.hollow { Checks() } else { Color.black }
        if let still { Image(nsImage: still).resizable().aspectRatio(contentMode: .fill) }
      }.aspectRatio(Double(w) / Double(h), contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        .frame(height: 226).frame(maxWidth: .infinity).animation(.spring(duration: 0.35), value: c.shape)
      Segments(items: Clipper.shapes.map(\.0), picked: c.shape, tall: 34, fill: true) { c.shape = $0 }
      if c.length < 3 {
        label("From")
        Segments(items: Clipper.starts, picked: c.start, tall: 34, fill: true) { c.start = $0 }
      }
      label("Length")
      Segments(items: ["10 s", "15 s", "30 s", "All"], picked: c.length, tall: 34, fill: true) { c.length = $0 }
      if m.level != .basic {
        Toggle(isOn: $c.hollow) { Text("Only the words").frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.switch).controlSize(.small)
        if c.hollow {
          label("A ProRes file with a see-through background, for After Effects, Final Cut and other editors. These files are large.")
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      if let p = c.progress {
        VStack(alignment: .leading, spacing: 8) {
          Capsule().fill(Color.white.opacity(0.12)).frame(height: 5).overlay(alignment: .leading) {
            GeometryReader { g in Capsule().fill(Skin.paper).frame(width: max(5, g.size.width * p)) }
          }
          HStack {
            label("Drawing the video, \(Int(p * 100))%").monospacedDigit()
            Spacer()
            Button("Stop") { c.stop() }.buttonStyle(Pill())
          }
        }
      } else {
        Button { c.begin() } label: { Text("Save clip") }.buttonStyle(Pill(hot: true, wide: true))
        if let f = c.file {
          HStack {
            label("Saved in Movies.")
            Spacer()
            Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([f]) }.buttonStyle(Pill())
          }
        } else if let why = c.problem {
          label(why)
        } else {
          label("The video has no sound. Add the song in the app you post it with.").fixedSize(horizontal: false, vertical: true)
        }
      }
    }.task(id: asks) {
      try? await Task.sleep(for: .milliseconds(180))
      if !Task.isCancelled { still = picture() }
    }
  }
  // The first good moment of the clip, small.
  private func picture() -> NSImage? {
    let (_, w, h) = Clipper.shapes[c.shape], sample = m.track == nil || m.preview
    let score = sample ? demoScore : m.score
    guard !score.words.isEmpty else { return nil }
    let from = sample ? 0 : c.span(score, m.time, m.track?.length).0
    let stage = Stage(false)
    stage.aim(w / 2, h / 2)
    (stage.filming, stage.hollow) = (true, c.hollow)
    stage.room = h > w ? [0, 0.05, 0, 0.13] : .zero
    stage.cleared = stage.room
    let old = (m.reviewTime, m.reviewClock)
    m.reviewTime = from + 1.5
    m.reviewClock = CACurrentMediaTime()
    stage.draw(in: stage)
    (m.reviewTime, m.reviewClock) = old
    return stage.picture().map { NSImage(cgImage: $0, size: NSSize(width: w / 2, height: h / 2)) }
  }
}
// The pattern that stands for nothing.
private struct Checks: View {
  var body: some View {
    Canvas { g, size in
      let s = 9.0
      for y in 0...Int(size.height / s) {
        for x in 0...Int(size.width / s) {
          g.fill(Path(CGRect(x: Double(x) * s, y: Double(y) * s, width: s, height: s)), with: .color(.white.opacity((x + y) % 2 == 0 ? 0.10 : 0.17)))
        }
      }
    }
  }
}
