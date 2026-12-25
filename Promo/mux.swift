import AVFoundation
let a = CommandLine.arguments  // video, sound, out
let v = AVURLAsset(url: URL(fileURLWithPath: a[1])), s = AVURLAsset(url: URL(fileURLWithPath: a[2])), out = URL(fileURLWithPath: a[3])
try? FileManager.default.removeItem(at: out)
let c = AVMutableComposition(), all = CMTimeRange(start: .zero, duration: try await v.load(.duration))
let cv = c.addMutableTrack(withMediaType: .video, preferredTrackID: 1)!, ca = c.addMutableTrack(withMediaType: .audio, preferredTrackID: 2)!
try cv.insertTimeRange(all, of: try await v.loadTracks(withMediaType: .video)[0], at: .zero)
let st = try await s.loadTracks(withMediaType: .audio)[0], sr = try await st.load(.timeRange)
try ca.insertTimeRange(CMTimeRange(start: sr.start, duration: CMTimeMinimum(sr.duration, all.duration)), of: st, at: .zero)
let e = AVAssetExportSession(asset: c, presetName: AVAssetExportPresetPassthrough)!
e.shouldOptimizeForNetworkUse = true
try await e.export(to: out, as: .mp4)
print(out.lastPathComponent, all.duration.seconds)
