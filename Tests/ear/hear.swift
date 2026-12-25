import Speech
import AVFoundation
@main struct M { static func main() async throws {
  let url = URL(fileURLWithPath: CommandLine.arguments[1])
  let start = Double(try String(contentsOf: URL(fileURLWithPath: url.path + ".start"), encoding: .utf8))!
  guard let loc = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else { print("no locale"); return }
  let t = SpeechTranscriber(locale: loc, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
  print("status", await AssetInventory.status(forModules: [t]))
  try await AssetInventory.reserve(locale: loc); print("status", await AssetInventory.status(forModules: [t]))
  if await AssetInventory.status(forModules: [t]) != .installed { print("NEEDS MODEL"); return }
  let a = SpeechAnalyzer(modules: [t])
  let job = Task { for try await r in t.results { for run in r.text.runs { if let x = run.audioTimeRange { print(String(format: "W %.2f %.2f %@", start + x.start.seconds, start + x.end.seconds, String(r.text[run.range].characters).trimmingCharacters(in: .whitespaces))) } } } }
  if let last = try await a.analyzeSequence(from: AVAudioFile(forReading: url)) { try await a.finalizeAndFinish(through: last) } else { await a.cancelAndFinishNow() }
  try await job.value
} }
