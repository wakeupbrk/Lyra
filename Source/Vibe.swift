import Foundation

// Vibes: how a song feels, read from its words and its pace, or chosen by hand. Everything
// that moves or shines asks for it. A sad song glides, a happy one bounces, a dark one stays low.
enum Vibe: Int, CaseIterable, Codable {
  case sad, calm, happy, hyped, dark
  var name: String { ["Sad", "Calm", "Happy", "Hyped", "Dark"][rawValue] }
  var note: String {
    [
      "Slow and soft. Cool, quiet colors.", "Weightless. Everything takes its time.", "Bouncy and bright.",
      "Fast, loud and huge.", "Low light, hard edges.",
    ][rawValue]
  }
  var symbol: String { ["cloud.rain", "leaf", "sun.max", "bolt", "moon"][rawValue] }
  // Directions that suit it, by name.
  var directions: [String] {
    [
      ["Velvet", "Dream", "Ice", "Quicksilver", "Mercury", "Magazine", "Glasshouse"], ["Dream", "Ice", "Quicksilver", "Velvet", "Glasshouse", "Magazine", "Pearl"],
      ["Balloon", "Jelly", "Pearl", "Pigment", "Poster", "Meltdown", "Sketch"], ["Balloon", "Poster", "Quicksilver", "Throne", "Magma", "Nightdrive", "Mercury", "Meltdown", "Cathedral"],
      ["Throne", "Quicksilver", "Cathedral", "Mercury", "Nightdrive", "Magma", "Sketch"],
    ][rawValue]
  }
  // Backgrounds that feel like it. A look shows those of its own that are in here.
  var scenes: Set<Int> {
    [
      [33, 34, 14, 1, 12, 15, 6], [34, 35, 15, 1, 12, 21, 3, 33], [35, 36, 19, 21, 3, 7, 12], [37, 36, 18, 13, 20, 19, 10],
      [39, 18, 6, 14, 33, 20, 13],
    ][rawValue]
  }
  var push: Double { [-0.22, -0.18, 0.04, 0.22, 0.06][rawValue] }  // on the heat of every phrase
  var bounce: Double { [0.15, 0.25, 1.7, 1.25, 0.7][rawValue] }  // how far a word overshoots
  var length: Double { [1.9, 1.7, 1.05, 0.85, 1.0][rawValue] }  // how long it takes to arrive
  var speed: Double { [0.50, 0.55, 1.15, 1.60, 0.80][rawValue] }  // of the background
  var light: Double { [0.80, 0.92, 1.12, 1.10, 0.74][rawValue] }
  var color: Double { [0.72, 0.88, 1.12, 1.16, 0.90][rawValue] }
  // Where its colours lean, and how far: hue in degrees, chroma, lightness.
  var lean: (hue: Double, pull: Double, chroma: Double, light: Double) {
    [(255, 0.30, 0.66, -0.03), (195, 0.18, 0.78, 0.02), (70, 0.16, 1.14, 0.03), (20, 0.10, 1.20, 0.01), (300, 0.12, 0.90, -0.06)][rawValue]
  }
}

// What the words say about it. Not a dictionary, only words that songs lean on and that rarely
// mean anything else, in the languages Vega hears most.
enum Sentiment {
  private static func set(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
  static let sad = set("""
    cry crying cried tears tear lonely alone lonesome miss missing missed goodbye sorry hurt hurts hurting pain painful broken broke heartbreak heartbroken heartache lost lose losing regret regrets gone empty sad sadness sorrow grief mourn ache aching numb faded fading leave leaving left bleed bleeding drowning drown rain suffer suffering weak tired apart wish without hopeless worse die dying funeral grave memories remember cold shame blame ghost sober bruises wounds scars weep loved needed wasted falling fell apart heal numb blind hollow pity mistake mistakes forgive sadder teardrops brokenhearted
    llorar lloro llorando lágrimas lagrimas dolor duele triste tristeza adiós adios sola solo soledad perdí perdi olvidar olvido extraño herida heridas sufrir roto rota
    pleurer pleure larmes larme peine peines souffrance souffrances vide perds oublie seuls triste tristesse seul seule solitude adieu manque mal douleur souffrir brisé perdu oublier regrets
    chorar choro lágrimas dor sozinho sozinha saudade adeus sofrer partiu perdi piangere piango lacrime dolore addio sola solo soffrire perso manchi
    weinen tränen allein einsam schmerz verloren traurig vermisse abschied kalt
    ağla ağlama ağlıyorum gözyaşı yalnız yalnızım ayrılık acı hüzün özledim veda elveda gitti kırık
    ağlama ağlayıram tənha tək ayrılıq həsrət qəm kədər dərd göz yaşı əlvida darıxıram
    حزن دموع دمعة وحدي وحيد فراق وداع ألم الم جرح قلبي نسيت بكيت غربة الغربة
    """)
  static let happy = set("""
    happy happiness smile smiling laugh laughing joy sunshine sun sunny shine shining bright dance dancing dancin party celebrate celebration summer beautiful wonderful good great best fun alright paradise heaven sweet lucky free freedom together sing singing love lovely golden gold rainbow magic glow glowing kiss kisses kissing kissed honey sugar babe darling moonlight butterflies crush flowers sunflower party's summertime strawberries
    starlight disco groove sunshine's vibe vibes toast champagne body fly flying clap wave holiday weekend tonight blessed win winning champion champions
    besos beso besar cuerpo pegadito despacito suavecito mami bebé rumba playa feliz felicidad alegría alegria sonrisa sonreír reír bailar baila bailando fiesta sol verano bonita linda amor vida gozar cantar libre
    heureux heureuse bonheur joie sourire danser danse fête soleil été belle amour chanter libre
    alegria sorriso dançar festa verão amar cantar felice felicità gioia sorriso ballare festa sole estate bella amore cantare
    glücklich glück freude lachen tanzen feiern sonne sommer liebe schön frei
    mutlu mutluluk gül gülüş gülümse neşe güneş yaz aşk sevgi dans güzel
    xoşbəxt sevinc gülüş günəş yay sevgi eşq gözəl rəqs
    فرح فرحة سعيد شمس حب حبيبي زين الزين نغني رقص
    """)
  static let dark = set("""
    dead death kill killed killer killing blood bloody devil demon demons hell gun guns glock shoot shooter shooting murder evil dark darkness shadow shadows knife grave graves monster monsters enemy enemies war fear hate hatred poison venom pills drugs trap prison jail burn burning ashes haunted nightmare nightmares scream screaming sin sins sinner wicked psycho paranoid opps opp choppa slaughter casket hearse skull bones
    muerte matar sangre diablo infierno oscuridad oscuro odio miedo guerra pistola mort tuer sang diable enfer noir sombre haine peur guerre arme prison
    morte matar sangue inferno diabo guerra ódio odio medo sangue diavolo paura tod töten blut teufel hölle dunkel hass angst krieg
    ölüm kan şeytan cehennem karanlık nefret korku savaş silah ölüm qan şeytan cəhənnəm qaranlıq nifrət qorxu müharibə
    موت دم شيطان جهنم ظلام حرب سلاح خوف
    """)
  static let hype = set("""
    go let's jump jumping bounce loud louder hands up turn hey yeah woo ayy bass drop pump pumping power strong unstoppable fire lit flex money cash racks rich ballin boss king queen run running fast faster crazy wild tonight dj club shots drip whip skrt beast energy fight rock rocking move hit bang boom
    dale vamos fuego perreo dinero loco fort feu argent vite allez vai fogo dinheiro soldi fuoco vai geld feuer los para ateş hadi pul od
    """)
  static let calm = set("""
    slow slowly soft softly quiet quietly breathe breathing sleep sleeping dream dreams dreaming gentle calm peace peaceful float floating ocean sea river moon moonlight stars sky wind breeze whisper hush lullaby easy rest home hold close warm still silence stay
    despacio suave sueño soñar calma paz mar luna estrellas cielo doucement rêve rêver calme paix mer lune étoiles ciel silence
    devagar sonho calma paz lua estrelas céu piano dolce sogno calma pace mare luna stelle cielo leise ruhig traum frieden meer mond sterne himmel
    yavaş rüya sessiz deniz ay yıldız gökyüzü huzur yavaş yuxu sakit dəniz ulduz səma
    """)
  // Said together, these mean more than their words do.
  static let sadly: Set<String> = [
    "used to", "without you", "let go", "let me", "by myself", "on my own", "all alone", "miss you", "missing you", "over you", "i wish", "wish i", "wish you", "lost you",
    "left me", "leave me", "save me", "broke my", "break my", "my mistake", "need somebody", "need someone", "come back", "too late", "i'm sorry", "say goodbye", "goes under", "going under",
    "sin ti", "sans toi", "sem você", "senza te", "ohne dich", "sensiz qaldım", "me dejaste", "tu me manques",
  ]
  // What comes after these is not so: "can't sleep", "no love", "don't cry".
  static let nots: Set<String> = [
    "no", "not", "never", "can't", "cannot", "don't", "ain't", "won't", "isn't", "wasn't", "didn't", "without", "nobody", "couldn't", "wouldn't", "doesn't",
    "sin", "nunca", "pas", "sans", "jamais", "não", "nao", "sem", "non", "senza", "mai", "nicht", "kein", "keine", "ohne", "nie", "لا", "ما", "بلا",
  ]
  struct Reading { var sad = 0.0, happy = 0.0, dark = 0.0, hype = 0.0, calm = 0.0, words = 0.0 }
  static func read(_ words: [String]) -> Reading {
    var r = Reading()
    var seen = [String: Double]()
    var one = "", two = ""  // the words before
    for raw in words {
      let w = raw.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .punctuationCharacters)
      guard !w.isEmpty else { continue }
      let not = nots.contains(one) || nots.contains(two), pair = one + " " + w
      (two, one) = (one, w)
      // A chorus says the same word thirty times. It counts, but less every time.
      let n = seen[w, default: 0]
      seen[w] = n + 1
      let v = 1 / (1 + 0.6 * n)
      r.words += v
      if sadly.contains(pair) {
        let m = seen[pair, default: 0]
        seen[pair] = m + 1
        r.sad += 1 / (1 + 0.6 * m)
      }
      if not {
        // No sleep, no love: that is no calm and no joy. Not crying is not sad either.
        if happy.contains(w) || calm.contains(w) { r.sad += 0.4 * v }
        if dark.contains(w) { r.dark += 0.5 * v }
        if hype.contains(w) { r.hype += 0.5 * v }
        continue
      }
      if sad.contains(w) { r.sad += v }
      if happy.contains(w) { r.happy += v }
      if dark.contains(w) { r.dark += v }
      if hype.contains(w) { r.hype += v }
      if calm.contains(w) { r.calm += v }
    }
    return r
  }
  // What the words, the pace, the title and the artist each say, weighed against each other. The
  // weights were fitted to a hundred well-known songs; four of five it had never seen came out right.
  static func judge(_ words: [String], drive: Double, title: String = "", artist: String = "") -> Vibe? {
    let r = read(words)
    guard r.words > 12 else { return nil }
    let name = read(title.split(whereSeparator: \.isWhitespace).map(String.init)), like = Artists.vibes(artist)
    func score(_ v: Vibe, _ share: Double, _ usual: Double, _ named: Double, _ weight: Double, _ pace: Double, _ base: Double) -> (Vibe, Double) {
      (v, weight * min(2.2, (share / r.words / usual).squareRoot()) + pace * (drive - 0.4) + base + 1.13 * min(1, named) + (like.contains(v) ? 1.96 : 0))
    }
    return [
      score(.sad, r.sad, 0.030, name.sad, 1.37, -0.75, 0.09), score(.calm, r.calm, 0.024, name.calm, 0.93, -0.90, -0.13),
      score(.happy, r.happy, 0.032, name.happy, 1.10, 0.04, 0.27), score(.hyped, r.hype, 0.026, name.hype, 0.87, 1.26, -0.19),
      score(.dark, r.dark, 0.016, name.dark, 1.31, 0.15, -0.03),
    ].max { $0.1 < $1.1 }!.0
  }
}
extension Feel {
  // Bends the whole song towards a vibe: how hot every line is, and how things arrive.
  mutating func tune(_ v: Vibe?) {
    vibe = v
    guard let v else { return }
    bounce = v.bounce
    slack = v.length
    heat = heat.map { clamp($0 * (v.push < 0 ? 1 + v.push : 1) + v.push * (v.push < 0 ? 0.5 : 1)) }
  }
}
// Values of the light that follow the vibe, easing from one song's into the next one's.
final class Air {
  private(set) var speed = 1.0, light = 1.0, color = 1.0
  private var last: Double?
  func breathe(_ v: Vibe?, _ now: Double, still: Bool) {
    let to = (v?.speed ?? 1, v?.light ?? 1, v?.color ?? 1)
    let k = still || last == nil ? 1 : 1 - exp(-max(0, now - last!) / 0.8)
    last = now
    speed += (to.0 - speed) * k
    light += (to.1 - light) * k
    color += (to.2 - color) * k
    if abs(speed - to.0) < 0.004 { speed = to.0 }  // the shader's clock bends whenever this changes
  }
}
