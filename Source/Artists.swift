import Foundation

// What an artist usually sounds like. Only a nudge: the words and the pace of a song weigh more, and
// whoever is not in here is judged by those alone.
enum Artists {
  private static let list: [(String, String)] = [
    ("sad", "Adele, Lewis Capaldi, Sam Smith, XXXTENTACION, Juice WRLD, Lil Peep, Joji, Passenger, James Arthur, James Blunt, Tom Odell, Phoebe Bridgers, Radiohead, Damien Rice, Birdy, Gracie Abrams, Conan Gray, Giveon, Lord Huron, Elliott Smith, The Fray, Ryan Adams, Indila, Stromae, Pomme, Slimane, Vitaa, Barbara, Cheb Hasni, Hasni, Cheb Nasro, Kazem Al Saher, George Wassouf, Umm Kulthum, Müslüm Gürses, Sezen Aksu, Ahmet Kaya, Ebru Gündeş, Laura Pausini, Junior H, Pablo Alborán, Alec Benjamin, Mitski, d4vd, Dean Lewis, Johnny Cash"),
    ("sad dark", "NF, The Weeknd, Linkin Park, Evanescence, Hozier, Lana Del Rey, Nirvana, Alice in Chains, Kid Cudi, Rod Wave, Polo G, Kodak Black, The Neighbourhood, Chase Atlantic, PNL, Dinos, Nekfeu, Laylow, Damso, Şanışer"),
    ("sad calm", "Billie Eilish, FINNEAS, Bon Iver, Sufjan Stevens, Lizzy McAlpine, Keane, Cigarettes After Sex, Beach House, Mazzy Star, Jeff Buckley, Nick Drake, Leonard Cohen, Tracy Chapman, Novo Amor, keshi, Noah Kahan"),
    ("calm", "Frank Ocean, SZA, Daniel Caesar, Jack Johnson, Norah Jones, Khalid, H.E.R., Brent Faiyaz, Coldplay, Sade, Enya, Kali Uchis, Clairo, Mac Miller, Summer Walker, Fairuz, Fleetwood Mac, John Mayer, Tame Impala, Men I Trust, Khruangbin, Snoh Aalegra, Jhené Aiko, Erykah Badu, D'Angelo, Bill Withers, Simon & Garfunkel, Ludovico Einaudi, Aurora, RY X, José González, Souad Massi, Idir, Cem Adrian, Zaz, Carla Bruni, Francis Cabrel, Natalia Lafourcade, Jorja Smith, Omar Apollo, Laufey, beabadoobee, grentperez, Faouzia"),
    ("happy", "Bruno Mars, Pharrell Williams, Dua Lipa, Doja Cat, ABBA, Katy Perry, Justin Timberlake, Harry Styles, Sabrina Carpenter, Bad Bunny, Karol G, J Balvin, Daddy Yankee, Luis Fonsi, Rosalía, Shakira, Lizzo, Earth, Wind & Fire, Michael Jackson, Burna Boy, Rema, Wizkid, Ayra Starr, Aya Nakamura, Queen, Bee Gees, Daft Punk, Tyla, Maluma, Tarkan, Stevie Wonder, The Beach Boys, Whitney Houston, Jason Derulo, Maroon 5, Meghan Trainor, OneRepublic, Ed Sheeran, Taylor Swift, Justin Bieber, BTS, TWICE, NewJeans, Khaled, Cheb Khaled, Rachid Taha, Faudel, Cheb Mami, Jul, Naps, Soprano, L'Algérino, Amr Diab, Nancy Ajram, Mohamed Ramadan, Magic System, Tiakola, Gims, Kendji Girac, Manu Chao, Ricky Martin, Enrique Iglesias, Carlos Vives, Hadise, Edis, Simge, Miley Cyrus, Kylie Minogue, a-ha, Wham!, Lionel Richie, Kool & The Gang, Jackson 5, Rihanna, Tyler, The Creator, Charlie Puth"),
    ("hyped", "Eminem, 50 Cent, Migos, Lil Baby, Cardi B, Nicki Minaj, Megan Thee Stallion, Kanye West, Central Cee, Skrillex, David Guetta, The Prodigy, DaBaby, Gunna, Quavo, Offset, Lil Wayne, A$AP Rocky, Lil Uzi Vert, Playboi Carti, Yeat, AC/DC, Imagine Dragons, Fred again.., Avicii, Calvin Harris, Tiësto, Martin Garrix, Pitbull, Flo Rida, Black Eyed Peas, Missy Elliott, Busta Rhymes, DMX, BLACKPINK, ATEEZ, Stray Kids, Charli xcx, Ice Spice, GloRilla, Latto, Survivor, Bon Jovi, Rage Against the Machine, The Hives, Ninho, Gazo, Niska, Koba LaD, Kaaris, Soolking, Didine Canon 16, Ezhel, Ceza, UZI, Lvbel C5, Feid, Anuel AA, Rauw Alejandro, Duki, Bizarrap, Dave, Stormzy, Skepta, J. Cole, Don Toliver, Lil Tecca, Tate McRae, Jack Harlow, Lil Nas X"),
    ("hyped dark", "Travis Scott, Kendrick Lamar, 21 Savage, Metro Boomin, Future, Pop Smoke, Drake, Ken Carson, Destroy Lonely, Denzel Curry, JPEGMAFIA, Young Thug, Chief Keef, King Von, Lil Durk, NBA YoungBoy, Headie One, Freeze Corleone, SCH, Booba, Kalash Criminel, Ziak, Slipknot, System of a Down, Korn, Rammstein, Bring Me the Horizon, Kordhell, Post Malone, 2Pac, The Notorious B.I.G., Mobb Deep, Wu-Tang Clan, Three 6 Mafia, Cypress Hill"),
    ("dark", "Metallica, Black Sabbath, Nine Inch Nails, Ghostemane, $uicideboy$, Night Lovell, Bones, Ghostface Playa, Marilyn Manson, Type O Negative, Depeche Mode, The Cure, Joy Division, Tool, Iron Maiden, Megadeth, Slayer, Portishead, Massive Attack, Placebo, Deftones, Mylène Farmer, Molchat Doma"),
  ]
  static let usual: [String: Set<Vibe>] = {
    var out = [String: Set<Vibe>]()
    for (moods, names) in list {
      let v = Set(moods.split(separator: " ").compactMap { m in Vibe.allCases.first { "\($0)" == m } })
      // Names with a comma of their own are listed by their halves, which is how players' lists arrive too.
      for n in names.components(separatedBy: ", ") { out[plainTitle(n)] = v }
    }
    return out
  }()
  static func vibes(_ artist: String) -> Set<Vibe> {
    if let whole = usual[plainTitle(artist)] { return whole }
    // The first of several is whose song it is.
    let first = artist.split(separator: #/,|&|;|\sx\s|\sfeat\.?\s|\sft\.?\s|\swith\s/#.ignoresCase()).first.map(String.init) ?? artist
    return usual[plainTitle(first)] ?? []
  }
}
