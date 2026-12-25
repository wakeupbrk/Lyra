import Foundation

// What a song is like, read from its words and when they are sung. Everything that moves can ask:
// a ballad glides, a rap snaps, and a chorus is staged bigger than the verse before it.
struct Feel {
  static let even = Feel()
  var drive = 0.5  // the whole song, 0 for a lullaby, 1 for fast rap
  var heat = [Double]()  // every phrase, on the same scale
  var level = [Double]()  // the same against the rest of this song: 0 its quietest line, 1 its loudest
  var hook = [Bool]()  // phrases that come back: the chorus, mostly
  var cue = [Int]()  // the style a phrase asks for by what it says, or -1
  var seed = 0  // gives each song its own favourites
  var vibe: Vibe?, bounce = 1.0, slack = 1.0  // see Vibe.swift

  func heat(_ n: Int) -> Double { heat.indices.contains(n) ? heat[n] : 0.5 }

  // How much of a value to use at this heat: what it is when calm, normally, and at full tilt.
  static func pick(_ v: Double, _ calm: Double, _ usual: Double, _ wild: Double) -> Double {
    v < 0.5 ? lerp(calm, usual, v * 2) : lerp(usual, wild, v * 2 - 1)
  }
  // From beats sung per second: a ballad has two, pop three or four, fast rap six.
  static func drive(_ rate: Double) -> Double { clamp((rate - 1.6) / 4) }

  init() {}
  init(_ words: [Word], _ phrases: [Range<Int>], drive: Double, language: String) {
    self.drive = drive
    let texts = phrases.map { r in words[r].map { $0.text.lowercased() }.joined(separator: " ") }
    for t in texts { for u in t.unicodeScalars { seed = (seed &* 31 &+ Int(u.value)) & 0xFFFFFF } }
    var times = [String: Int]()
    for t in texts where !t.isEmpty { times[t, default: 0] += 1 }
    hook = texts.map { !$0.isEmpty && times[$0]! > 1 }
    // One new line between two that return is still the chorus.
    for n in hook.indices.dropFirst().dropLast() where !texts[n].isEmpty && hook[n - 1] && hook[n + 1] {
      hook[n] = true
    }
    // A song that repeats everything has no chorus to speak of.
    let share = Double(hook.filter { $0 }.count) / Double(max(1, texts.filter { !$0.isEmpty }.count))
    let lift = 0.22 * (1 - smooth((share - 0.55) / 0.35))

    let rates = phrases.map { r -> Double? in
      guard r.count > 1, let a = words[r].first, let b = words[r].last, b.time - a.time > 0.1 else { return nil }
      return words[r].dropLast().reduce(0) { $0 + $1.weight } / (b.time - a.time)
    }
    let usual = rates.compactMap { $0 }.sorted()
    let middle = usual.isEmpty ? 1 : usual[usual.count / 2]
    var raw = phrases.indices.map { n -> Double in
      let quick = rates[n].map { clamp(log2($0 / middle), -1, 1) } ?? 0
      let loud = words[phrases[n]].contains { $0.text.contains("!") || $0.text.contains("！") }
      let late = Double(n) / Double(max(1, phrases.count))
      return drive + 0.16 * quick + (hook[n] ? lift * (0.75 + 0.5 * late) : -lift * 0.25) + (loud ? 0.12 : 0)
    }
    // Neighbours agree more than they differ, so a verse feels like one thing.
    raw = raw.indices.map { n in
      let near = max(0, n - 1)...min(raw.count - 1, n + 1)
      return raw[n] * 0.5 + raw[near].reduce(0, +) / Double(near.count) * 0.5
    }
    heat = raw.map { clamp($0) }
    // Every song has a quiet and a loud end, a ballad as much as a rap. The chorus belongs to the loud one.
    let order = phrases.indices.filter { !texts[$0].isEmpty }.map { raw[$0] }.sorted()
    if order.count > 3 {
      let low = order[order.count / 10], high = order[order.count * 9 / 10]
      let spread = max(0.12, high - low)
      level = raw.indices.map { n in
        let v = clamp((raw[n] - (low + high) / 2) / spread + 0.5)
        return share < 0.7 && hook[n] ? max(v, 0.72) : v
      }
    }
    cue = texts.map { Self.meaning($0) }
  }

  // A few words describe a movement that Vega can make. Checked in the languages it hears most.
  private static let sense: [(Int, Set<String>)] = [
    (17, ["fall", "falling", "fell", "down", "drop", "rain", "raining", "tears", "caer", "cae", "lluvia", "tombe", "tomber", "pluie", "fallen", "regen", "cair", "chuva", "pioggia", "cade"]),
    (8, ["rise", "climb", "higher", "up", "stairs", "subir", "sube", "arriba", "monter", "monte", "steigen", "hoch", "salire", "sobe"]),
    (1, ["world", "round", "around", "earth", "mundo", "monde", "welt", "mondo"]),
    (4, ["spin", "spinning", "turn", "turning", "circles", "dizzy", "girar", "gira", "vueltas", "tourne", "tourner", "dreh", "drehen", "giro"]),
    (5, ["boom", "bang", "crash", "scream", "loud", "explode", "gun", "shot", "grita", "gritar", "crier", "schrei", "laut", "grido"]),
    (19, ["heart", "heartbeat", "beat", "bass", "drum", "drums", "corazón", "corazon", "coeur", "cœur", "herz", "coração", "cuore"]),
    (18, ["write", "wrote", "letter", "text", "phone", "call", "message", "escribir", "carta", "llama", "écrire", "lettre", "brief", "telefon", "scrivere", "lettera", "ligação"]),
    (24, ["cut", "break", "broken", "breaking", "apart", "knife", "split", "roto", "rota", "romper", "cassé", "brisé", "kaputt", "zerbrochen", "rotto", "quebrado"]),
    (22, ["tunnel", "deep", "deeper", "inside", "lost", "hole", "profundo", "perdido", "profond", "perdu", "tief", "verloren", "perso"]),
    (15, ["dust", "stars", "star", "snow", "ghost", "smoke", "estrellas", "humo", "étoiles", "neige", "fumée", "sterne", "schnee", "stelle", "neve", "estrelas"]),
    (14, ["dream", "dreams", "dreaming", "sleep", "blurry", "remember", "sueño", "sueños", "soñar", "rêve", "rêver", "traum", "träume", "sogno", "sonho"]),
    (7, ["run", "running", "road", "drive", "driving", "ride", "fast", "correr", "corre", "camino", "courir", "route", "vite", "laufen", "straße", "schnell", "correre", "strada", "estrada"]),
    (6, ["echo", "again", "follow", "shadow", "eco", "sombra", "ombre", "écho", "schatten", "ombra"]),
    (23, ["swing", "sway", "dance", "dancing", "bailar", "baila", "bailando", "danser", "danse", "tanz", "tanzen", "ballare", "dançar"]),
  ]
  private static func meaning(_ text: String) -> Int {
    guard !text.isEmpty else { return -1 }
    let words = text.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters) }
    for w in words.reversed() { if let hit = sense.first(where: { $0.1.contains(w) }) { return hit.0 } }
    return -1
  }
  // How large a phrase is set. A quiet verse sits back, so the chorus has somewhere to go.
  func size(_ n: Int) -> Double {
    level.indices.contains(n) ? Self.pick(level[n], 0.88, 1.0, 1.17) : level.isEmpty ? 1 : 1.0
  }
  // Light behind the words: a little lower in a quiet verse, up for the chorus. 1 is unchanged.
  func light(_ n: Int, _ age: Double) -> Double {
    Self.pick(lerp(section(n - 1), section(n), smooth(age / 1.2)), 0.86, 1, 1.15)
  }
  // The section around a phrase, for things that change slowly such as the light behind the words.
  func section(_ n: Int) -> Double {
    guard !heat.isEmpty else { return 0.5 }
    let near = max(0, min(n, heat.count - 1) - 2)...min(heat.count - 1, max(0, n) + 2)
    return heat[near].reduce(0, +) / Double(near.count)
  }
}
